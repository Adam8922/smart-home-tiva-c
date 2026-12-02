#include "system_ctrl.h"
#include "adc.h"
#include "bluetooth.h"
#include "door.h"
#include "protocol.h"
#include "relays.h"
#include "systick.h"
#include "temperature.h"

void SystemCtrl_Init(void) {
    /* Time base first: door debounce and 1 s temp period depend on SysTick */
    SysTick_Init(SYSTEM_CLOCK_HZ);
    Relays_Init();
    Door_Init();
    ADC0_Init();
    Temp_Init(TEMP_DEFAULT_LIMIT_C);
    Bluetooth_Init(SYSTEM_CLOCK_HZ);
    Protocol_Init();
}

void SystemCtrl_Step(void) {
    Door_Update();
    Temp_Update();
    Protocol_Process();

    __asm("wfi");
}

void SystemCtrl_Run(void) {
    SystemCtrl_Init();
    for (;;) SystemCtrl_Step();
}
