/*============================================================================
 * afe.c — AFE Bridge (BMS Frontend) Driver Implementation
 *
 * Triggers the SPI sequencer inside afe_bridge.v which reads three ADC
 * channels (Voltage, Current, Temperature) from the external AFE chip.
 *
 * Flow:
 *   1. Write CTRL.start_sample = 1
 *   2. Poll CTRL.busy until it clears (with timeout)
 *   3. Check STATUS.data_valid
 *   4. Read VOLTAGE, CURRENT, TEMP registers
 *
 * Author: Embedded Firmware Engineer
 * Date:   2026-04-06
 *==========================================================================*/

#include "afe.h"
#include "bms_regs.h"

int afe_sample(afe_data_t *out)
{
    int timeout;

    /* ------------------------------------------------------------------
     * 1. Trigger the sampling FSM by writing start_sample = 1.
     *    The hardware auto-clears this bit once the FSM starts.
     * ----------------------------------------------------------------*/
    REG_WRITE(AFE_CTRL, AFE_CTRL_START);
    memory_barrier();  /* Ensure the write reaches hardware before polling */

    /* ------------------------------------------------------------------
     * 2. Wait for the module to finish (busy flag goes low).
     *    The FSM sequences 3 SPI transactions: V → I → T.
     * ----------------------------------------------------------------*/
    timeout = POLL_TIMEOUT;
    while (REG_READ(AFE_CTRL) & AFE_CTRL_BUSY) {
        if (--timeout == 0)
            return -1;   /* Timed out waiting for busy to clear */
    }

    /* ------------------------------------------------------------------
     * 3. Check that all three readings are valid.
     *    data_valid is set by hardware after the last SPI transaction.
     * ----------------------------------------------------------------*/
    if (!(REG_READ(AFE_STATUS) & AFE_STATUS_VALID))
        return -1;  /* Data not valid — possible SPI error */

    /* Check for SPI error flag */
    if (REG_READ(AFE_STATUS) & AFE_STATUS_ERR)
        return -1;

    /* ------------------------------------------------------------------
     * 4. Read results.  The registers are 32-bit but only [15:0] are
     *    meaningful.  We mask to 16 bits for safety.
     * ----------------------------------------------------------------*/
    out->voltage = (uint16_t)(REG_READ(AFE_VOLTAGE) & 0xFFFF);
    out->current = (uint16_t)(REG_READ(AFE_CURRENT) & 0xFFFF);
    out->temp    = (uint16_t)(REG_READ(AFE_TEMP)    & 0xFFFF);

    return 0;  /* Success */
}
