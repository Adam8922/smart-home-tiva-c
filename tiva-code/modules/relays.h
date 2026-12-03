#ifndef RELAYS_H
#define RELAYS_H

#include <stdbool.h>

void Relays_Init(void);
void Relays_SetLamp(bool on);
void Relays_SetPlug(bool on);
bool Relays_IsLampOn(void);
bool Relays_IsPlugOn(void);

#endif