/*============================================================================
 * bms_logic.c — BMS Application Logic Implementation
 *
 * Implements SOC estimation via voltage lookup table with linear
 * interpolation between 10 calibration points.
 *
 * Author: Embedded Firmware Engineer
 * Date:   2026-04-06
 *==========================================================================*/

#include "bms_logic.h"

/*--------------------------------------------------------------------------
 * SOC Lookup Table — Li-ion typical discharge curve
 *
 * Each entry: { voltage_mV, soc_percent }
 * Must be sorted by voltage in ascending order.
 *------------------------------------------------------------------------*/
typedef struct {
    uint16_t mv;    /* Voltage in millivolts */
    uint8_t  soc;   /* SOC percentage        */
} soc_point_t;

static const soc_point_t soc_table[] = {
    { 3000,   0 },
    { 3200,  10 },
    { 3400,  20 },
    { 3500,  30 },
    { 3600,  40 },
    { 3700,  50 },
    { 3800,  65 },
    { 3900,  80 },
    { 4050,  90 },
    { 4200, 100 },
};

#define SOC_TABLE_LEN  (sizeof(soc_table) / sizeof(soc_table[0]))

uint8_t compute_soc(uint16_t voltage)
{
    int i;

    /* Clamp to range */
    if (voltage <= soc_table[0].mv)
        return soc_table[0].soc;
    if (voltage >= soc_table[SOC_TABLE_LEN - 1].mv)
        return soc_table[SOC_TABLE_LEN - 1].soc;

    /* Find the bracket: soc_table[i-1].mv < voltage <= soc_table[i].mv */
    for (i = 1; i < (int)SOC_TABLE_LEN; i++) {
        if (voltage <= soc_table[i].mv) {
            /* Linear interpolation between points i-1 and i:
             *
             *   soc = soc[i-1] + (voltage - mv[i-1]) * (soc[i] - soc[i-1])
             *                     ─────────────────────────────────────────
             *                              (mv[i] - mv[i-1])
             *
             * All arithmetic is unsigned 32-bit to avoid overflow.
             */
            uint32_t v_lo  = soc_table[i - 1].mv;
            uint32_t v_hi  = soc_table[i].mv;
            uint32_t s_lo  = soc_table[i - 1].soc;
            uint32_t s_hi  = soc_table[i].soc;

            uint32_t numer = ((uint32_t)voltage - v_lo) * (s_hi - s_lo);
            uint32_t denom = v_hi - v_lo;

            return (uint8_t)(s_lo + numer / denom);
        }
    }

    /* Should never reach here */
    return 0;
}
