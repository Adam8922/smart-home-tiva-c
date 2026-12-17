#include "pwm.h"
#include "tm4c123gh6pm.h"
#include <stdint.h>

/* Servo signal: PB6 = M0PWM0 (PWM module 0, generator 0, output A) */
#define SERVO_GPIO_RCGC   SYSCTL_RCGCGPIO_R1
#define SERVO_GPIO_PR     SYSCTL_PRGPIO_R1
#define SERVO_GPIO_DIR_R  GPIO_PORTB_DIR_R
#define SERVO_GPIO_AFSEL_R GPIO_PORTB_AFSEL_R
#define SERVO_GPIO_PCTL_R GPIO_PORTB_PCTL_R
#define SERVO_GPIO_AMSEL_R GPIO_PORTB_AMSEL_R
#define SERVO_GPIO_DEN_R  GPIO_PORTB_DEN_R
#define SERVO_PWM_PIN     (1U << 6)   /* PB6: servo/PWM signal */
#define SERVO_PCTL_MASK   0x0F000000U /* PMC6 field (bits 27:24) */
#define SERVO_PCTL_M0PWM0 0x04000000U /* function 4 on PB6 = M0PWM0 */

/* SysClk is 16 MHz; /16 gives a 1 MHz PWM clock (one count = 1 us). */
#define PWM_LOAD_VALUE   (PWM_SERVO_PERIOD_US - 1u)   /* 19999 -> 20 ms */
#define PWM_PULSE_MIN    100u                         /* keep CMPA valid */
#define PWM_PULSE_MAX    (PWM_LOAD_VALUE - 1u)

/* Count-down mode: the counter goes LOAD -> 0, then reloads.
 * Output goes HIGH when the counter reloads (LOAD) and LOW when it
 * passes CMPA, so the high time = LOAD - CMPA counts = microseconds.  */
static uint32_t PWM_PulseToCmp(uint16_t pulse_us)
{
    uint32_t pulse = pulse_us;

    if (pulse < PWM_PULSE_MIN)
    {
        pulse = PWM_PULSE_MIN;
    }
    if (pulse > PWM_PULSE_MAX)
    {
        pulse = PWM_PULSE_MAX;
    }
    return PWM_LOAD_VALUE - pulse;
}

void PWM_Servo_Init(uint16_t pulse_us)
{
    /* 1. Clocks: PWM module 0 and GPIO Port B, wait until ready */
    SYSCTL_RCGCPWM_R  |= SYSCTL_RCGCPWM_R0;
    SYSCTL_RCGCGPIO_R |= SERVO_GPIO_RCGC;
    while ((SYSCTL_PRPWM_R & SYSCTL_PRPWM_R0) == 0u){}
    while ((SYSCTL_PRGPIO_R & SERVO_GPIO_PR) == 0u){}

    /* Select SysClk / 16 for 1 MHz PWM timing. */
    SYSCTL_RCC_R = (SYSCTL_RCC_R & ~(uint32_t)SYSCTL_RCC_PWMDIV_M) | SYSCTL_RCC_USEPWMDIV | SYSCTL_RCC_PWMDIV_16;

    /* 3. Route PB6 to M0PWM0 */
    SERVO_GPIO_DIR_R   |= SERVO_PWM_PIN;            /* output pin             */
    SERVO_GPIO_AMSEL_R &= ~SERVO_PWM_PIN;           /* no analog              */
    SERVO_GPIO_AFSEL_R |= SERVO_PWM_PIN;            /* alternate function     */
    SERVO_GPIO_PCTL_R   = (SERVO_GPIO_PCTL_R & ~SERVO_PCTL_MASK) | SERVO_PCTL_M0PWM0;
    SERVO_GPIO_DEN_R   |= SERVO_PWM_PIN;            /* digital enable         */

    /* 4. Generator 0 output A drives M0PWM0. */
    PWM0_0_CTL_R  = 0u;
    PWM0_0_GENA_R = PWM_0_GENA_ACTLOAD_ONE
                  | PWM_0_GENA_ACTCMPAD_ZERO;
    PWM0_0_LOAD_R = PWM_LOAD_VALUE;
    PWM0_0_CMPA_R = PWM_PulseToCmp(pulse_us);

    /* CMPAUPD=0 selects local synchronization; setting it would require
     * an explicit PWM0_SYNC request before compare updates take effect. */
    PWM0_0_CTL_R  = PWM_0_CTL_ENABLE;
    PWM0_ENABLE_R |= PWM_ENABLE_PWM0EN;
}

void PWM_Servo_SetPulseUs(uint16_t pulse_us)
{
    /* CMPA is double-buffered: the new value is used when the counter
     * reaches 0, i.e. at the end of the current period.               */
    PWM0_0_CMPA_R = PWM_PulseToCmp(pulse_us);
}
