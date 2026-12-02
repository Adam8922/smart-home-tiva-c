#include "protocol.h"
#include "bluetooth.h"
#include "door.h"
#include "relays.h"
#include "temperature.h"
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

static void Protocol_SendBool(const char *key, bool v) {
    Bluetooth_SendKeyValue(key, v ? "1" : "0");
}

static void Protocol_SendTemp(float t) {
    int32_t tenths = (int32_t)((t >= 0.0f) ? (t * 10.0f + 0.5f) : (t * 10.0f - 0.5f));
    Bluetooth_SendKeyFixed1("TEMP", tenths);
}

static void Protocol_SendStatus(void) {
    Protocol_SendBool("LAMP", Relays_GetLamp());
    Protocol_SendBool("PLUG", Relays_GetPlug());
    Bluetooth_SendKeyValue("DOOR", Door_IsOpen() ? "OPEN" : "CLOSED");
    Protocol_SendTemp(Temp_GetCelsius());
    Protocol_SendBool("ALARM", Temp_IsAlarm());
}

static bool Protocol_ParseInt(const char *s, int32_t *out) {
    bool neg = (*s == '-');
    int32_t val = 0;
    uint8_t digits = 0u;

    if (*s == '-' || *s == '+') s++;

    while (*s >= '0' && *s <= '9') {
        val = (val * 10) + (*s - '0');
        s++;
        if (++digits > 6u) return false;
    }

    if (digits == 0u || *s != '\0') return false;

    *out = neg ? -val : val;
    
    return true;
}

static void Protocol_HandleLine(const char *cmd) {
    int32_t limit;

    if ((strcmp(cmd, "LAMP:1") == 0) || (strcmp(cmd, "LAMP:0") == 0)) {
        Relays_SetLamp(cmd[5] == '1');
        Bluetooth_SendKeyValue("ACK", cmd);
    } else if ((strcmp(cmd, "PLUG:1") == 0) || (strcmp(cmd, "PLUG:0") == 0)) {
        Relays_SetPlug(cmd[5] == '1');
        Bluetooth_SendKeyValue("ACK", cmd);
    } else if (strncmp(cmd, "LIMIT:", 6) == 0 && Protocol_ParseInt(&cmd[6], &limit)) {
        Temp_SetLimit(limit); /* may raise an alarm change, sent in Protocol_Process */
        Bluetooth_SendKeyValue("ACK", cmd);
    } else if (strcmp(cmd, "STATUS?") == 0) {
        Protocol_SendStatus();
    } else {
        Bluetooth_SendKeyValue("ERR", cmd);
    }
}

static void Protocol_ToUpper(char *s) {
    while (*s != '\0') {
        if (*s >= 'a' && *s <= 'z') *s = (char)(*s - 'a' + 'A');
        s++;
    }
}

void Protocol_Init(void) {
}

void Protocol_Process(void) {
    char line[BT_LINE_MAX];
    float temp_c;
    bool flag;

    Bluetooth_Update();
    if (Bluetooth_ConsumeLine(line, sizeof(line)) && line[0] != '\0') {
        Protocol_ToUpper(line);
        Protocol_HandleLine(line);
    }
    if (Temp_ConsumeSampleReady(&temp_c)) Protocol_SendTemp(temp_c);
    if (Door_ConsumeChanged(&flag)) Bluetooth_SendKeyValue("DOOR", flag ? "OPEN" : "CLOSED");
    if (Temp_ConsumeAlarmChanged(&flag)) Protocol_SendBool("ALARM", flag);
}
