#ifndef ADC_H
#define ADC_H

#include <stdint.h>
/**
 * Read the analog input AIN0.
 * @return: A 12-bit value (0-4095) representing the voltage on PE3 (AIN0).
 */
uint16_t ADC0_ReadAIN0(void); // Needed in (temperature.c)

#endif
