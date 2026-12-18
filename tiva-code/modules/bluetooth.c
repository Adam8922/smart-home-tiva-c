#include "bluetooth.h"
#include "uart.h"
#include <stdbool.h>
#include <stdint.h>
/*----------------------------- Private data --------------------------------*/
static char    s_line[BT_LINE_MAX];   /* line being assembled / ready         */
static uint8_t s_line_len = 0u;       /* characters stored in s_line          */
static bool    s_line_ready = false;  /* full line waiting to be consumed     */
static bool    s_line_overflow = false; /* discard invalid line until newline */

/* Never execute a command assembled from a damaged byte stream */
static bool Bluetooth_CheckRxFault(void)
{
    if (!UART1_RecoverRx()) return false;
    s_line_len = 0u;
    s_line_ready = false;
    s_line_overflow = true;
    return true;
}
/*----------------------------- Private functions ---------------------------*/
/* Writes a signed integer in decimal, without sprintf (too heavy on microcontroller)*/
static void Bluetooth_SendInt(int32_t value)
{
    char     digits[10];              /*MAX:2147483648 has 10 digits*/
    uint8_t  count = 0u;
    uint32_t magnitude;

    if (value < 0)
    {
        UART1_WriteByte((uint8_t)'-');     // send '-' right away
        magnitude = (uint32_t)(-value);    /* remove the sign */
    }
    else
    {
        magnitude = (uint32_t)value;
    }

    do
    {   /* last digit + '0' (48) = its ASCII char ('0'..'9') */
        digits[count] = (char)('0' + (magnitude % 10u));
        magnitude /= 10u;
        count++;
    } while (magnitude != 0u);

    while (count > 0u)                /* digits were stored in reverse */
    {
        count--;
        UART1_WriteByte((uint8_t)digits[count]);
    }
}
/*----------------------------- Public functions ----------------------------*/
void Bluetooth_Init(uint32_t sys_clk_hz)
{
    s_line_len = 0u;
    s_line_ready = false;
    s_line_overflow = false;
    UART1_Init(sys_clk_hz, BT_BAUD_RATE);
}

void Bluetooth_Update(void)
{
    uint8_t byte;
    if (Bluetooth_CheckRxFault()) return;

    /* Keep the finished line until the application takes it */
    while ((!s_line_ready) && UART1_ReadByte(&byte)) /* read bytes until a full line is ready */
    {
        char c = (char)byte;

        if (Bluetooth_CheckRxFault()) return; /* do not process the byte read before recovery */

        if (c == '\r')
        {
            continue;
        }

        if (c == '\n')
        {
            if (s_line_overflow)
            {
                /* Invalid or too long: drop it completely */
                s_line_overflow = false;
                s_line_len = 0u;
            }
            else if (s_line_len > 0u)
            {
                s_line[s_line_len] = '\0';
                s_line_ready = true;
            }
            continue;
        }

        if (s_line_overflow)
        {
            continue;                 /* skip until the end of the long line  */
        }

        /* Reject non printable characters */
        if ((byte < 32u) || (byte > 126u))
        {
            s_line_overflow = true;
            continue;
        }

        if (s_line_len < (BT_LINE_MAX - 1u))
        {
            s_line[s_line_len] = c;
            s_line_len++;
        }
        else
        {
            s_line_overflow = true;
        }
    }
}

bool Bluetooth_ConsumeLine(char *line_out, uint8_t out_size)
{
    uint8_t i;
    if (Bluetooth_CheckRxFault()) return false;

    if ((!s_line_ready) || (line_out == 0) || (out_size == 0u))
    {
        return false;
    }

    /* Never return a truncated command. Keep it for a larger buffer */
    if (out_size <= s_line_len) // = because of the '\0'
    {
        return false;
    }

    for (i = 0u; i < s_line_len; i++)
    {
        line_out[i] = s_line[i];
    }
    line_out[i] = '\0';
    s_line_len = 0u;
    s_line_ready = false;
    return true;
}

void Bluetooth_SendKeyValue(const char *key, const char *value)
{
    UART1_WriteString(key);
    UART1_WriteByte((uint8_t)':');
    UART1_WriteString(value);
    UART1_WriteByte((uint8_t)'\n');
}

void Bluetooth_SendKeyInt(const char *key, int32_t value)
{
    UART1_WriteString(key);
    UART1_WriteByte((uint8_t)':');
    Bluetooth_SendInt(value);
    UART1_WriteByte((uint8_t)'\n');
}

void Bluetooth_SendKeyFixed1(const char *key, int32_t value_x10)
{
    uint32_t magnitude;
    UART1_WriteString(key);
    UART1_WriteByte((uint8_t)':');

    if (value_x10 < 0)
    {
        UART1_WriteByte((uint8_t)'-');    /* keeps the sign for -0.5 too      */
        magnitude = (uint32_t)(-(value_x10 + 1)) + 1u;
    }
    else
    {
        magnitude = (uint32_t)value_x10;
    }

    Bluetooth_SendInt((int32_t)(magnitude / 10u));
    UART1_WriteByte((uint8_t)'.');
    UART1_WriteByte((uint8_t)('0' + (magnitude % 10u)));
    UART1_WriteByte((uint8_t)'\n');
}
