#include "protocol.h"
#include "bluetooth.h"
#include "door.h"
#include "relays.h"
#include "temperature.h"
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

#define RX_LINE_MAX 32u

static char s_line[RX_LINE_MAX];
static uint8_t s_len = 0u;
static bool s_overflow = false;

static void Protocol_SendLine(const char *prefix, const char *text) {
    Bluetooth_SendString(prefix);
    Bluetooth_SendString(text);
    Bluetooth_SendString("\n");
}

static void Protocol_SendBool(const char *prefix, bool v) {
    Protocol_SendLine(prefix, v ? "1" : "0");
}

static void Protocol_SendTemp(float t) {
    char buf[16], tmp[10];
    char *p = buf;
    uint8_t n = 0u;
    int32_t tenths = (int32_t)((t >= 0.0f) ? (t * 10.0f + 0.5f) : (t * 10.0f - 0.5f));
    uint32_t whole;

    if (tenths < 0) {
        *p++ = '-';
        tenths = -tenths;
    }
    whole = (uint32_t)(tenths / 10);
    do {
        tmp[n++] = (char)('0' + (whole % 10u));
        whole /= 10u;
    } while (whole != 0u);

    while (n > 0u) *p++ = tmp[--n];
    *p++ = '.';
    *p++ = (char)('0' + (tenths % 10));
    *p = '\0';
    Protocol_SendLine("TEMP:", buf);
}

static void Protocol_SendStatus(void) {
    Protocol_SendBool("LAMP:", Relays_GetLamp());
    Protocol_SendBool("PLUG:", Relays_GetPlug());
    Protocol_SendLine("DOOR:", Door_IsOpen() ? "OPEN" : "CLOSED");
    Protocol_SendTemp(Temp_GetCelsius());
    Protocol_SendBool("ALARM:", Temp_IsAlarm());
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
        Protocol_SendLine("ACK:", cmd);
    } else if ((strcmp(cmd, "PLUG:1") == 0) || (strcmp(cmd, "PLUG:0") == 0)) {
        Relays_SetPlug(cmd[5] == '1');
        Protocol_SendLine("ACK:", cmd);
    } else if (strncmp(cmd, "LIMIT:", 6) == 0 && Protocol_ParseInt(&cmd[6], &limit)) {
        Temp_SetLimit(limit); /* may raise an alarm change, sent in Protocol_Process */
        Protocol_SendLine("ACK:", cmd);
    } else if (strcmp(cmd, "STATUS?") == 0) {
        Protocol_SendStatus();
    } else {
        Protocol_SendLine("ERR:", cmd);
    }
}

static void Protocol_RxByte(uint8_t c) {
    if (c == '\r') return;
    if (c == '\n') {
        if (s_overflow) {
            Protocol_SendLine("ERR:", "OVERFLOW");
        } else if (s_len > 0u) {
            s_line[s_len] = '\0';
            Protocol_HandleLine(s_line);
        }
        s_len = 0u;
        s_overflow = false;
        return;
    }
    if (s_overflow || s_len >= (RX_LINE_MAX - 1u)) {
        s_overflow = true;
        return;
    }
    if (c >= 'a' && c <= 'z') c = (uint8_t)(c - 'a' + 'A');
    s_line[s_len++] = (char)c;
}

void Protocol_Init(void) {
    s_len = 0u;
    s_overflow = false;
}

void Protocol_Process(void) {
    uint8_t c;
    float temp_c;
    bool flag;

    while (Bluetooth_ReadByte(&c)) Protocol_RxByte(c);
    if (Temp_ConsumeSampleReady(&temp_c)) Protocol_SendTemp(temp_c);
    if (Door_ConsumeChanged(&flag)) Protocol_SendLine("DOOR:", flag ? "OPEN" : "CLOSED");
    if (Temp_ConsumeAlarmChanged(&flag)) Protocol_SendBool("ALARM:", flag);
}
