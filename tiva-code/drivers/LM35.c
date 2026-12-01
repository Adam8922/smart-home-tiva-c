
#include "LM35.h"
#include "ADC.h"

#define ADC_MAX_VALUE       4095.0f
#define ADC_REFERENCE_VOLT  3.3f
#define LM35_SCALE_FACTOR   100.0f


void LM35_Init(void)
{
    ADC0_Init();
}


float LM35_GetTemperature(void)
{
    /* Get raw ADC reading */
    uint32_t adcValue = ADC0_Read();

    /* Convert ADC value into voltage */
    float voltage = ((float)adcValue * ADC_REFERENCE_VOLT)
                    / ADC_MAX_VALUE;

    /* LM35: 10 mV per degree Celsius
       Therefore: Temperature = Voltage * 100
    */
    float temperature = voltage * LM35_SCALE_FACTOR;

    return temperature;
}
