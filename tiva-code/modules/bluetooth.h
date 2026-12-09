/******************************************************************************
 * File    : bluetooth.h
 * Module  : HC-05 Bluetooth link (line-based ASCII protocol over UART1)
 * Target  : TM4C123GH6PM, IAR Embedded Workbench
 *
 * Wiring  : HC-05 TXD -> PB0 (U1Rx), HC-05 RXD <- PB1 (U1Tx), 9600 baud
 * Protocol: ASCII lines ending in '\n' (a '\r' immediately before it is ignored)
 *   App -> board : LAMP:1/0, PLUG:1/0, MOTION:1/0, LIMIT:<n>, STATUS?
 *   Board -> app : TEMP:27.5, DOOR:OPEN/CLOSED, ALARM:1/0, MOTION:1/0, ACK:<command>
 *
 * This module only moves lines in and out. Parsing the commands and building
 * the replies is done in protocol.c
 *
 * Typical main loop use:
 *     char line[BT_LINE_MAX];
 *     Bluetooth_Update();
 *     if (Bluetooth_ConsumeLine(line, sizeof(line))) {
 *         ...handle "LAMP:1" etc...
 *         Bluetooth_SendKeyValue("ACK", line);        // "ACK:LAMP:1\n"
 *     }
 *     Bluetooth_SendKeyFixed1("TEMP", 275);            // "TEMP:27.5\n"
 ******************************************************************************/
#ifndef BLUETOOTH_H
#define BLUETOOTH_H

#include <stdbool.h>
#include <stdint.h>

/*------------------------------- Configuration -----------------------------*/
#define BT_BAUD_RATE   9600u   /* HC-05 default data-mode baud, fixed by spec */
#define BT_LINE_MAX    32u     /* longest accepted line including '\0'            */

/*------------------------------- Public API --------------------------------*/
/**
 * Start UART1 for the HC-05 at BT_BAUD_RATE
 * sys_clk_hz: system clock in Hz (same value given to SysTick_Init)
 */
void Bluetooth_Init(uint32_t sys_clk_hz);

/**
 * Collect received characters into a line. Call it every main-loop pass.
 * It stops when a full line is ready and waits for Bluetooth_ConsumeLine(),
 * so later bytes stay in the UART RX buffer until it fills
 * After RX loss, discards queued data and ignores bytes through the next LF
 */
void Bluetooth_Update(void);

/** return: true if a complete line is waiting (not consumed yet) */
bool Bluetooth_HasLine(void);

/**
 * Take the received line, if any
 * line_out: buffer for the line, '\0'-terminated, without '\r'/'\n'
 * out_size: size of line_out (BT_LINE_MAX is always enough)
 * return: true if a complete line was copied. If the buffer is too small,
 * returns false and keeps the line for retry; no truncated command is returned
 */
bool Bluetooth_ConsumeLine(char *line_out, uint8_t out_size);

/** Send text as is (no newline added) */
void Bluetooth_SendString(const char *str);

/** Send text followed by '\n', e.g. Bluetooth_SendLine("DOOR:OPEN") */
void Bluetooth_SendLine(const char *line);

/** Send "<key>:<value>\n", e.g. ("ALARM", "1") -> "ALARM:1\n" */
void Bluetooth_SendKeyValue(const char *key, const char *value);

/** Send "<key>:<number>\n", e.g. ("LIMIT", 30) -> "LIMIT:30\n" */
void Bluetooth_SendKeyInt(const char *key, int32_t value);

/**
 * Send a number with one decimal, given in tenths, without using floats
 * in printf: ("TEMP", 275) -> "TEMP:27.5\n", ("TEMP", -5) -> "TEMP:-0.5\n"
 */
void Bluetooth_SendKeyFixed1(const char *key, int32_t value_x10);

/** return: true when queued text has finished hardware transmission */
bool Bluetooth_TxIdle(void);

#endif 