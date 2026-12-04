#include "motion_lamp.h"
#include "gpio.h"
#include "systick.h"

extern void Relays_SetLamp(bool on);

static uint32_t s_hold_time_ms = 30000u; // 30 seconds
static uint32_t s_last_motion_ms = 0u;
static bool s_lamp_auto_on = false;

void MotionLamp_Init(uint32_t hold_time_ms)
{
    s_hold_time_ms = hold_time_ms;
    s_last_motion_ms = SysTick_Millis();
    s_lamp_auto_on = false;

    GPIO_MotionInput_Init(); // Initialize the motion sensor input pin (PE1)
    Relays_SetLamp(false);   // Ensure the lamp is initially off
}

void MotionLamp_Update(void)
{
    uint32_t now = SysTick_Millis();
    bool motion_detected = GPIO_MotionInput_Read();

    if (motion_detected)
    {
        s_last_motion_ms = now;
        if (!s_lamp_auto_on)
        {
            s_lamp_auto_on = true;
            Relays_SetLamp(true);
        }
    }
    else if (s_lamp_auto_on && SysTick_Elapsed(s_last_motion_ms, s_hold_time_ms)) // close the lamp after 30s
    {
        s_lamp_auto_on = false;
        Relays_SetLamp(false);
    }
}
