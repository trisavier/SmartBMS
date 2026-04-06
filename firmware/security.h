/*============================================================================
 * security.h — Security Engine Driver
 *
 * Provides encrypt/decrypt via I2C to external Secure Element (SE).
 * Each operation processes exactly 16 bytes (128-bit block).
 *==========================================================================*/

#ifndef SECURITY_H
#define SECURITY_H

#include <stdint.h>

/*--------------------------------------------------------------------------
 * sec_encrypt — Encrypt 16 bytes using AES-128 on the Secure Element.
 *
 * @param in    Pointer to 16-byte plaintext buffer.
 * @param out   Pointer to 16-byte ciphertext buffer (output).
 * @return      0 on success, -1 on I2C error / NACK / timeout.
 *------------------------------------------------------------------------*/
int sec_encrypt(const uint8_t *in, uint8_t *out);

/*--------------------------------------------------------------------------
 * sec_decrypt — Decrypt 16 bytes using AES-128 on the Secure Element.
 *
 * @param in    Pointer to 16-byte ciphertext buffer.
 * @param out   Pointer to 16-byte plaintext buffer (output).
 * @return      0 on success, -1 on I2C error / NACK / timeout.
 *------------------------------------------------------------------------*/
int sec_decrypt(const uint8_t *in, uint8_t *out);

#endif /* SECURITY_H */
