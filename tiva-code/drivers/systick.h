#ifndef SYSTICK_H
#define SYSTICK_H

#include <stdbool.h>
#include <stdint.h>

void SysTick_Init(uint32_t sys_clk_hz);
uint32_t SysTick_Millis(void);
bool SysTick_Elapsed(uint32_t start_ms, uint32_t period_ms);
void SysTick_DelayMs(uint32_t delay_ms);

#endif /* SYSTICK_H */
