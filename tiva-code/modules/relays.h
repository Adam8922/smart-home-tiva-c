#ifndef RELAYS_H
#define RELAYS_H

#include <stdbool.h>

void Relays_Init(void);
void Relays_SetLamp(bool on);
bool Relays_GetLamp(void); /* PA2 */
void Relays_SetPlug(bool on);
bool Relays_GetPlug(void); /* PA3 */

#endif /* RELAYS_H */
