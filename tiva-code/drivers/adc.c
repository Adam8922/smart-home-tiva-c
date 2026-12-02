
#include "adc.h"
#include "tm4c123gh6pm.h"

#define PE3_BIT (1U << 3)
#define SS3_BIT (1U << 3)

void ADC0_Init(void)
{
    /* 1. Enable clocks for GPIO Port E and ADC0 */
    SYSCTL_RCGCGPIO_R |= (1U << 4); // GPIO Port E
    SYSCTL_RCGCADC_R |= (1U << 0);  // ADC0

    /* Wait until peripherals are ready */
    while ((SYSCTL_PRGPIO_R & (1U << 4)) == 0)
    {
    }
    while ((SYSCTL_PRADC_R & (1U << 0)) == 0)
    {
    }

    /* 2. Configure PE3 as an analog input */
    GPIO_PORTE_DIR_R &= ~PE3_BIT;  // Input
    GPIO_PORTE_AFSEL_R |= PE3_BIT; // Alternate function
    GPIO_PORTE_DEN_R &= ~PE3_BIT;  // Disable digital function
    GPIO_PORTE_AMSEL_R |= PE3_BIT; // Enable analog function

    /* 3. Disable Sample Sequencer 3 before configuration */
    ADC0_ACTSS_R &= ~SS3_BIT;

    /* 4. Select processor (software) trigger */
    ADC0_EMUX_R &= ~(0xFU << 12);

    /* 5. Select AIN0 as the input channel */
    ADC0_SSMUX3_R = 0x0;

    /* 6. Configure the sample control register
       TS0  = 0 : External analog input
       IE0  = 1 : Enable completion interrupt flag
       END0 = 1 : End of sequence
       D0   = 0 : Single-ended input
    */
    ADC0_SSCTL3_R = 0x06;

    /* 7. Clear any previous completion flag */
    ADC0_ISC_R = SS3_BIT;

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
    while ((ADC0_RIS_R & SS3_BIT) == 0)
    {
    }

    /* Read the 12-bit conversion result */
    uint32_t result = ADC0_SSFIFO3_R & 0xFFF;

    /* Clear completion flag */
    ADC0_ISC_R = SS3_BIT;

    return result;
}
