/*============================================================================
 * main.c — Smart BMS IC Main Firmware
 *
 * Implements the full BMS operation flow when a battery is placed
 * on a charging station:
 *
 *   Step 1: NFC Handshake  (wait for charger to connect)
 *   Step 2: Authentication (encrypt challenge from charger)
 *   Step 3: Sensor Sampling (read V, I, T from AFE)
 *   Step 4: SOH/SOC Calculation (hardware MAC accelerator)
 *   Step 5: Send Report (transmit results via NFC)
 *   Step 6: Sleep / Poll loop (wait for next event)
 *
 * Environment: PicoRV32 RV32IM, bare-metal, no OS, no printf.
 *
 * Author: Embedded Firmware Engineer
 * Date:   2026-04-06
 *==========================================================================*/

#include <stdint.h>
#include "bms_regs.h"
#include "afe.h"
#include "security.h"
#include "nfc.h"
#include "mac.h"
#include "bms_logic.h"

/*--------------------------------------------------------------------------
 * Error codes written to a status register or NFC mailbox on failure.
 *------------------------------------------------------------------------*/
#define ERR_NONE           0x00
#define ERR_NFC_TIMEOUT    0xE1
#define ERR_BAD_MAGIC      0xE2
#define ERR_AUTH_ENCRYPT    0xE3
#define ERR_AUTH_NACK       0xE4
#define ERR_NFC_SEND       0xE5
#define ERR_NFC_RECV       0xE6
#define ERR_AFE_SAMPLE     0xE7

/*--------------------------------------------------------------------------
 * SOH/SOC weights — calibrated for the target battery chemistry.
 * These would normally be stored in OTP or calibration flash.
 *------------------------------------------------------------------------*/
static const int16_t soh_weights[3] = { 256, 128, 64 };

/*--------------------------------------------------------------------------
 * halt — Enter an infinite loop (PicoRV32 has no WFI).
 * @param error_code  Stored at a known SRAM address for debug.
 *------------------------------------------------------------------------*/
static void halt(uint8_t error_code)
{
    /* Write error code to a fixed SRAM location for post-mortem debug */
    REG_WRITE(0x00002000, (uint32_t)error_code);
    memory_barrier();
    while (1) {
        /* Tight loop — CPU stays here until external reset */
    }
}

/*--------------------------------------------------------------------------
 * pack_u16_le — Pack a uint16_t into a byte buffer (little-endian).
 *------------------------------------------------------------------------*/
static inline void pack_u16_le(uint8_t *buf, uint16_t val)
{
    buf[0] = (uint8_t)(val & 0xFF);
    buf[1] = (uint8_t)(val >> 8);
}

/*==========================================================================
 * main — BMS firmware entry point
 *========================================================================*/
int main(void)
{
    uint8_t  nfc_buf[240];
    uint8_t  nfc_len;
    uint8_t  challenge[16];
    uint8_t  response[16];
    uint8_t  report[16];
    afe_data_t sensor;
    int      ret;
    int      retry;

    /*======================================================================
     * STEP 1: NFC HANDSHAKE — Wait for charging station
     *
     * The charger broadcasts a beacon packet via NFC.  The first 4 bytes
     * must be the magic number MAGIC_HANDSHAKE (0xBEEF_1234).
     * We poll for up to ~1 million iterations (~seconds at 50 MHz).
     *====================================================================*/
    {
        int handshake_ok = 0;
        int poll_cnt;

        /* Signal that we are ready to receive NFC data */
        REG_WRITE(NFC_CTRL, NFC_CTRL_RX_READY);
        memory_barrier();

        for (poll_cnt = 0; poll_cnt < 1000000; poll_cnt++) {
            uint32_t status = REG_READ(NFC_STATUS);
            if (status & NFC_STATUS_RX_NEW) {
                /* Data arrived — read mailbox */
                ret = nfc_recv(nfc_buf, &nfc_len);
                if (ret != 0 || nfc_len < 20) {
                    /* Bad packet, re-arm and keep polling */
                    REG_WRITE(NFC_CTRL, NFC_CTRL_RX_READY);
                    memory_barrier();
                    continue;
                }

                /* Check magic number (little-endian) */
                uint32_t magic = (uint32_t)nfc_buf[0]
                               | ((uint32_t)nfc_buf[1] << 8)
                               | ((uint32_t)nfc_buf[2] << 16)
                               | ((uint32_t)nfc_buf[3] << 24);

                if (magic == MAGIC_HANDSHAKE) {
                    handshake_ok = 1;
                    break;
                }

                /* Wrong magic — re-arm RX and keep polling */
                REG_WRITE(NFC_CTRL, NFC_CTRL_RX_READY);
                memory_barrier();
            }
        }

        if (!handshake_ok)
            halt(ERR_NFC_TIMEOUT);
    }

    /*======================================================================
     * STEP 2: AUTHENTICATION — Prove identity to charger
     *
     * The handshake packet contains a 16-byte challenge at bytes [4..19].
     * We encrypt it using the Secure Element (AES-128) and send back
     * the ciphertext.  The charger verifies it matches the expected
     * response for a genuine battery.
     *====================================================================*/
    {
        int i;

        /* Extract 16-byte challenge from NFC receive buffer */
        for (i = 0; i < 16; i++)
            challenge[i] = nfc_buf[4 + i];

        /* Encrypt challenge using the Secure Element */
        ret = sec_encrypt(challenge, response);
        if (ret != 0) {
            /* Encryption failed — send error code via NFC and halt */
            nfc_buf[0] = ERR_AUTH_ENCRYPT;
            nfc_send(nfc_buf, 1);
            halt(ERR_AUTH_ENCRYPT);
        }

        /* Send 16-byte encrypted response back to charger */
        ret = nfc_send(response, 16);
        if (ret != 0)
            halt(ERR_NFC_SEND);

        /* Wait for ACK from charger */
        REG_WRITE(NFC_CTRL, NFC_CTRL_RX_READY);
        memory_barrier();

        ret = nfc_recv(nfc_buf, &nfc_len);
        if (ret != 0)
            halt(ERR_NFC_RECV);

        /* Check ACK byte */
        if (nfc_buf[0] != AUTH_ACK_OK)
            halt(ERR_AUTH_NACK);
    }

    /*======================================================================
     * STEP 3: SAMPLE SENSORS — Read V, I, T from AFE
     *
     * The AFE bridge sequences 3 SPI transactions to the external ADC.
     * We retry up to 3 times on failure before giving up.
     *====================================================================*/
    {
        int ok = 0;
        for (retry = 0; retry < 3; retry++) {
            ret = afe_sample(&sensor);
            if (ret == 0) {
                ok = 1;
                break;
            }
        }
        if (!ok)
            halt(ERR_AFE_SAMPLE);
    }

    /*======================================================================
     * STEP 4: COMPUTE SOH/SOC — Hardware MAC accelerator
     *
     * SOH (State of Health) is a weighted sum of sensor readings:
     *   SOH_raw = 256×V + 128×I + 64×T
     *
     * We normalize to a percentage:
     *   SOH% = SOH_raw × 100 / MAX_SOH_RAW
     *
     * SOC (State of Charge) is estimated from voltage alone via a
     * lookup table with linear interpolation.
     *====================================================================*/
    uint8_t soh_pct;
    uint8_t soc_pct;
    {
        int16_t values[3];
        int32_t soh_raw;

        values[0] = (int16_t)sensor.voltage;
        values[1] = (int16_t)sensor.current;
        values[2] = (int16_t)sensor.temp;

        soh_raw = mac_dot_product(soh_weights, values, 3);

        /* Clamp negative to zero (shouldn't happen with valid sensor data) */
        if (soh_raw < 0) soh_raw = 0;

        /* Normalize to 0..100% using integer arithmetic.
         * Multiply by 100 first, then divide by MAX to preserve precision.
         * MAX_SOH_RAW is ~1.7M, so soh_raw*100 fits in 32-bit if soh_raw < 21M. */
        soh_pct = (uint8_t)((soh_raw * 100) / MAX_SOH_RAW);
        if (soh_pct > 100) soh_pct = 100;

        soc_pct = compute_soc(sensor.voltage);
    }

    /*======================================================================
     * STEP 5: SEND REPORT — Transmit battery status via NFC
     *
     * Payload format (16 bytes, little-endian):
     *   [0]    SOH percentage (0..100)
     *   [1]    SOC percentage (0..100)
     *   [2:3]  Voltage  (uint16_t LE)
     *   [4:5]  Current  (uint16_t LE)
     *   [6:7]  Temp     (uint16_t LE)
     *   [8:15] Reserved (zero-filled)
     *====================================================================*/
    {
        int i;

        report[0] = soh_pct;
        report[1] = soc_pct;
        pack_u16_le(&report[2], sensor.voltage);
        pack_u16_le(&report[4], sensor.current);
        pack_u16_le(&report[6], sensor.temp);

        /* Zero reserved bytes */
        for (i = 8; i < 16; i++)
            report[i] = 0x00;

        ret = nfc_send(report, 16);
        if (ret != 0)
            halt(ERR_NFC_SEND);
    }

    /*======================================================================
     * STEP 6: SLEEP / IDLE — Wait for next event
     *
     * PicoRV32 has no WFI instruction.  We enter a tight polling loop
     * waiting for the next NFC handshake (e.g., battery removed and
     * re-inserted, or periodic status request from charger).
     *
     * In a real product this would be replaced by a low-power mode
     * controlled by an external PMU.
     *====================================================================*/
    while (1) {
        REG_WRITE(NFC_CTRL, NFC_CTRL_RX_READY);
        memory_barrier();

        /* Poll NFC for new commands from charger */
        if (REG_READ(NFC_STATUS) & NFC_STATUS_RX_NEW) {
            /* Could implement additional command handling here:
             *   - Re-sample sensors
             *   - Re-authenticate
             *   - Firmware update
             * For now, just loop back to idle after reading. */
        }
    }

    /* Never reached */
    return 0;
}
