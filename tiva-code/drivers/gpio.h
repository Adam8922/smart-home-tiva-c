#ifndef GPIO_H
#define GPIO_H

#include <stdbool.h>
#include <stdint.h>

typedef enum
{
    GPIO_INPUT = 0,
    GPIO_OUTPUT = 1
} GPIO_Direction_t;

typedef enum
{
    GPIO_PULL_NONE = 0,
    GPIO_PULL_UP = 1,
    GPIO_PULL_DOWN = 2
} GPIO_Pull_t;

void GPIO_PortA_InitPin(uint8_t pin, GPIO_Direction_t dir, GPIO_Pull_t pull);
void GPIO_PortA_WritePin(uint8_t pin, bool high);
bool GPIO_PortA_ReadPin(uint8_t pin);
void GPIO_PortA_TogglePin(uint8_t pin);
/* Motion sensor input using (PE1) */
void GPIO_MotionInput_Init(void);
bool GPIO_MotionInput_Read(void);

#endif
