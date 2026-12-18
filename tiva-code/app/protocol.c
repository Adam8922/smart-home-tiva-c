#include "protocol.h"
#include "bluetooth.h"
#include "buzzer.h"
#include "door.h"
#include "motion_lamp.h"
#include "motor.h"
#include "relays.h"
#include "temperature.h"
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

// Convert temperature to tenths of a degree (rounded) and send it
static void Protocol_SendTemp(float t)
{
    Bluetooth_SendKeyFixed1("TEMP", (int32_t)(t * 10.0f + 0.5f)); /* tenths, rounded */
}

// Send current state of all devices and sensors
static void Protocol_SendStatus(void)
{
    Bluetooth_SendKeyValue("LAMP", Relays_IsLampOn() ? "1" : "0");
    Bluetooth_SendKeyValue("PLUG", Relays_IsPlugOn() ? "1" : "0");
    Bluetooth_SendKeyValue("DOOR", Door_IsOpen() ? "OPEN" : "CLOSED");
    Protocol_SendTemp(Temp_GetCelsius());
    Bluetooth_SendKeyInt("LIMIT", Temp_GetLimit());
    Bluetooth_SendKeyValue("ALARM", Temp_IsAlarm() ? "1" : "0");
    Bluetooth_SendKeyValue("SEC", Buzzer_IsSecurityEnabled() ? "1" : "0");
    Bluetooth_SendKeyValue("BUZZER", Buzzer_IsActive() ? "1" : "0");
    Bluetooth_SendKeyValue("MOTION", MotionLamp_IsEnabled() ? "1" : "0");
    Bluetooth_SendKeyValue("MOTOR", Motor_StateText());
    Bluetooth_SendKeyInt("MPOS", Motor_GetPercent());
}

// Parse a signed integer string (up to 6 digits) into *out, returns false if invalid
static bool Protocol_ParseInt(const char *s, int32_t *out)
{
    bool neg = (*s == '-');
    int32_t val = 0;

    if (*s == '-' || *s == '+')
        s++;
    if (*s == '\0')
        return false; /* empty or sign only */

    for (; *s != '\0'; s++)
    {
        if (*s < '0' || *s > '9')
            return false; /* not a digit */
        if (val > 9999)
            return false; /* too big, stops overflow */
        val = (val * 10) + (*s - '0');
    }

    *out = neg ? -val : val;
    return true;
}

// Match an incoming command string and run the corresponding action
static void Protocol_HandleLine(const char *cmd)
{
    int32_t limit;
    int32_t value;

    if ((strcmp(cmd, "LAMP:1") == 0) || (strcmp(cmd, "LAMP:0") == 0))
    {
        bool on = (cmd[5] == '1');
        Relays_SetLamp(on);           // index 5 is '1' or '0'
        MotionLamp_OnManualCommand(); // cancel any auto-on state
        Bluetooth_SendKeyValue("ACK", cmd);
    }
    else if ((strcmp(cmd, "PLUG:1") == 0) || (strcmp(cmd, "PLUG:0") == 0))
    {
        Relays_SetPlug(cmd[5] == '1'); // index 5 is '1' or '0'
        Bluetooth_SendKeyValue("ACK", cmd);
    }
    else if (strncmp(cmd, "LIMIT:", 6) == 0 && Protocol_ParseInt(&cmd[6], &limit))
    {                         // parse value after "LIMIT:"
        Temp_SetLimit(limit); /* may raise an alarm change, sent in Protocol_Process */
        Buzzer_Update();      /* immediately sync buzzer and red LED to new alarm state */
        Bluetooth_SendKeyValue("ACK", cmd);
    }
    else if ((strcmp(cmd, "SEC:1") == 0) || (strcmp(cmd, "SEC:0") == 0))
    {
        Buzzer_SetSecurityMode(cmd[4] == '1');
        Bluetooth_SendKeyValue("ACK", cmd);
    }
    else if ((strcmp(cmd, "BUZZER:1") == 0) || (strcmp(cmd, "BUZZER:0") == 0))
    {
        Buzzer_SetActive(cmd[7] == '1');
        Bluetooth_SendKeyValue("ACK", cmd);
    }
    else if ((strcmp(cmd, "MOTION:1") == 0) || (strcmp(cmd, "MOTION:0") == 0))
    {
        MotionLamp_SetEnabled(cmd[7] == '1');
        Bluetooth_SendKeyValue("ACK", cmd);
    }
    else if (strcmp(cmd, "MOTOR:OPEN") == 0)
    {
        Motor_Open();
        Bluetooth_SendKeyValue("ACK", cmd);
    }
    else if (strcmp(cmd, "MOTOR:CLOSE") == 0)
    {
        Motor_Close();
        Bluetooth_SendKeyValue("ACK", cmd);
    }
    else if (strcmp(cmd, "MOTOR:STOP") == 0)
    {
        Motor_Stop();
        Bluetooth_SendKeyValue("ACK", cmd);
    }
    else if (strncmp(cmd, "MOTOR:", 6) == 0 && Protocol_ParseInt(&cmd[6], &value))
    { // "MOTOR:50" = go to 50 %
        Motor_SetPercent(value);
        Bluetooth_SendKeyValue("ACK", cmd);
    }
    else if (strcmp(cmd, "STATUS?") == 0)
    {
        Protocol_SendStatus(); // send all current states back
    }
    else
    {
        /* Unknown or malformed command: ignored, no reply */
    }
}

// Main protocol update: handle incoming BT commands and send any sensor/state updates
void Protocol_Process(void)
{
    char line[BT_LINE_MAX];
    float temp_c;
    bool flag;

    Bluetooth_Update(); // process incoming UART bytes
    while (Bluetooth_ConsumeLine(line, sizeof(line)))
    {
        Protocol_HandleLine(line);
        Bluetooth_Update();
    }
    // Send updates whenever temperature, door, alarm, or buzzer state changes
    if (Temp_ConsumeSampleReady(&temp_c))
        Protocol_SendTemp(temp_c);
    if (Door_ConsumeChanged(&flag))
        Bluetooth_SendKeyValue("DOOR", flag ? "OPEN" : "CLOSED");
    if (Temp_ConsumeAlarmChanged(&flag))
        Bluetooth_SendKeyValue("ALARM", flag ? "1" : "0");
    if (Buzzer_ConsumeStateChanged(&flag))
        Bluetooth_SendKeyValue("BUZZER", flag ? "1" : "0");
    if (MotionLamp_ConsumeStateChanged(&flag))
        Bluetooth_SendKeyValue("LAMP", flag ? "1" : "0");
    if (Motor_ConsumeChanged())
    {
        Bluetooth_SendKeyValue("MOTOR", Motor_StateText());
        Bluetooth_SendKeyInt("MPOS", Motor_GetPercent());
    }
}
