/*============================================================================
 * nfc.h — NFC Mailbox Driver
 *
 * TX/RX to/from external NFC controller via 240-byte shared mailbox.
 *==========================================================================*/

#ifndef NFC_H
#define NFC_H

#include <stdint.h>

/*--------------------------------------------------------------------------
 * nfc_send — Transmit data via NFC.
 *
 * Copies `len` bytes into the hardware mailbox, sets LEN, triggers TX.
 * Blocks until tx_done or timeout.
 *
 * @param data  Pointer to data buffer to send.
 * @param len   Number of bytes (1..240).
 * @return      0 on success, -1 on error/timeout.
 *------------------------------------------------------------------------*/
int nfc_send(const uint8_t *data, uint8_t len);

/*--------------------------------------------------------------------------
 * nfc_recv — Receive data from NFC.
 *
 * Sets CTRL.rx_ready, then polls STATUS.rx_new_data.
 * When data arrives, reads mailbox into buf and returns byte count.
 *
 * @param buf   Pointer to output buffer (must be >= 240 bytes).
 * @param len   Output: number of bytes received.
 * @return      0 on success, -1 on timeout.
 *------------------------------------------------------------------------*/
int nfc_recv(uint8_t *buf, uint8_t *len);

#endif /* NFC_H */
