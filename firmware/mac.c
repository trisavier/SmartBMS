/*============================================================================
 * mac.c — AI/MAC Unit Driver Implementation
 *
 * Drives the hardware MAC accelerator at 0x4000_4000.
 * Each mac_accumulate() call writes two operands, pulses start,
 * and reads back the running sum.
 *
 * For a dot product of n elements, the loop runs entirely in hardware
 * with only register reads/writes — no software multiply needed.
 *
 * Author: Embedded Firmware Engineer
 * Date:   2026-04-06
 *==========================================================================*/

#include "mac.h"
#include "bms_regs.h"

void mac_clear(void)
{
    /* Pulse CTRL.clear to reset the accumulator to zero.
     * The hardware auto-clears this bit after one cycle. */
    REG_WRITE(MAC_CTRL, MAC_CTRL_CLEAR);
    memory_barrier();
}

int32_t mac_accumulate(int16_t a, int16_t b)
{
    int timeout;

    /* ------------------------------------------------------------------
     * 1. Write operands.
     *    OP_A and OP_B are 32-bit registers but only the lower 16 bits
     *    are used.  Sign-extension is handled by the hardware.
     * ----------------------------------------------------------------*/
    REG_WRITE(MAC_OP_A, (uint32_t)(uint16_t)a);
    REG_WRITE(MAC_OP_B, (uint32_t)(uint16_t)b);

    /* ------------------------------------------------------------------
     * 2. Trigger one MAC operation.
     * ----------------------------------------------------------------*/
    REG_WRITE(MAC_CTRL, MAC_CTRL_START);
    memory_barrier();

    /* ------------------------------------------------------------------
     * 3. Poll STATUS.done.
     *    For a single-cycle multiplier this completes almost instantly,
     *    but we still include a timeout for robustness.
     * ----------------------------------------------------------------*/
    timeout = POLL_TIMEOUT;
    while (!(REG_READ(MAC_STATUS) & MAC_STATUS_DONE)) {
        if (--timeout == 0)
            return (int32_t)0x80000000;  /* Error sentinel */
    }

    /* ------------------------------------------------------------------
     * 4. Read the current accumulator value.
     * ----------------------------------------------------------------*/
    return (int32_t)REG_READ(MAC_RESULT);
}

int32_t mac_dot_product(const int16_t *weights,
                        const int16_t *values, int n)
{
    int i;
    int32_t result;

    /* Clear accumulator before starting the dot product */
    mac_clear();

    for (i = 0; i < n; i++) {
        result = mac_accumulate(weights[i], values[i]);
        if (result == (int32_t)0x80000000)
            return result;  /* Propagate error */
    }

    /* Final result is already in `result` from the last iteration.
     * Alternatively read MAC_RESULT one more time for safety: */
    return (int32_t)REG_READ(MAC_RESULT);
}
