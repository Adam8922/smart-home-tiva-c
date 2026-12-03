/******************************************************************************
 * File    : bluetooth.c
 * Module  : HC-05 Bluetooth link (line-based ASCII protocol over UART1)
 * Target  : TM4C123GH6PM, IAR Embedded Workbench
 * See bluetooth.h for the protocol and API description
 ******************************************************************************/
#include "bluetooth.h"
#include "uart.h"
#include <stdbool.h>
#include <stdint.h>

/*----------------------------- Private data --------------------------------*/
static char    s_line[BT_LINE_MAX];   /* line being assembled / ready         */
static uint8_t s_line_len = 0u;       /* characters stored in s_line          */
static bool    s_cr_seen = false;    /* CR is allowed only before LF */
static bool    s_line_ready = false;  /* full line waiting to be consumed     */
static bool    s_line_overflow = false; /* discard invalid line until newline */

/* Never execute a command assembled from a damaged byte stream */
static bool Bluetooth_CheckRxFault(void)
{
    if (!UART1_RecoverRx())
        return false;

    s_line_len = 0u;
    s_line_ready = false;
    s_line_overflow = false;
    s_cr_seen = false;
    return true;
}

/*----------------------------- Private functions ---------------------------*/
/* Writes a signed integer in decimal, without sprintf */
static void Bluetooth_SendInt(int32_t value)
{
    char     digits[11];              /* 2147483648 has 10 digits             */
    uint8_t  count = 0u;
    uint32_t magnitude;

    if (value < 0)
    {
        UART1_WriteByte((uint8_t)'-');
        magnitude = (uint32_t)(-(value + 1)) + 1u; /* safe for INT32_MIN      */
    }
    else
    {
        magnitude = (uint32_t)value;
    }

    do
    {
        digits[count] = (char)('0' + (magnitude % 10u));
        magnitude /= 10u;
        count++;
    } while (magnitude != 0u);

    while (count > 0u)                /* digits were stored in reverse        */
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
    s_cr_seen = false;

    UART1_Init(sys_clk_hz, BT_BAUD_RATE);
}

void Bluetooth_Update(void)
{
    uint8_t byte;

    if (Bluetooth_CheckRxFault())
        return;

    /* Keep the finished line until the application takes it */
    while ((!s_line_ready) && UART1_ReadByte(&byte))
    {
        char c = (char)byte;

        if (Bluetooth_CheckRxFault())
            return; /* do not process the byte read before recovery */

        if (c == '\r')
        {
            if (s_cr_seen)
                s_line_overflow = true;
            s_cr_seen = true;
            continue;
        }

        if (c == '\n')
        {
            s_cr_seen = false;
            if (s_line_overflow)
            {
                /* Invalid or too long: drop it completely rather
                 * than act on a cut-off version of it */
                s_line_overflow = false;
                s_line_len = 0u;
            }
            else if (s_line_len > 0u)
            {
                s_line[s_line_len] = '\0';
                s_line_ready = true;
            }
            else
            {
                /* empty line: nothing to do */
            }
            continue;
        }

        if (s_cr_seen)
            s_line_overflow = true; /* embedded CR is not valid */

        if (s_line_overflow)
        {
            continue;                 /* skip until the end of the long line  */
        }

        /* Reject control bytes (including embedded NUL) and non-ASCII */
        if ((byte < 32u) || (byte > 126u))
        {
            s_line_overflow = true;
            s_line_len = 0u;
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
            s_line_len = 0u;
        }
    }
}

bool Bluetooth_HasLine(void)
{
    Bluetooth_CheckRxFault();
    return s_line_ready;
}

bool Bluetooth_ConsumeLine(char *line_out, uint8_t out_size)
{
    uint8_t i;

    if (Bluetooth_CheckRxFault())
        return false;

    if ((!s_line_ready) || (line_out == 0) || (out_size == 0u))
    {
        return false;
    }

    /* Never return a truncated command. Keep it for a larger buffer */
    if (out_size <= s_line_len)
    {
        line_out[0] = '\0';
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

void Bluetooth_SendString(const char *str)
{
    UART1_WriteString(str);
}

void Bluetooth_SendLine(const char *line)
{
    UART1_WriteString(line);
    UART1_WriteByte((uint8_t)'\n');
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

bool Bluetooth_TxIdle(void)
{
    return UART1_TxIdle();
}
