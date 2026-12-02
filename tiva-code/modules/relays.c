#include "relays.h"
#include "pin_map.h"
#include "tm4c123gh6pm.h"
#include <stdbool.h>
#include <stdint.h>

#define RELAY_PINS (RELAY_LAMP_PIN | RELAY_PLUG_PIN)

// Relays are active-low: 0 = ON, 1 = OFF
static void Relays_WritePin(uint32_t pin, bool on) {
    if (on) {
        RELAY_GPIO_DATA_R &= ~pin;
    } else {
        RELAY_GPIO_DATA_R |= pin;
    }
}

void Relays_Init(void) {
    SYSCTL_RCGCGPIO_R |= RELAY_GPIO_RCGC;
    while ((SYSCTL_PRGPIO_R & RELAY_GPIO_PR) == 0) {
    }

    RELAY_GPIO_AFSEL_R &= ~RELAY_PINS;
    RELAY_GPIO_DATA_R |= RELAY_PINS;    // Preload OFF (high) before enabling outputs
    RELAY_GPIO_DIR_R |= RELAY_PINS;
    RELAY_GPIO_DEN_R |= RELAY_PINS;
}

void Relays_SetLamp(bool on) {
    Relays_WritePin(RELAY_LAMP_PIN, on);
}

bool Relays_GetLamp(void) {
    return (RELAY_GPIO_DATA_R & RELAY_LAMP_PIN) == 0;
}

void Relays_SetPlug(bool on) {
    Relays_WritePin(RELAY_PLUG_PIN, on);
}

bool Relays_GetPlug(void) {
    return (RELAY_GPIO_DATA_R & RELAY_PLUG_PIN) == 0;
}
