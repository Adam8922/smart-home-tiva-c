#ifndef BUZZER_H
#define BUZZER_H

#include <stdbool.h>

void Buzzer_Init(void);
void Buzzer_Update(void);

void Buzzer_SetSecurityMode(bool enabled);
bool Buzzer_IsSecurityEnabled(void);

void Buzzer_SetActive(bool active);
bool Buzzer_IsActive(void);

bool Buzzer_ConsumeStateChanged(bool *is_active_out);

#endif
