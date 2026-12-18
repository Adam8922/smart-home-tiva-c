#ifndef SYSTEM_CTRL_H
#define SYSTEM_CTRL_H
#define MOTION_LAMP_DEFAULT_HOLD_TIME_MS 5000u

#define SYSTEM_CLOCK_HZ 16000000u // 16 MHz clock frequency (default for TM4C123GH6PM)

void SystemCtrl_Init(void); /* initialize all drivers and modules */
void SystemCtrl_Step(void); /* one pass of the main loop */
void SystemCtrl_Run(void);  /* init + loop forever (never returns) */

#endif
