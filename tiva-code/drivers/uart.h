/******************************************************************************
 * File    : uart.h
 * Module  : UART1 driver, interrupt driven (used by the HC-05 Bluetooth module)
 * Target  : TM4C123GH6PM (Tiva C LaunchPad), IAR Embedded Workbench
 *
 * Pins    : PB0 = U1Rx  (connect to HC-05 TXD)
 *           PB1 = U1Tx  (connect to HC-05 RXD)
 * Format  : 8 data bits, no parity, 1 stop bit (8N1), baud set by UART1_Init
 *
 * How it works
 *   RX: the UART1 interrupt moves every received byte from the hardware FIFO
 *       into a software ring buffer. The main loop reads it with
 *       UART1_ReadByte(); overflow is detected and requires recovery.
 *   TX: UART1_WriteByte()/UART1_WriteString() put bytes into a software ring
 *       buffer; waits if full. The UART1 interrupt feeds the hardware FIFO
 *       until the buffer is empty
 *
 * IMPORTANT: UART1_Handler must be placed in the vector table (startup_ewarm.c, entry "UART1 Rx and Tx")
 ******************************************************************************/
#ifndef UART_H
#define UART_H

#include <stdbool.h>
#include <stdint.h>

/*------------------------------- Configuration -----------------------------*/
/* Ring buffer sizes, must be powers of two (index wrap uses a mask) */
#define UART1_RX_BUFFER_SIZE   64u
#define UART1_TX_BUFFER_SIZE   128u
/* NVIC priority of the UART1 interrupt (0 = highest, 7 = lowest) */
#define UART1_IRQ_PRIORITY     2u

/*------------------------------- Public API --------------------------------*/
/**
 * Configure UART1 on PB0/PB1 and enable its interrupt
 * sys_clk_hz: system clock in Hz (16000000 after reset, PIOSC)
 * baud: baud rate (9600 for the HC-05)
 */
void UART1_Init(uint32_t sys_clk_hz, uint32_t baud);

/**
 * queue one byte for sending and Waits if the TX buffer is full
 * call from the main loop only, with UART initialized and running
 */
void UART1_WriteByte(uint8_t byte);

/** queue a '\0' erminated string for sending (the '\0' is not sent) */
void UART1_WriteString(const char *str);

/** return: true when the software queue and hardware transmitter are idle*/
bool UART1_TxIdle(void);

/**
 * Take one received byte from the RX buffer (non-blocking)
 * byte_out: where to store the byte
 * return: true if a byte was read, false if nothing was waiting
 */
bool UART1_ReadByte(uint8_t *byte_out);

/** return: number of received bytes waiting in the RX buffer */
uint16_t UART1_RxAvailable(void);

/**
 * Diagnostic count of RX losses/error events since last call
 * May count an error and its discarded byte separately, Resets counter only
 */
uint32_t UART1_ConsumeRxDropped(void);

/** Flush queued RX data after a detected loss; return true if recovered
 *  The caller must discard through the next newline before accepting commands */
bool UART1_RecoverRx(void);

/** UART1 interrupt handler, referenced from the vector table */
void UART1_Handler(void);

#endif
