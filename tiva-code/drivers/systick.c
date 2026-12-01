#include "systick.h"
#include "tm4c123gh6pm.h"
#include <stdint.h>

static volatile uint32_t g_ms_ticks = 0u;

void SysTick_Init(uint32_t sys_clk_hz)
{
    uint32_t reload;
    NVIC_ST_CTRL_R = 0u;

    if (sys_clk_hz < 1000u) // minimum clock frequency to achieve 1 ms tick
    {
        return;
    }

    reload = (sys_clk_hz / 1000u) - 1u; // Calculate reload value for 1 ms tick
    if (reload > 0x00FFFFFFu)
    {
        reload = 0x00FFFFFFu; // the max reload value anyway (24 bits)
    }

    NVIC_ST_RELOAD_R = reload;
    NVIC_ST_CURRENT_R = 0u;

    NVIC_ST_CTRL_R = NVIC_ST_CTRL_CLK_SRC | NVIC_ST_CTRL_INTEN | NVIC_ST_CTRL_ENABLE;
}

uint32_t SysTick_Millis(void) // return the number of milliseconds since SysTick_Init() was called
{
    return g_ms_ticks; // single atomic instruction read
}

bool SysTick_Elapsed(uint32_t start_ms, uint32_t period_ms) // show if the period has elapsed since (start_ms)
{
    return (uint32_t)(SysTick_Millis() - start_ms) >= period_ms;
}

void SysTick_DelayMs(uint32_t delay_ms)
{
    uint32_t start = SysTick_Millis();
    while (!SysTick_Elapsed(start, delay_ms))
    {
    }
}

// called by the NVIC (Nested Vectored Interrupt Controller) every 1 ms
void SysTick_Handler(void)
{
    g_ms_ticks++;
}
