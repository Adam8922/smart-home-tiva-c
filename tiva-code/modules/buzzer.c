#include "buzzer.h"
#include "door.h"
#include "gpio.h"
#include "temperature.h"
#include "tm4c123gh6pm.h"
#include <stdbool.h>

/* Buzzer (PA5) and external Red LEDs (PA6 Security, PA7 Temperature) */
#define BUZZER_GPIO_DR8R_R   GPIO_PORTA_DR8R_R
#define BUZZER_PIN           (1U << 5) /* PA5: Buzzer + (or NPN driver base) */
#define BUZZER_PIN_NUM       5U
#define SEC_LED_RED_PIN_NUM  6U        /* PA6: Breadboard Security Red LED (active high) */
#define TEMP_LED_RED_PIN_NUM 7U        /* PA7: Breadboard Temperature Red LED (active high) */

static bool s_security_enabled = false;
static bool s_active = false;          // security buzzer state
static bool s_prev_door_open = false;
static bool s_state_changed = false;   // true when board triggers buzzer on its own

// Update the shared buzzer and both Red LEDs
static void Buzzer_SyncOutputs(void)
{
    bool temp_alarm = Temp_IsAlarm();

    GPIO_PortA_WritePin(BUZZER_PIN_NUM, s_active || temp_alarm);
    GPIO_PortA_WritePin(SEC_LED_RED_PIN_NUM, s_active);
    GPIO_PortA_WritePin(TEMP_LED_RED_PIN_NUM, temp_alarm);
}

void Buzzer_Init(void)
{
    // Initialize PA5 (buzzer), PA6 (security LED), and PA7 (temperature LED)
    GPIO_PortA_InitPin(BUZZER_PIN_NUM, GPIO_OUTPUT, GPIO_PULL_NONE);
    BUZZER_GPIO_DR8R_R |= BUZZER_PIN; // 8 mA drive for the buzzer
    GPIO_PortA_InitPin(SEC_LED_RED_PIN_NUM, GPIO_OUTPUT, GPIO_PULL_NONE);
    GPIO_PortA_InitPin(TEMP_LED_RED_PIN_NUM, GPIO_OUTPUT, GPIO_PULL_NONE);

    s_security_enabled = false;
    s_active = false;
    s_state_changed = false;
    s_prev_door_open = Door_IsOpen();
    Buzzer_SyncOutputs();
}

void Buzzer_Update(void)
{
    bool door_open = Door_IsOpen();

    // Trigger only when door changes from closed to open while security is on
    if (s_security_enabled && door_open && !s_prev_door_open && !s_active)
    {
        s_active = true;
        s_state_changed = true;
    }

    s_prev_door_open = door_open;
    Buzzer_SyncOutputs();
}

void Buzzer_SetSecurityMode(bool enabled)
{
    bool was_enabled = s_security_enabled;
    s_security_enabled = enabled;

    if (!enabled)
    {
        // Turning security off also stops the security buzzer and LED
        s_active = false;
        s_state_changed = false;
    }
    else if (!was_enabled && Door_IsOpen() && !s_active)
    {
        // Door was already open when security mode was turned on
        s_prev_door_open = true;
        s_active = true;
        s_state_changed = true;
    }

    Buzzer_SyncOutputs();
}

bool Buzzer_IsSecurityEnabled(void)
{
    return s_security_enabled;
}

void Buzzer_SetActive(bool active)
{
    // Used by BUZZER:1 / BUZZER:0 command; keeps security mode unchanged
    s_active = active;
    s_state_changed = false;
    Buzzer_SyncOutputs();
}

bool Buzzer_IsActive(void)
{
    return s_active;
}

bool Buzzer_ConsumeStateChanged(bool *is_active_out)
{
    if (!s_state_changed)
    {
        return false;
    }

    if (is_active_out != 0)
    {
        *is_active_out = s_active;
    }
    s_state_changed = false;
    return true;
}
