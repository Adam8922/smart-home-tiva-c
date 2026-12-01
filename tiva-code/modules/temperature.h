#ifndef TEMPERATURE_H
#define TEMPERATURE_H

#include <stdbool.h>
#include <stdint.h>

#define TEMP_DEFAULT_LIMIT_C 30

void Temp_Init(int32_t initial_limit_c);
void Temp_Update(void);

float Temp_GetCelsius(void);
bool Temp_ConsumeSampleReady(float *temp_c_out);

void Temp_SetLimit(int32_t limit_c);
int32_t Temp_GetLimit(void);

bool Temp_IsAlarm(void);
bool Temp_ConsumeAlarmChanged(bool *alarm_active_out);

#endif /* TEMPERATURE_H */
