/*============================================================================
 * bms_logic.h — BMS Application Logic
 *
 * SOC lookup table, SOH normalization, and protocol constants.
 *==========================================================================*/

#ifndef BMS_LOGIC_H
#define BMS_LOGIC_H

#include <stdint.h>

/*--------------------------------------------------------------------------
 * Protocol Constants
 *------------------------------------------------------------------------*/
#define MAGIC_HANDSHAKE  0xBEEF1234u   /* NFC handshake magic number      */
#define AUTH_ACK_OK      0x01          /* Authentication success ACK byte  */
#define AUTH_ACK_FAIL    0x00          /* Authentication failure           */

/*--------------------------------------------------------------------------
 * SOH Normalization
 *
 * MAX_SOH_RAW is the theoretical maximum weighted sum when sensors
 * report the best possible values:
 *   Voltage = 4200  (4.2V fully charged)
 *   Current = 5000  (5A max rated)
 *   Temp    = 600   (60.0°C max operating — scaled ×10)
 *
 *   MAX_SOH_RAW = 256×4200 + 128×5000 + 64×600
 *               = 1,075,200 + 640,000 + 38,400
 *               = 1,753,600
 *------------------------------------------------------------------------*/
#define MAX_SOH_RAW  (256 * 4200 + 128 * 5000 + 64 * 600)

/*--------------------------------------------------------------------------
 * compute_soc — Estimate State-of-Charge from voltage.
 *
 * Uses a 10-point lookup table with linear interpolation.
 * Voltage is raw 16-bit ADC counts representing millivolts.
 *
 * Table (Li-ion typical discharge curve):
 *   3000 mV → 0%     3200 mV → 10%    3400 mV → 20%
 *   3500 mV → 30%    3600 mV → 40%    3700 mV → 50%
 *   3800 mV → 65%    3900 mV → 80%    4050 mV → 90%
 *   4200 mV → 100%
 *
 * @param voltage   Raw ADC voltage in millivolts.
 * @return          SOC percentage (0..100).
 *------------------------------------------------------------------------*/
uint8_t compute_soc(uint16_t voltage);

#endif /* BMS_LOGIC_H */
