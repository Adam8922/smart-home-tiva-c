#include "gpio.h"
#include "../config/tm4c123gh6pm.h"

#define MOTION_PIN (1u << 1) /* PE1 */
void GPIO_PortA_InitPin(uint8_t pin, GPIO_Direction_t dir, GPIO_Pull_t pull)
{
    if (pin > 7u)
    {
        return;
    }

    uint32_t pin_mask = (1u << pin);

    /* 1. Enable clock for GPIO Port A (Bit 0 = 0x01) and wait until ready */
    SYSCTL_RCGCGPIO_R |= SYSCTL_RCGCGPIO_R0;
    while ((SYSCTL_PRGPIO_R & SYSCTL_PRGPIO_R0) == 0u)
    {
    }

    /* 2. Configure pin as plain digital GPIO (disable analog & alternate function) */
    GPIO_PORTA_AMSEL_R &= ~pin_mask;
    GPIO_PORTA_AFSEL_R &= ~pin_mask;
    GPIO_PORTA_PCTL_R &= ~(0xFu << (pin * 4u)); // to set it as plain gpio

    /* 3. Set pin direction: 1 = Output, 0 = Input */
    if (dir == GPIO_OUTPUT)
    {
        GPIO_PORTA_DIR_R |= pin_mask;
    }
    else
    {
        GPIO_PORTA_DIR_R &= ~pin_mask;
    }

    /* 4. Configure internal pull-up / pull-down resistor */
    if (pull == GPIO_PULL_UP)
    {
        GPIO_PORTA_PDR_R &= ~pin_mask;
        GPIO_PORTA_PUR_R |= pin_mask;
    }
    else if (pull == GPIO_PULL_DOWN)
    {
        GPIO_PORTA_PUR_R &= ~pin_mask;
        GPIO_PORTA_PDR_R |= pin_mask;
    }
    else
    {
        GPIO_PORTA_PUR_R &= ~pin_mask;
        GPIO_PORTA_PDR_R &= ~pin_mask;
    }

    /* 5. Enable digital function on this pin */
    GPIO_PORTA_DEN_R |= pin_mask;
}

void GPIO_PortA_WritePin(uint8_t pin, bool high)
{
    if (pin > 7u)
    {
        return;
    }

    uint32_t pin_mask = (1u << pin);

    if (high)
    {
        GPIO_PORTA_DATA_R |= pin_mask; // Set bit to 1 -> 3.3 V (HIGH)
    }
    else
    {
        GPIO_PORTA_DATA_R &= ~pin_mask; // Clear bit to 0 -> 0 V (LOW)
    }
}

bool GPIO_PortA_ReadPin(uint8_t pin)
{
    if (pin > 7u)
    {
        return false;
    }

    uint32_t pin_mask = (1u << pin);
    return (GPIO_PORTA_DATA_R & pin_mask) != 0u; // true if HIGH, false if LOW
}

void GPIO_PortA_TogglePin(uint8_t pin)
{
    if (pin > 7u)
    {
        return;
    }

    uint32_t pin_mask = (1u << pin);
    GPIO_PORTA_DATA_R ^= pin_mask; // XOR (^=): flips 0->1 or 1->0 on just this bit!
}

void GPIO_MotionInput_Init(void)
{
    /* Enable clock to GPIO Port E and wait until ready */
    SYSCTL_RCGCGPIO_R |= SYSCTL_RCGCGPIO_R4;
    while ((SYSCTL_PRGPIO_R & SYSCTL_PRGPIO_R4) == 0u)
    {
    }

    /* Configure PE1 as digital input (pull-down helps if sensor output can float low) */
    GPIO_PORTE_DIR_R &= ~MOTION_PIN;
    GPIO_PORTE_AFSEL_R &= ~MOTION_PIN;
    GPIO_PORTE_PCTL_R &= ~(0xFu << 4u);
    GPIO_PORTE_AMSEL_R &= ~MOTION_PIN;
    GPIO_PORTE_PUR_R &= ~MOTION_PIN; // No pull-up
    GPIO_PORTE_PDR_R |= MOTION_PIN;  // Enable pull-down resistor
    GPIO_PORTE_DEN_R |= MOTION_PIN;
}

bool GPIO_MotionInput_Read(void)
{
    return ((GPIO_PORTE_DATA_R & MOTION_PIN) != 0u);
}
