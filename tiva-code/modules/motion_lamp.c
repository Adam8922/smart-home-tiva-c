#include "motion_lamp.h"
#include "gpio.h"
#include "relays.h"
#include "systick.h"

static uint32_t s_hold_time_ms = 5000u; // 5 seconds
static uint32_t s_last_motion_ms = 0u;
static bool s_lamp_auto_on = false;
static bool s_enabled = true;
static bool s_prev_motion = false;
static bool s_state_changed = false;

void MotionLamp_Init(uint32_t hold_time_ms)
{
    s_hold_time_ms = hold_time_ms;
    s_last_motion_ms = SysTick_Millis();
    s_lamp_auto_on = false;
    s_enabled = true;
    s_prev_motion = false;
    s_state_changed = false;

    GPIO_MotionInput_Init(); // Initialize the motion sensor input pin (PE1)
    Relays_SetLamp(false);   // Ensure the lamp is initially off
}

void MotionLamp_Update(void)
{
    uint32_t now = SysTick_Millis();
    bool motion_detected = GPIO_MotionInput_Read();
    bool rising_edge = motion_detected && !s_prev_motion;

    s_prev_motion = motion_detected;

    if (!s_enabled)
    {
        return;
    }

    if (motion_detected)
    {
        s_last_motion_ms = now;
        if (rising_edge && !Relays_IsLampOn())
        {
            s_lamp_auto_on = true;
            Relays_SetLamp(true);
            s_state_changed = true;
        }
    }
    else if (s_lamp_auto_on && SysTick_Elapsed(s_last_motion_ms, s_hold_time_ms)) // close the lamp after hold time
    {
        s_lamp_auto_on = false;
        if (Relays_IsLampOn())
        {
            Relays_SetLamp(false);
            s_state_changed = true;
        }
    }
}

void MotionLamp_SetEnabled(bool enabled)
{
    s_enabled = enabled;
    s_prev_motion = GPIO_MotionInput_Read();
    if (!enabled)
    {
        s_lamp_auto_on = false;
    }
}

bool MotionLamp_IsEnabled(void)
{
    return s_enabled;
}

void MotionLamp_OnManualCommand(bool on)
{
    (void)on;
    s_lamp_auto_on = false;
    s_state_changed = false;
}

bool MotionLamp_ConsumeStateChanged(bool *lamp_on_out)
{
    if (!s_state_changed)
    {
        return false;
    }

    if (lamp_on_out != 0)
    {
        *lamp_on_out = Relays_IsLampOn();
    }
    s_state_changed = false;
    return true;
}
