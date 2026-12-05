#include "system_ctrl.h"
#include "adc.h"
#include "bluetooth.h"
#include "buzzer.h"
#include "door.h"
#include "motor.h"
#include "protocol.h"
#include "relays.h"
#include "systick.h"
#include "temperature.h"
#include "motion_lamp.h"
void SystemCtrl_Init(void)
{
    /* Time base first: door debounce and 1 s temp period depend on SysTick */
    SysTick_Init(SYSTEM_CLOCK_HZ);
    Relays_Init();
    Door_Init();
    ADC0_Init();
    Temp_Init(TEMP_DEFAULT_LIMIT_C);
    Motor_Init();
    Buzzer_Init();
    Bluetooth_Init(SYSTEM_CLOCK_HZ);
    MotionLamp_Init(MOTION_LAMP_DEFAULT_HOLD_TIME_MS); // 30s
}

void SystemCtrl_Step(void)
{
    Door_Update();
    Temp_Update();
    Motor_Update();
    Buzzer_Update();
    Protocol_Process();
    MotionLamp_Update();
    __asm("wfi");
}

void SystemCtrl_Run(void)
{
    SystemCtrl_Init();
    for (;;)
        SystemCtrl_Step();
}
