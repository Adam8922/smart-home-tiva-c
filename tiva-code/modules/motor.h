#ifndef MOTOR_H
#define MOTOR_H

#include <stdbool.h>
#include <stdint.h>

/* "Smart window / curtain" built on a hobby servo (SG90) driven by PWM.
 * The servo angle is set by the pulse width: SERVO_CLOSED_US = 0 %,
 * SERVO_OPEN_US = 100 %. Motor_Update() moves the pulse a little every
 * 20 ms so the window opens slowly instead of jumping. */

#define SERVO_CLOSED_US    1000   /* pulse for "closed" (one end)              */
#define SERVO_OPEN_US      2000   /* pulse for "open"   (other end)            */
                                  /* swap the two values to reverse direction  */
#define SERVO_STEP_US      10     /* pulse change per update                   */
#define SERVO_STEP_MS      20u    /* one update per PWM period (20 ms)         */
                                  /* 1000 us / 10 us * 20 ms = 2 s full travel */

typedef enum
{
    MOTOR_IDLE = 0,
    MOTOR_OPENING,
    MOTOR_CLOSING
} Motor_Motion_t;

void Motor_Init(void);                  /* starts PWM, servo goes to CLOSED     */
void Motor_Update(void);                /* call every main-loop pass            */

void Motor_Open(void);                  /* go to 100 %                          */
void Motor_Close(void);                 /* go to 0 %                            */
void Motor_Stop(void);                  /* stop where it is now                 */
void Motor_SetPercent(int32_t percent); /* go to 0..100 % (clamped)             */

uint8_t        Motor_GetPercent(void);
Motor_Motion_t Motor_GetMotion(void);
const char    *Motor_StateText(void);   /* OPEN, CLOSED, OPENING, CLOSING, STOPPED */

bool Motor_ConsumeChanged(void);        /* true once after every state change   */

#endif
