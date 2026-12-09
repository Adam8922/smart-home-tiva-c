#include "pwm.h"
#include "pin_map.h"
#include "tm4c123gh6pm.h"
#include <stdint.h>

/* Assumes SysClk = 16 MHz (SYSTEM_CLOCK_HZ). /16 gives a 1 MHz PWM clock. */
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

    /* 2. PWM clock divider: SysClk / 16 = 1 MHz */
    SYSCTL_RCC_R = (SYSCTL_RCC_R & ~(uint32_t)SYSCTL_RCC_PWMDIV_M) | SYSCTL_RCC_USEPWMDIV | SYSCTL_RCC_PWMDIV_16;

    /* 3. Route PB5 to M0PWM3 */
    SERVO_GPIO_DIR_R   |= SERVO_PWM_PIN;            /* output pin             */
    SERVO_GPIO_AMSEL_R &= ~SERVO_PWM_PIN;           /* no analog              */
    SERVO_GPIO_AFSEL_R |= SERVO_PWM_PIN;            /* alternate function     */
    SERVO_GPIO_PCTL_R   = (SERVO_GPIO_PCTL_R & ~SERVO_PCTL_MASK) | SERVO_PCTL_M0PWM3;      /* function 4 = M0PWM3    */
    SERVO_GPIO_DEN_R   |= SERVO_PWM_PIN;            /* digital enable         */

    /* 4. Generator 1 (it owns M0PWM2/M0PWM3), disabled while configuring */
    PWM0_1_CTL_R  = 0u;                             /* immediate update while stopped */
    PWM0_1_GENB_R = PWM_1_GENB_ACTLOAD_ONE          /* HIGH at LOAD           */
                  | PWM_1_GENB_ACTCMPBD_ZERO;       /* LOW at CMPB (down)     */
    PWM0_1_LOAD_R = PWM_LOAD_VALUE;                 /* 20 ms period           */
    PWM0_1_CMPB_R = PWM_PulseToCmp(pulse_us);       /* initial pulse          */

    /* 5. Start the generator (sync CMPB updates at counter=0) and enable output */
    PWM0_1_CTL_R  = PWM_1_CTL_CMPBUPD | PWM_1_CTL_ENABLE;
    PWM0_ENABLE_R |= PWM_ENABLE_PWM3EN;
}

void PWM_Servo_SetPulseUs(uint16_t pulse_us)
{
    /* CMPA is double-buffered: the new value is used when the counter
     * reaches 0, i.e. at the end of the current period.               */
    PWM0_1_CMPB_R = PWM_PulseToCmp(pulse_us);
}
