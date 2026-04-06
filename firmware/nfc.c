/*============================================================================
 * nfc.c — NFC Mailbox Driver Implementation
 *
 * Interacts with nfc_mailbox.v hardware to send/receive NFC payloads.
 *
 * TX flow:
 *   1. Copy data into mailbox word-by-word (4 bytes per 32-bit word)
 *   2. Set LEN register
 *   3. Write CTRL.tx_req = 1
 *   4. Poll STATUS.tx_done
 *
 * RX flow:
 *   1. Set CTRL.rx_ready = 1
 *   2. Poll STATUS.rx_new_data
 *   3. Read mailbox into user buffer
 *
 * The mailbox region starts at NFC_BASE + 0x10 and is 240 bytes (60 words).
 *
 * Author: Embedded Firmware Engineer
 * Date:   2026-04-06
 *==========================================================================*/

#include "nfc.h"
#include "bms_regs.h"

int nfc_send(const uint8_t *data, uint8_t len)
{
    int timeout;
    uint32_t word;
    int i;

    if (len == 0 || len > 240)
        return -1;

    /* ------------------------------------------------------------------
     * 1. Copy data into mailbox, packing 4 bytes per 32-bit word.
     *    The mailbox is mapped at NFC_MAILBOX (0x10 offset).
     *    Each word address increments by 4.
     * ----------------------------------------------------------------*/
    for (i = 0; i < len; i += 4) {
        word = 0;
        /* Pack up to 4 bytes into one word (little-endian byte order) */
        word |= (uint32_t)data[i];
        if (i + 1 < len) word |= ((uint32_t)data[i + 1] << 8);
        if (i + 2 < len) word |= ((uint32_t)data[i + 2] << 16);
        if (i + 3 < len) word |= ((uint32_t)data[i + 3] << 24);

        REG_WRITE(NFC_MAILBOX + i, word);  /* i is already byte-aligned to 4 */
    }

    /* ------------------------------------------------------------------
     * 2. Set the length register.
     * ----------------------------------------------------------------*/
    REG_WRITE(NFC_LEN, (uint32_t)len);

    /* ------------------------------------------------------------------
     * 3. Trigger TX.
     * ----------------------------------------------------------------*/
    REG_WRITE(NFC_CTRL, NFC_CTRL_TX_REQ);
    memory_barrier();

    /* ------------------------------------------------------------------
     * 4. Poll STATUS.tx_done.
     * ----------------------------------------------------------------*/
    timeout = POLL_TIMEOUT;
    while (1) {
        uint32_t status = REG_READ(NFC_STATUS);
        if (status & NFC_STATUS_ERR)
            return -1;  /* NFC controller reported error */
        if (status & NFC_STATUS_TX_DONE)
            break;
        if (--timeout == 0)
            return -1;
    }

    return 0;
}

int nfc_recv(uint8_t *buf, uint8_t *len)
{
    int i;
    int timeout;
    uint32_t word;

    /* ------------------------------------------------------------------
     * 1. Poll for rx_new_data flag.
     * ----------------------------------------------------------------*/
    timeout = POLL_TIMEOUT;
    while (!(REG_READ(NFC_STATUS) & NFC_STATUS_RX_NEW)) {
        if (REG_READ(NFC_STATUS) & NFC_STATUS_ERR)
            return -1;
        if (--timeout == 0)
            return -1;
    }

    /* ------------------------------------------------------------------
     * 3. Read the LEN register to know how many bytes were received.
     *    Note: in the current hardware the RX path does not auto-update
     *    LEN.  For now, firmware can read a fixed number of words from
     *    the mailbox.  We read 240 bytes (the full mailbox) and let the
     *    caller decide how many are meaningful.
     *
     *    In a real product the NFC controller would set LEN via a
     *    separate register or the protocol would include a length field.
     * ----------------------------------------------------------------*/
    uint8_t rx_len = (uint8_t)(REG_READ(NFC_LEN) & 0xFF);
    if (rx_len == 0) rx_len = 240;  /* Default: full mailbox */
    *len = rx_len;

    /* ------------------------------------------------------------------
     * 4. Read mailbox into user buffer.
     * ----------------------------------------------------------------*/
    for (i = 0; i < rx_len; i += 4) {
        word = REG_READ(NFC_MAILBOX + i);
        buf[i] = (uint8_t)(word);
        if (i + 1 < rx_len) buf[i + 1] = (uint8_t)(word >> 8);
        if (i + 2 < rx_len) buf[i + 2] = (uint8_t)(word >> 16);
        if (i + 3 < rx_len) buf[i + 3] = (uint8_t)(word >> 24);
    }

    return 0;
}
