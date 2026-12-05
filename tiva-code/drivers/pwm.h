#ifndef PWM_H
#define PWM_H

#include <stdint.h>

/* Hardware PWM for a hobby servo on PB4 (M0PWM2).
 * PWM clock = SysClk / 16 = 1 MHz, so 1 count = 1 microsecond
 * Period = 20000 us (50 Hz), the frame rate every hobby servo expects */

#define PWM_SERVO_PERIOD_US   20000u

/**
 * Start a 50 Hz PWM on PB4.
 * pulse_us: initial high time in microseconds (pulse width which its max value is 20000 us thats why we only need 16bits).
 */
void PWM_Servo_Init(uint16_t pulse_us); //the initial position a motor takes with every reset of the board (closed)

/**
 * Change the high time. Takes effect at the start of the next period,
 * so the output never glitches.
 */
void PWM_Servo_SetPulseUs(uint16_t pulse_us);

#endif
