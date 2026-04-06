/*============================================================================
 * bms_regs.h — Smart BMS IC Hardware Register Definitions
 *
 * All peripheral registers for the Smart BMS SoC.
 * Uses volatile pointers to prevent compiler optimisation of MMIO accesses.
 *
 * Memory Map:
 *   0x0000_0000  SRAM (256 KB — code, data, stack)
 *   0x4000_1000  AFE Bridge     (BMS Frontend — SPI to external ADC)
 *   0x4000_2000  Security Engine (I2C to external Secure Element)
 *   0x4000_3000  NFC Mailbox    (shared buffer for NFC controller)
 *   0x4000_4000  AI/MAC Unit    (hardware multiply-accumulate)
 *
 * Author: Embedded Firmware Engineer
 * Date:   2026-04-06
 *==========================================================================*/

#ifndef BMS_REGS_H
#define BMS_REGS_H

#include <stdint.h>

/*--------------------------------------------------------------------------
 * MMIO helpers
 *
 * volatile ensures the compiler always emits a load/store for every access,
 * even if the surrounding code would otherwise allow it to be optimised away
 * or reordered.
 *------------------------------------------------------------------------*/
#define REG_WRITE(addr, val)  (*(volatile uint32_t *)(addr) = (val))
#define REG_READ(addr)        (*(volatile uint32_t *)(addr))

/*--------------------------------------------------------------------------
 * RISC-V fence instruction — acts as a full memory barrier.
 * On PicoRV32 this is mostly a compiler barrier (the core is in-order),
 * but it guarantees that the compiler does not reorder stores/loads
 * across the barrier.
 *------------------------------------------------------------------------*/
static inline void memory_barrier(void)
{
    __asm__ volatile("fence" ::: "memory");
}

/*==========================================================================
 * AFE Bridge (BMS Frontend) — 0x4000_1000
 *
 * Communicates with external Analog Front-End via SPI.
 * Reads Voltage, Current, Temperature ADC values.
 *========================================================================*/
#define AFE_BASE        0x40001000

#define AFE_CTRL        (AFE_BASE + 0x00)
#define AFE_VOLTAGE     (AFE_BASE + 0x04)
#define AFE_CURRENT     (AFE_BASE + 0x08)
#define AFE_TEMP        (AFE_BASE + 0x0C)
#define AFE_STATUS      (AFE_BASE + 0x10)

/* CTRL bit fields */
#define AFE_CTRL_START  (1 << 0)   /* W1S: write 1 to trigger sampling    */
#define AFE_CTRL_BUSY   (1 << 1)   /* RO:  high while FSM is running      */

/* STATUS bit fields */
#define AFE_STATUS_VALID (1 << 0)  /* RO:  all 3 readings complete        */
#define AFE_STATUS_ERR   (1 << 1)  /* RO:  SPI error (reserved)           */

/*==========================================================================
 * Security Engine — 0x4000_2000
 *
 * I2C master to external Secure Element for AES-128 / ECDSA-256.
 * Firmware writes 16 bytes into DIN, triggers encrypt/decrypt,
 * reads 16 bytes from DOUT.
 *========================================================================*/
#define SEC_BASE        0x40002000

#define SEC_CTRL        (SEC_BASE + 0x00)
#define SEC_STATUS      (SEC_BASE + 0x04)
#define SEC_ADDR        (SEC_BASE + 0x08)
#define SEC_DIN0        (SEC_BASE + 0x0C)
#define SEC_DIN1        (SEC_BASE + 0x10)
#define SEC_DIN2        (SEC_BASE + 0x14)
#define SEC_DIN3        (SEC_BASE + 0x18)
#define SEC_DOUT0       (SEC_BASE + 0x1C)
#define SEC_DOUT1       (SEC_BASE + 0x20)
#define SEC_DOUT2       (SEC_BASE + 0x24)
#define SEC_DOUT3       (SEC_BASE + 0x28)

/* CTRL bit fields */
#define SEC_CTRL_START  (1 << 0)   /* W1S: trigger operation              */
#define SEC_CTRL_ENC    (1 << 1)   /* 1 = encrypt, 0 = decrypt            */
#define SEC_CTRL_BUSY   (1 << 2)   /* RO:  I2C transaction in progress    */

/* STATUS bit fields */
#define SEC_STATUS_DONE (1 << 0)   /* RO:  operation completed            */
#define SEC_STATUS_ERR  (1 << 1)   /* RO:  I2C bus error                  */
#define SEC_STATUS_NACK (1 << 2)   /* RO:  SE did not ACK address         */

/*==========================================================================
 * NFC Mailbox — 0x4000_3000
 *
 * 240-byte shared buffer between RISC-V and external NFC controller.
 * TX: CPU writes data → set tx_req → NFC ctrl reads & transmits.
 * RX: NFC ctrl writes → rx_new_data flag → CPU reads.
 *========================================================================*/
#define NFC_BASE        0x40003000

#define NFC_CTRL        (NFC_BASE + 0x00)
#define NFC_STATUS      (NFC_BASE + 0x04)
#define NFC_LEN         (NFC_BASE + 0x08)
#define NFC_MAILBOX     (NFC_BASE + 0x10)  /* 240-byte region starts here */

/* CTRL bit fields */
#define NFC_CTRL_TX_REQ   (1 << 0) /* W1S: request NFC TX                 */
#define NFC_CTRL_RX_READY (1 << 1) /* CPU ready to receive RX data        */
#define NFC_CTRL_BUSY     (1 << 2) /* RO:  TX or RX in progress           */

/* STATUS bit fields */
#define NFC_STATUS_TX_DONE (1 << 0) /* RO: TX completed                   */
#define NFC_STATUS_RX_NEW  (1 << 1) /* RO: new RX data available          */
#define NFC_STATUS_ERR     (1 << 2) /* RO: timeout or collision           */

/*==========================================================================
 * AI / MAC Unit — 0x4000_4000
 *
 * Hardware multiply-accumulate for SoH (State of Health) prediction.
 * Performs: ACCUM += OP_A * OP_B each time start is pulsed.
 *========================================================================*/
#define MAC_BASE        0x40004000

#define MAC_CTRL        (MAC_BASE + 0x00)
#define MAC_OP_A        (MAC_BASE + 0x04)
#define MAC_OP_B        (MAC_BASE + 0x08)
#define MAC_ACCUM       (MAC_BASE + 0x0C)
#define MAC_RESULT      (MAC_BASE + 0x10)
#define MAC_STATUS      (MAC_BASE + 0x14)

/* CTRL bit fields */
#define MAC_CTRL_START  (1 << 0)   /* W1S: trigger one MAC operation      */
#define MAC_CTRL_CLEAR  (1 << 1)   /* W1S: clear accumulator to zero      */
#define MAC_CTRL_BUSY   (1 << 2)   /* RO:  MAC in progress                */

/* STATUS bit fields */
#define MAC_STATUS_DONE (1 << 0)   /* RO:  MAC operation complete         */
#define MAC_STATUS_OVF  (1 << 1)   /* RO:  accumulator overflow           */

/*--------------------------------------------------------------------------
 * Common timeout value — number of polling iterations before giving up.
 * At 50 MHz, 10000 iterations ≈ a few hundred microseconds.
 *------------------------------------------------------------------------*/
#define POLL_TIMEOUT    10000

#endif /* BMS_REGS_H */
