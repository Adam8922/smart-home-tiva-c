
#include "ADC.h"

/* System Control registers */
#define SYSCTL_RCGCGPIO   (*((volatile uint32_t *)0x400FE608))
#define SYSCTL_RCGCADC    (*((volatile uint32_t *)0x400FE638))

#define SYSCTL_PRGPIO     (*((volatile uint32_t *)0x400FEA08))
#define SYSCTL_PRADC      (*((volatile uint32_t *)0x400FEA38))

/* GPIO Port E registers */
#define GPIO_PORTE_DIR    (*((volatile uint32_t *)0x40024400))
#define GPIO_PORTE_AFSEL  (*((volatile uint32_t *)0x40024420))
#define GPIO_PORTE_DEN    (*((volatile uint32_t *)0x4002451C))
#define GPIO_PORTE_AMSEL  (*((volatile uint32_t *)0x40024528))

/* ADC0 registers */
#define ADC0_ACTSS        (*((volatile uint32_t *)0x40038000))
#define ADC0_RIS          (*((volatile uint32_t *)0x40038004))
#define ADC0_ISC          (*((volatile uint32_t *)0x4003800C))
#define ADC0_EMUX         (*((volatile uint32_t *)0x40038014))
#define ADC0_PSSI         (*((volatile uint32_t *)0x40038028))

#define ADC0_SSMUX3       (*((volatile uint32_t *)0x400380A0))
#define ADC0_SSCTL3       (*((volatile uint32_t *)0x400380A4))
#define ADC0_SSFIFO3      (*((volatile uint32_t *)0x400380A8))

#define PE3_BIT           (1U << 3)
#define SS3_BIT           (1U << 3)


void ADC0_Init(void)
{
    /* 1. Enable clocks for GPIO Port E and ADC0 */
    SYSCTL_RCGCGPIO |= (1U << 4);
    SYSCTL_RCGCADC  |= (1U << 0);

    /* Wait until peripherals are ready */
    while ((SYSCTL_PRGPIO & (1U << 4)) == 0) {}
    while ((SYSCTL_PRADC  & (1U << 0)) == 0) {}

    /* 2. Configure PE3 as an analog input */
    GPIO_PORTE_DIR   &= ~PE3_BIT;  // Input
    GPIO_PORTE_AFSEL |= PE3_BIT;   // Alternate function
    GPIO_PORTE_DEN   &= ~PE3_BIT;  // Disable digital function
    GPIO_PORTE_AMSEL |= PE3_BIT;   // Enable analog function

    /* 3. Disable Sample Sequencer 3 before configuration */
    ADC0_ACTSS &= ~SS3_BIT;

    /* 4. Select processor (software) trigger */
    ADC0_EMUX &= ~(0xFU << 12);

    /* 5. Select AIN0 as the input channel */
    ADC0_SSMUX3 = 0x0;

    /* 6. Configure the sample control register
       TS0  = 0 : External analog input
       IE0  = 1 : Enable completion interrupt flag
       END0 = 1 : End of sequence
       D0   = 0 : Single-ended input
    */
    ADC0_SSCTL3 = 0x06;

    /* 7. Clear any previous completion flag */
    ADC0_ISC = SS3_BIT;

    /* 8. Enable Sample Sequencer 3 */
    ADC0_ACTSS |= SS3_BIT;
}


uint32_t ADC0_Read(void)
{
    /* Clear previous completion flag */
    ADC0_ISC = SS3_BIT;

    /* Start ADC conversion using software trigger */
    ADC0_PSSI = SS3_BIT;

    /* Wait until conversion is complete */
    while ((ADC0_RIS & SS3_BIT) == 0) {}

    /* Read the 12-bit conversion result */
    uint32_t result = ADC0_SSFIFO3 & 0xFFF;

    /* Clear completion flag */
    ADC0_ISC = SS3_BIT;

    return result;
}
