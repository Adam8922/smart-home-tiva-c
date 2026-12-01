#ifndef DOOR_H
#define DOOR_H

#include <stdbool.h>
#include <stdint.h>

void Door_Init(void);
void Door_Update(void);
bool Door_IsOpen(void);
bool Door_HasChanged(void);
bool Door_ConsumeChanged(bool *is_open_out);

#endif
