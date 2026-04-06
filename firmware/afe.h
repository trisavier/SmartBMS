/*============================================================================
 * afe.h — AFE Bridge (BMS Frontend) Driver
 *
 * Reads Voltage, Current, Temperature from external AFE chip via SPI.
 *==========================================================================*/

#ifndef AFE_H
#define AFE_H

#include <stdint.h>

/* Packed ADC readings from a single sampling cycle */
typedef struct {
    uint16_t voltage;   /* Raw 16-bit ADC voltage count   */
    uint16_t current;   /* Raw 16-bit ADC current count   */
    uint16_t temp;      /* Raw 16-bit ADC temperature count */
} afe_data_t;

/*--------------------------------------------------------------------------
 * afe_sample — Trigger one V/I/T sampling cycle and return results.
 *
 * @param out   Pointer to afe_data_t struct to fill with readings.
 * @return      0 on success, -1 on timeout or SPI error.
 *
 * The function is blocking: it polls CTRL.busy and STATUS.data_valid.
 *------------------------------------------------------------------------*/
int afe_sample(afe_data_t *out);

#endif /* AFE_H */
