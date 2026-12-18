#include "door.h"
#include "systick.h"
#include "tm4c123gh6pm.h"
#include <stdbool.h>
#include <stdint.h>

/* Door (GPIO Port A) */
#define DOOR_GPIO_RCGC SYSCTL_RCGCGPIO_R0
#define DOOR_GPIO_PR SYSCTL_PRGPIO_R0
#define DOOR_GPIO_DATA_R GPIO_PORTA_DATA_R
#define DOOR_GPIO_DIR_R GPIO_PORTA_DIR_R
#define DOOR_GPIO_AFSEL_R GPIO_PORTA_AFSEL_R // Alternate function select
#define DOOR_GPIO_PUR_R GPIO_PORTA_PUR_R
#define DOOR_GPIO_PDR_R GPIO_PORTA_PDR_R
#define DOOR_GPIO_DEN_R GPIO_PORTA_DEN_R
#define DOOR_SWITCH_PIN (1U << 4) /* PA4: Magnetic door switch (other wire to GND) */

#define DEBOUNCE_MS 20u

static bool s_stable_open = false;
static bool s_last_raw_open = false;
static uint32_t s_debounce_start_ms = 0u;
static bool s_state_changed = false;

/*
    Door switch pin is high(1) when the door is open
    & low(0) when the door is closed
*/
static bool Door_ReadRawOpen(void)
{
    uint32_t pin_val = DOOR_GPIO_DATA_R & DOOR_SWITCH_PIN;
    return (pin_val != 0u);
}

void Door_Init(void)
{
    SYSCTL_RCGCGPIO_R |= DOOR_GPIO_RCGC;
    while ((SYSCTL_PRGPIO_R & DOOR_GPIO_PR) == 0)
    {
    }
    /* Configure door switch pin as digital input with internal pull-up */
    DOOR_GPIO_DIR_R &= ~DOOR_SWITCH_PIN;   // Set as input
    DOOR_GPIO_AFSEL_R &= ~DOOR_SWITCH_PIN; // Disable alternate function
    DOOR_GPIO_PUR_R |= DOOR_SWITCH_PIN;    // Enable pull-up
    DOOR_GPIO_PDR_R &= ~DOOR_SWITCH_PIN;   // Disable pull-down
    DOOR_GPIO_DEN_R |= DOOR_SWITCH_PIN;    // Enable digital function

    s_stable_open = Door_ReadRawOpen(); // Initialize stable state based on the current raw reading
    s_last_raw_open = s_stable_open;
    s_debounce_start_ms = SysTick_Millis();
    s_state_changed = false;
}

void Door_Update(void)
{
    bool raw_open = Door_ReadRawOpen();
    uint32_t now = SysTick_Millis();

    if (raw_open != s_last_raw_open)
    {
        /* Raw reading changed; restart debounce timer */
        s_last_raw_open = raw_open;
        s_debounce_start_ms = now;
    }
    else if ((uint32_t)(now - s_debounce_start_ms) >= DEBOUNCE_MS) // if the waiting exceeds 20ms
    {
        if (raw_open != s_stable_open)
        {
            s_stable_open = raw_open;
            s_state_changed = true;
        }
    }
}

bool Door_IsOpen(void)
{
    return s_stable_open;
}

/**
 * Consume the state changed flag and optionally return the current door state.
 * @param is_open_out: Pointer to a bool variable to store the current door state, or NULL if not needed.
 * @return: true if the door state has changed since the last call, false otherwise.
 */
bool Door_ConsumeChanged(bool *is_open_out) // return true if there was a change
{
    if (!s_state_changed)
    {
        return false;
    }

    if (is_open_out != 0) // if caller is interested ? -> return the current state
    {
        *is_open_out = s_stable_open;
    }
    s_state_changed = false;
    return true;
}
