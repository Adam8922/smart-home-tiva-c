#ifndef MOTION_LAMP_H
#define MOTION_LAMP_H

#include <stdint.h>

void MotionLamp_Init(uint32_t hold_time_ms);
void MotionLamp_Update(void);

#endif /* MOTION_LAMP_H */
