#include "motor.h"
#include "pwm.h"
#include "systick.h"
#include <stdint.h>

#define SERVO_SPAN_US   (SERVO_OPEN_US - SERVO_CLOSED_US) /* negative if swapped */

static int32_t        s_pulse_us = SERVO_CLOSED_US;  /* pulse sent right now  */
static int32_t        s_target_us = SERVO_CLOSED_US; /* pulse we want         */
static Motor_Motion_t s_motion = MOTOR_IDLE;
static uint32_t       s_last_update_ms = 0u;
static bool           s_changed = false;

/* Percent (0..100) -> pulse in microseconds */
static int32_t Motor_PercentToPulse(int32_t percent)
{
    int32_t offset = (percent * SERVO_SPAN_US) / 100;
    return SERVO_CLOSED_US + offset;
}

/* Set a new target pulse and start moving toward it */

//percentage to pulse wwidth
static void Motor_SetTarget(int32_t target_us)
{
    bool opening;

    s_target_us = target_us;
    if (s_target_us == s_pulse_us)
    {
        return;                 /* already there (Update reports if it stopped) */
    }

    /* "Opening" = moving toward SERVO_OPEN_US, whatever its sign */
    if (SERVO_SPAN_US > 0)
    {
        opening = (s_target_us > s_pulse_us);
    }
    else
    {
        opening = (s_target_us < s_pulse_us);
    }
    s_motion = opening ? MOTOR_OPENING : MOTOR_CLOSING;
    s_changed = true;
}
//initialzing the motor
void Motor_Init(void)
{
    s_pulse_us = SERVO_CLOSED_US;   /* the servo jumps here at power-up */
    s_target_us = SERVO_CLOSED_US;
    s_motion = MOTOR_IDLE;
    s_changed = false;
    s_last_update_ms = SysTick_Millis();

    PWM_Servo_Init((uint16_t)s_pulse_us);
}
//smooth movement
void Motor_Update(void)
{
    int32_t diff;

    if (s_pulse_us == s_target_us)
    {
        if (s_motion != MOTOR_IDLE)
        {
            s_motion = MOTOR_IDLE;  /* arrived (or stopped): report it */
            s_changed = true;
        }
        return;
    }

    if (!SysTick_Elapsed(s_last_update_ms, SERVO_STEP_MS))
    {
        return;                     /* wait for the next 20 ms slot */
    }
    s_last_update_ms = SysTick_Millis();

    /* Move at most SERVO_STEP_US toward the target, never past it */
    diff = s_target_us - s_pulse_us;
    if (diff > SERVO_STEP_US)
    {
        diff = SERVO_STEP_US;
    }
    else if (diff < -SERVO_STEP_US)
    {
        diff = -SERVO_STEP_US;
    }
    s_pulse_us += diff;

    PWM_Servo_SetPulseUs((uint16_t)s_pulse_us);
}

void Motor_Open(void)
{
    Motor_SetTarget(SERVO_OPEN_US);
}

void Motor_Close(void)
{
    Motor_SetTarget(SERVO_CLOSED_US);
}

void Motor_Stop(void)
{
    s_target_us = s_pulse_us;       /* Update() sees "arrived" and stops */
}

void Motor_SetPercent(int32_t percent)
{
    if (percent < 0)
    {
        percent = 0;
    }
    if (percent > 100)
    {
        percent = 100;
    }
    Motor_SetTarget(Motor_PercentToPulse(percent));
}

uint8_t Motor_GetPercent(void)
{
    int32_t done = s_pulse_us - SERVO_CLOSED_US;
    int32_t span = SERVO_SPAN_US;

    if (span < 0)                   /* swapped ends: flip both signs */
    {
        span = -span;
        done = -done;
    }
    return (uint8_t)((done * 100 + (span / 2)) / span);
}
//identifying the motor state
const char *Motor_StateText(void)
{
    if (s_motion == MOTOR_OPENING)
    {
        return "OPENING";
    }
    if (s_motion == MOTOR_CLOSING)
    {
        return "CLOSING";
    }
    if (s_pulse_us == SERVO_CLOSED_US)
    {
        return "CLOSED";
    }
    if (s_pulse_us == SERVO_OPEN_US)
    {
        return "OPEN";
    }
    return "STOPPED";               /* idle somewhere in the middle */
}

bool Motor_ConsumeChanged(void)
{
    if (!s_changed)
    {
        return false;
    }
    s_changed = false;
    return true;
}
