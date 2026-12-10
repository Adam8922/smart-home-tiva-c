#ifndef PWM_H
#define PWM_H

#include <stdint.h>

/* Hardware PWM for a hobby servo on PB6 (M0PWM0).
 * PWM clock = SysClk / 16 = 1 MHz; period = 20 ms (50 Hz). */

#define PWM_SERVO_PERIOD_US   20000u

/**
 * Start a 50 Hz servo PWM on PB6 with the requested high pulse width.
 */
void PWM_Servo_Init(uint16_t pulse_us);

/**
 * Update the servo pulse width. The change takes effect at the next period.
 */
void PWM_Servo_SetPulseUs(uint16_t pulse_us);

#endif
