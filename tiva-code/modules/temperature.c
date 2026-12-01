#include "temperature.h"
#include "systick.h"
#include <stdint.h>

extern uint16_t ADC0_ReadAIN0(void);

#define TEMP_SAMPLE_PERIOD_MS 1000u
#define ADC_MAX_COUNTS 4095.0f /* 12-bit ADC on TM4C123 */
#define ADC_VREF_VOLTS 3.3f    /* LaunchPad ADC reference */
#define LM35_VOLTS_PER_C 0.01f /* 10 mV per °C */

static uint32_t s_last_sample_ms = 0u;
static float s_temp_c = 0.0f;
static int32_t s_limit_c = TEMP_DEFAULT_LIMIT_C;
static bool s_alarm = false;
static bool s_sample_ready = false;
static bool s_alarm_changed = false;

/*
    Convert ADC raw counts to Celsius
*/
static float Temp_ConvertCountsToC(uint16_t raw_counts)
{
    float voltage = ((float)raw_counts / ADC_MAX_COUNTS) * ADC_VREF_VOLTS;
    return voltage / LM35_VOLTS_PER_C;
}

/*
    Evaluate if the alarm state has changed based on the current temperature and limit.
*/
static void Temp_EvaluateAlarm(void)
{
    bool new_alarm = (s_temp_c > (float)s_limit_c);
    if (new_alarm != s_alarm)
    {
        s_alarm = new_alarm;
        s_alarm_changed = true;
    }
}

void Temp_Init(int32_t initial_limit_c)
{
    uint16_t raw;

    s_limit_c = initial_limit_c;
    s_last_sample_ms = SysTick_Millis();

    raw = ADC0_ReadAIN0();
    s_temp_c = Temp_ConvertCountsToC(raw);
    s_alarm = (s_temp_c > (float)s_limit_c);
    s_sample_ready = true;
    s_alarm_changed = false;
}

/*
     Update the temperature reading and evaluate the alarm state.
 */
void Temp_Update(void)
{
    uint16_t raw;

    if (!SysTick_Elapsed(s_last_sample_ms, TEMP_SAMPLE_PERIOD_MS))
    {
        return;
    }

    s_last_sample_ms += TEMP_SAMPLE_PERIOD_MS;
    raw = ADC0_ReadAIN0();
    s_temp_c = Temp_ConvertCountsToC(raw);
    s_sample_ready = true;

    Temp_EvaluateAlarm();
}

float Temp_GetCelsius(void)
{
    return s_temp_c;
}

/**
 * Consume the sample ready flag and optionally return the latest temperature reading.
 * @param temp_c_out: Pointer to a float variable to store the latest temperature reading, or NULL if not needed.
 * @return: true if a new sample is available, false otherwise.
 */
bool Temp_ConsumeSampleReady(float *temp_c_out)
{
    if (!s_sample_ready)
    {
        return false;
    }

    if (temp_c_out != 0) // if the caller is interested in the temperature value, update it
    {
        *temp_c_out = s_temp_c;
    }
    s_sample_ready = false;
    return true;
}

void Temp_SetLimit(int32_t limit_c)
{
    s_limit_c = limit_c;
    Temp_EvaluateAlarm();
}

int32_t Temp_GetLimit(void)
{
    return s_limit_c;
}

bool Temp_IsAlarm(void)
{
    return s_alarm;
}

/**
 * Consume the alarm changed flag and optionally return the current alarm state.
 * @param alarm_active_out: Pointer to a boolean variable to store the current alarm state, or NULL if not needed.
 * @return: true if the alarm state has changed, false otherwise.
 */
bool Temp_ConsumeAlarmChanged(bool *alarm_active_out)
{
    if (!s_alarm_changed)
    {
        return false;
    }

    if (alarm_active_out != 0)
    {
        *alarm_active_out = s_alarm;
    }
    s_alarm_changed = false;
    return true;
}
