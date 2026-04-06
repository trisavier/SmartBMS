/*============================================================================
 * mac.h — AI/MAC Unit Driver
 *
 * Hardware multiply-accumulate for SoH predictions.
 * Computes: ACCUM += A * B per pulse.
 *==========================================================================*/

#ifndef MAC_H
#define MAC_H

#include <stdint.h>

/*--------------------------------------------------------------------------
 * mac_clear — Reset the hardware accumulator to zero.
 *------------------------------------------------------------------------*/
void mac_clear(void);

/*--------------------------------------------------------------------------
 * mac_accumulate — Perform one MAC operation: ACCUM += a * b.
 *
 * @param a   16-bit signed operand A.
 * @param b   16-bit signed operand B.
 * @return    Current value of the accumulator after the operation.
 *            Returns 0x80000000 on timeout (unlikely for single-cycle MAC).
 *------------------------------------------------------------------------*/
int32_t mac_accumulate(int16_t a, int16_t b);

/*--------------------------------------------------------------------------
 * mac_dot_product — Compute dot product of two int16 vectors.
 *
 * result = Σ weights[i] * values[i]  for i = 0..n-1
 *
 * Clears the accumulator first, then performs n MAC operations.
 *
 * @param weights  Pointer to weight vector (int16_t[n]).
 * @param values   Pointer to value vector  (int16_t[n]).
 * @param n        Number of elements.
 * @return         Dot product as int32, or 0x80000000 on error.
 *------------------------------------------------------------------------*/
int32_t mac_dot_product(const int16_t *weights,
                        const int16_t *values, int n);

#endif /* MAC_H */
