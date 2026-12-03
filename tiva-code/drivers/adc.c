#include "adc.h"
#include "pin_map.h"
#include "tm4c123gh6pm.h"

#define SS3_BIT           (1U << 3)

void ADC0_Init(void)
{
    /* 1. Enable clocks for GPIO port and ADC0 */
    SYSCTL_RCGCGPIO_R |= TEMP_GPIO_RCGC;
    SYSCTL_RCGCADC_R  |= SYSCTL_RCGCADC_R0;

    /* Wait until peripherals are ready */
    while ((SYSCTL_PRGPIO_R & TEMP_GPIO_PR) == 0) {}
    while ((SYSCTL_PRADC_R  & SYSCTL_PRADC_R0) == 0) {}

    /* 2. Configure temperature sensor pin as an analog input */
    TEMP_GPIO_DIR_R   &= ~TEMP_SENSOR_PIN;  // Input
    TEMP_GPIO_AFSEL_R |= TEMP_SENSOR_PIN;   // Alternate function
    TEMP_GPIO_DEN_R   &= ~TEMP_SENSOR_PIN;  // Disable digital function
    TEMP_GPIO_AMSEL_R |= TEMP_SENSOR_PIN;   // Enable analog function

    /* 3. Disable Sample Sequencer 3 before configuration */
    ADC0_ACTSS_R &= ~SS3_BIT;

    /* 4. Select processor (software) trigger */
    ADC0_EMUX_R &= ~(0xFU << 12);

    /* 5. Select temperature sensor analog input channel */
    ADC0_SSMUX3_R = TEMP_ADC_CHANNEL;

    /* 6. Configure the sample control register
       TS0  = 0 : External analog input
       IE0  = 1 : Enable completion interrupt flag
       END0 = 1 : End of sequence
       D0   = 0 : Single-ended input
    */
    ADC0_SSCTL3_R = 0x06;

    /* 7. Clear any previous completion flag */
    ADC0_ISC_R = SS3_BIT;

    /* Enable 64x hardware oversampling to smooth ADC noise */
    ADC0_SAC_R = ADC_SAC_AVG_64X;
    
    /* 8. Enable Sample Sequencer 3 */
    ADC0_ACTSS_R |= SS3_BIT;
}

uint32_t ADC0_Read(void)
{
    /* Clear previous completion flag */
    ADC0_ISC_R = SS3_BIT;

    /* Start ADC conversion using software trigger */
    ADC0_PSSI_R = SS3_BIT;

    /* Wait until conversion is complete */
    while ((ADC0_RIS_R & SS3_BIT) == 0) {}

    /* Read the 12-bit conversion result */
    uint32_t result = ADC0_SSFIFO3_R & 0xFFF;

    /* Clear completion flag */
    ADC0_ISC_R = SS3_BIT;

    return result;
}
