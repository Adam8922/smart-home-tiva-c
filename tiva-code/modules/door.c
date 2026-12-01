#include "door.h"
#include "systick.h"
#include "tm4c123gh6pm.h"
#include <stdbool.h>
#include <stdint.h>

#define DOOR_PIN (1u << 4) /* PA4 */
#define DEBOUNCE_MS 20u

static bool s_stable_open = false;
static bool s_last_raw_open = false;
static uint32_t s_debounce_start_ms = 0u;
static bool s_state_changed = false;

/*
    (PA4) is high(1) when the door is open
          & low(0) when the door is closed
*/
static bool Door_ReadRawOpen(void)

{
    uint32_t pin_val = GPIO_PORTA_DATA_R & DOOR_PIN;
    return (pin_val != 0u);
}

void Door_Init(void)
{
    SYSCTL_RCGCGPIO_R |= SYSCTL_RCGCGPIO_R0; // #define SYSCTL_RCGCGPIO_R0      0x00000001  // GPIO Port A Run Mode Clock
    while ((SYSCTL_PRGPIO_R & SYSCTL_PRGPIO_R0) == 0)
    {
    }
    /* Configure PA4 as digital input with internal pull-up */
    GPIO_PORTA_DIR_R &= ~DOOR_PIN;   // Set PA4 as input
    GPIO_PORTA_AFSEL_R &= ~DOOR_PIN; // Disable alternate function
    GPIO_PORTA_PUR_R |= DOOR_PIN;    // Enable pull-up
    GPIO_PORTA_PDR_R &= ~DOOR_PIN;   // Disable pull-down
    GPIO_PORTA_DEN_R |= DOOR_PIN;    //  Enable digital function

    s_stable_open = Door_ReadRawOpen();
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

bool Door_HasChanged(void)
{
    return s_state_changed;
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
