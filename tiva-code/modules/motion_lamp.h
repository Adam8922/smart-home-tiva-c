#ifndef MOTION_LAMP_H
#define MOTION_LAMP_H

#include <stdbool.h>
#include <stdint.h>

void MotionLamp_Init(uint32_t hold_time_ms);
void MotionLamp_Update(void);
void MotionLamp_SetEnabled(bool enabled);
bool MotionLamp_IsEnabled(void);
void MotionLamp_OnManualCommand(bool on);
bool MotionLamp_ConsumeStateChanged(bool *lamp_on_out);

#endif /* MOTION_LAMP_H */
