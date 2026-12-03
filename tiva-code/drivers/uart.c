/******************************************************************************
 * File    : uart.c
 * Module  : UART1 driver, interrupt driven
 * Target  : TM4C123GH6PM, IAR Embedded Workbench
 * See uart.h for pins, settings and API description.
 ******************************************************************************/
#include "uart.h"
#include "tm4c123gh6pm.h"
#include <stdbool.h>
#include <stdint.h>

/*----------------------------- Private defines -----------------------------*/
#define UART1_CLOCK_BIT     (1u << 1)    /* bit 1 = UART1 in RCGCUART/PRUART  */
#define GPIOB_CLOCK_BIT     (1u << 1)    /* bit 1 = Port B in RCGCGPIO/PRGPIO */
#define PB0_PB1_PINS        0x03u        /* bits 0 and 1 of Port B            */
#define PB0_PB1_PCTL_MASK   0x000000FFu  /* PMC0 and PMC1 fields              */
#define PB0_PB1_PCTL_UART   0x00000011u  /* function 1 = U1Rx / U1Tx          */

#define UART1_IRQ_NUMBER    6u           /* UART1 is interrupt 6 in the NVIC  */
#define UART1_NVIC_BIT      (1u << UART1_IRQ_NUMBER)
#define UART1_PRI_SHIFT     21u          /* INTC field of NVIC_PRI1 (int 6)   */
#define UART1_PRI_MASK      (0x7u << UART1_PRI_SHIFT)

/* Error bits returned in the upper part of UARTDR with each received byte */
#define UART_DR_ERROR_BITS  (UART_DR_OE | UART_DR_BE | UART_DR_PE | UART_DR_FE)

/* Every UART1 interrupt source this driver cares about */
#define UART1_ALL_INTS      (UART_ICR_RXIC | UART_ICR_RTIC | UART_ICR_TXIC | \
                            UART_ICR_OEIC | UART_ICR_BEIC | UART_ICR_PEIC | \
                            UART_ICR_FEIC)

#define RX_MASK             (UART1_RX_BUFFER_SIZE - 1u) /*wraps the position back to 0 at the end of the array*/
#define TX_MASK             (UART1_TX_BUFFER_SIZE - 1u)

#if ((UART1_RX_BUFFER_SIZE & RX_MASK) != 0u) || ((UART1_TX_BUFFER_SIZE & TX_MASK) != 0u)
#error "UART1 buffer sizes must be powers of two" /* stops build */
#endif

/*----------------------------- Private data --------------------------------*/
/* RX ring: the ISR writes s_rx_head, the main loop writes s_rx_tail
 * TX ring: main writes s_tx_head; ISR or masked main writes s_tx_tail
 * Indices are free-running; (head - tail) is the number of bytes stored     
 * volatile tells the compiler these values can change inside the interrupt, so it must always re-read them */
static volatile uint8_t  s_rx_buf[UART1_RX_BUFFER_SIZE];
static volatile uint16_t s_rx_head = 0u;
static volatile uint16_t s_rx_tail = 0u;

static volatile uint8_t  s_tx_buf[UART1_TX_BUFFER_SIZE];
static volatile uint16_t s_tx_head = 0u;
static volatile uint16_t s_tx_tail = 0u;

static volatile uint32_t s_rx_dropped = 0u;
static volatile bool s_rx_fault = false; /* stop queuing after a lost byte */

/*----------------------------- Private functions ---------------------------*/
/* Short critical sections only mask the UART1 interrupt, not all of them.
 * NVIC EN0/DIS0 writes are atomic (writing 0 to a bit has no effect)       */
static void UART1_IrqDisable(void)
{
    NVIC_DIS0_R = UART1_NVIC_BIT;
}

static void UART1_IrqEnable(void)
{
    NVIC_EN0_R = UART1_NVIC_BIT;
}

/* Move bytes from the TX ring into the hardware FIFO until one of them is
 * full/empty. Enable the TX interrupt only while bytes are still waiting.
 * Called from the ISR, or from main with the UART1 interrupt masked        */
static void UART1_TxFill(void)
{
    while ((s_tx_head != s_tx_tail) && ((UART1_FR_R & UART_FR_TXFF) == 0u))
    {
        UART1_DR_R = (uint32_t)s_tx_buf[s_tx_tail & TX_MASK];
        s_tx_tail++;
    }

    if (s_tx_head != s_tx_tail)
    {
        /* FIFO is full now; the interrupt fires when it drains below 1/8 */
        UART1_IM_R |= UART_IM_TXIM;
    }
    else
    {
        UART1_IM_R &= ~(uint32_t)UART_IM_TXIM;
    }
}

/*----------------------------- Public functions ----------------------------*/
void UART1_Init(uint32_t sys_clk_hz, uint32_t baud)
{
    uint32_t brd_x64;

    UART1_IrqDisable();

    /* 1. Enable clocks for UART1 and GPIO Port B, wait until they are ready */
    SYSCTL_RCGCUART_R |= UART1_CLOCK_BIT;
    SYSCTL_RCGCGPIO_R |= GPIOB_CLOCK_BIT;
    while ((SYSCTL_PRUART_R & UART1_CLOCK_BIT) == 0u)
    {
    }
    while ((SYSCTL_PRGPIO_R & GPIOB_CLOCK_BIT) == 0u)
    {
    }

    /* 2. Route PB0/PB1 to UART1 */
    GPIO_PORTB_AFSEL_R |= PB0_PB1_PINS;            /* alternate function     */
    GPIO_PORTB_PCTL_R   = (GPIO_PORTB_PCTL_R & ~PB0_PB1_PCTL_MASK)
                          | PB0_PB1_PCTL_UART;     /* select U1Rx/U1Tx       */
    GPIO_PORTB_DEN_R   |= PB0_PB1_PINS;            /* digital enable         */
    GPIO_PORTB_AMSEL_R &= ~PB0_PB1_PINS;           /* no analog              */
    GPIO_PORTB_PUR_R   |= (1u << 0);               /* keep U1Rx idle high if line floats */

    /* 3. Configure UART1 (must be disabled while changing settings)
     * Baud divisor = SysClk / (16 * baud). Scaled by 64 and rounded:
     *   BRD * 64 = SysClk * 4 / baud
     * 16 MHz, 9600 baud -> 6666.67 -> 6667 -> IBRD = 104, FBRD = 11          */
    brd_x64 = ((sys_clk_hz * 4u) + (baud / 2u)) / baud;

    UART1_CTL_R = 0u; /* UART disabled, normal 16x sampling */
    UART1_IBRD_R  = brd_x64 / 64u;
    UART1_FBRD_R  = brd_x64 % 64u;
    UART1_LCRH_R  = UART_LCRH_WLEN_8 | UART_LCRH_FEN; /* 8N1, FIFOs on; must
                                                    be written after IBRD/FBRD
                                                    to latch them             */
    UART1_CC_R    = 0x0u;                          /* clock source = SysClk  */

    /* 4. Interrupts: RX when the FIFO is 1/2 full, RX time-out for the last
     *    few bytes of a line, TX when the FIFO drains to 1/8, plus errors.   */
    UART1_IFLS_R  = UART_IFLS_RX4_8 | UART_IFLS_TX1_8;
    UART1_ICR_R   = UART1_ALL_INTS;                /* clear anything pending */
    UART1_IM_R    = UART_IM_RXIM | UART_IM_RTIM | UART_IM_OEIM |
                    UART_IM_FEIM | UART_IM_PEIM | UART_IM_BEIM;

    s_rx_head = 0u;
    s_rx_tail = 0u;
    s_tx_head = 0u;
    s_tx_tail = 0u;
    s_rx_dropped = 0u;
    s_rx_fault = false;

    UART1_CTL_R  |= UART_CTL_UARTEN | UART_CTL_TXE | UART_CTL_RXE;

    /* 5. NVIC: set priority and enable interrupt 6 */
    NVIC_PRI1_R = (NVIC_PRI1_R & ~UART1_PRI_MASK)
                | ((UART1_IRQ_PRIORITY & 0x7u) << UART1_PRI_SHIFT);
    UART1_IrqEnable();
}

void UART1_WriteByte(uint8_t byte)
{
    /* Normally queued; if full, wait for hardware space.
     * Also service the FIFO here so progress does not depend on the ISR. */
    while ((uint16_t)(s_tx_head - s_tx_tail) >= UART1_TX_BUFFER_SIZE)
    {
        UART1_IrqDisable();
        UART1_TxFill();
        UART1_IrqEnable();
    }

    s_tx_buf[s_tx_head & TX_MASK] = byte;
    s_tx_head++;

    /* Start (or keep) the transmission going */
    UART1_IrqDisable();
    UART1_TxFill();
    UART1_IrqEnable();
}

void UART1_WriteString(const char *str)
{
    if (str == 0)
    {
        return;
    }
    while (*str != '\0')
    {
        UART1_WriteByte((uint8_t)*str);
        str++;
    }
}

bool UART1_TxIdle(void)
{
    return (s_tx_head == s_tx_tail) &&
        ((UART1_FR_R & UART_FR_BUSY) == 0u);
}

bool UART1_ReadByte(uint8_t *byte_out)
{
    if ((byte_out == 0) || (s_rx_head == s_rx_tail))
    {
        return false;
    }

    *byte_out = s_rx_buf[s_rx_tail & RX_MASK];
    s_rx_tail++;
    return true;
}

uint16_t UART1_RxAvailable(void)
{
    return (uint16_t)(s_rx_head - s_rx_tail);
}

uint32_t UART1_ConsumeRxDropped(void)
{
    uint32_t dropped;

    UART1_IrqDisable();
    dropped = s_rx_dropped;
    s_rx_dropped = 0u;
    UART1_IrqEnable();

    return dropped;
}

/* Atomically discard queued bytes after any loss. The parser must then
 * ignore bytes until the next newline, because the command boundary is unknown. */
bool UART1_RecoverRx(void)
{
    bool fault;
    UART1_IrqDisable();
    fault = s_rx_fault;
    if (fault)
    {
        s_rx_tail = s_rx_head;
        s_rx_fault = false;
    }
    UART1_IrqEnable();
    return fault;
}

/* Called by the NVIC for every enabled UART1 interrupt source */
void UART1_Handler(void)
{
    uint32_t status = UART1_MIS_R;
    UART1_ICR_R = status;                          /* acknowledge them all   */

    /* An overrun or other hardware error makes the stream unreliable. */
    if ((status & (UART_MIS_OEMIS | UART_MIS_FEMIS |
                UART_MIS_PEMIS | UART_MIS_BEMIS)) != 0u)
    {
        s_rx_fault = true;
        s_rx_dropped++;
        UART1_ECR_R = 0u;
    }

    /* RX (FIFO level or time-out): empty the hardware FIFO */
    while ((UART1_FR_R & UART_FR_RXFE) == 0u)
    {
        uint32_t data = UART1_DR_R;

        if ((data & UART_DR_ERROR_BITS) != 0u)
        {
            /* Corrupted byte (framing/parity/break/overrun): drop it */
            s_rx_dropped++;
            s_rx_fault = true;
            UART1_ECR_R = 0u;
        }
        else if ((!s_rx_fault) && (uint16_t)(s_rx_head - s_rx_tail) < UART1_RX_BUFFER_SIZE)
        {
            s_rx_buf[s_rx_head & RX_MASK] = (uint8_t)(data & 0xFFu);
            s_rx_head++;
        }
        else
        {
            s_rx_dropped++; /* full or waiting for recovery */
            s_rx_fault = true;
        }
    }

    /* TX: refill the hardware FIFO */
    if ((status & UART_MIS_TXMIS) != 0u)
    {
        UART1_TxFill();
    }
}
