/*============================================================================
 * security.c — Security Engine Driver Implementation
 *
 * Controls the security_engine.v hardware which communicates with an
 * external Secure Element over I2C to perform AES-128 operations.
 *
 * Data packing:
 *   The SE expects 16 bytes packed into 4 × 32-bit DIN registers in
 *   little-endian order:
 *     DIN0 = { in[3], in[2], in[1], in[0] }
 *     DIN1 = { in[7], in[6], in[5], in[4] }
 *     ...
 *   The hardware security_engine.v already handles byte-lane extraction
 *   in this order, so we pack directly from the byte array.
 *
 * Author: Embedded Firmware Engineer
 * Date:   2026-04-06
 *==========================================================================*/

#include "security.h"
#include "bms_regs.h"

/*--------------------------------------------------------------------------
 * Helper: pack 16 bytes into 4 DIN registers (little-endian word order)
 *------------------------------------------------------------------------*/
static void pack_din(const uint8_t *data)
{
    REG_WRITE(SEC_DIN0, (uint32_t)data[0]        | ((uint32_t)data[1]  << 8)
                      | ((uint32_t)data[2]  << 16) | ((uint32_t)data[3]  << 24));
    REG_WRITE(SEC_DIN1, (uint32_t)data[4]        | ((uint32_t)data[5]  << 8)
                      | ((uint32_t)data[6]  << 16) | ((uint32_t)data[7]  << 24));
    REG_WRITE(SEC_DIN2, (uint32_t)data[8]        | ((uint32_t)data[9]  << 8)
                      | ((uint32_t)data[10] << 16) | ((uint32_t)data[11] << 24));
    REG_WRITE(SEC_DIN3, (uint32_t)data[12]       | ((uint32_t)data[13] << 8)
                      | ((uint32_t)data[14] << 16) | ((uint32_t)data[15] << 24));
}

/*--------------------------------------------------------------------------
 * Helper: unpack 4 DOUT registers into 16 bytes
 *------------------------------------------------------------------------*/
static void unpack_dout(uint8_t *data)
{
    uint32_t w;

    w = REG_READ(SEC_DOUT0);
    data[0]  = (uint8_t)(w);       data[1]  = (uint8_t)(w >> 8);
    data[2]  = (uint8_t)(w >> 16); data[3]  = (uint8_t)(w >> 24);

    w = REG_READ(SEC_DOUT1);
    data[4]  = (uint8_t)(w);       data[5]  = (uint8_t)(w >> 8);
    data[6]  = (uint8_t)(w >> 16); data[7]  = (uint8_t)(w >> 24);

    w = REG_READ(SEC_DOUT2);
    data[8]  = (uint8_t)(w);       data[9]  = (uint8_t)(w >> 8);
    data[10] = (uint8_t)(w >> 16); data[11] = (uint8_t)(w >> 24);

    w = REG_READ(SEC_DOUT3);
    data[12] = (uint8_t)(w);       data[13] = (uint8_t)(w >> 8);
    data[14] = (uint8_t)(w >> 16); data[15] = (uint8_t)(w >> 24);
}

/*--------------------------------------------------------------------------
 * Common transaction: pack data, trigger, wait, unpack result.
 *
 * @param encrypt   1 for encrypt (CMD 0x01), 0 for decrypt (CMD 0x02)
 *------------------------------------------------------------------------*/
static int sec_transact(const uint8_t *in, uint8_t *out, int encrypt)
{
    int timeout;
    uint32_t status;

    /* 1. Load input data into DIN registers */
    pack_din(in);

    /* 2. Set Secure Element I2C address (7-bit, default 0x55) */
    REG_WRITE(SEC_ADDR, 0x55);

    /* 3. Trigger: set start=1, enc_dec bit according to operation.
     *    CTRL[0]=start, CTRL[1]=enc_dec (1=encrypt, 0=decrypt). */
    REG_WRITE(SEC_CTRL, SEC_CTRL_START | (encrypt ? SEC_CTRL_ENC : 0));
    memory_barrier();  /* Ensure trigger write reaches HW before polling */

    /* 4. Poll STATUS.done — the hardware clears busy and sets done
     *    after completing the full I2C write+read sequence. */
    timeout = POLL_TIMEOUT;
    while (1) {
        status = REG_READ(SEC_STATUS);

        /* Check for errors first */
        if (status & SEC_STATUS_NACK)
            return -1;  /* SE did not acknowledge — chip missing or wrong addr */
        if (status & SEC_STATUS_ERR)
            return -1;  /* I2C bus error */

        /* Check for completion */
        if (status & SEC_STATUS_DONE)
            break;

        if (--timeout == 0)
            return -1;  /* Timed out */
    }

    /* 5. Unpack result from DOUT registers into output buffer */
    unpack_dout(out);

    return 0;
}

int sec_encrypt(const uint8_t *in, uint8_t *out)
{
    return sec_transact(in, out, 1);
}

int sec_decrypt(const uint8_t *in, uint8_t *out)
{
    return sec_transact(in, out, 0);
}
