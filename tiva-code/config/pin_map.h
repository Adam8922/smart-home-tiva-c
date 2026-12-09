#ifndef PIN_MAP_H
#define PIN_MAP_H

#include "tm4c123gh6pm.h"


// Relays (GPIO Port A)
#define RELAY_GPIO_RCGC     SYSCTL_RCGCGPIO_R0
#define RELAY_GPIO_PR       SYSCTL_PRGPIO_R0
#define RELAY_GPIO_DATA_R   GPIO_PORTA_DATA_R
#define RELAY_GPIO_DIR_R    GPIO_PORTA_DIR_R
#define RELAY_GPIO_AFSEL_R  GPIO_PORTA_AFSEL_R
#define RELAY_GPIO_DEN_R    GPIO_PORTA_DEN_R
#define RELAY_LAMP_PIN      (1U << 2)   /* PA2: Lamp relay module IN */
#define RELAY_PLUG_PIN      (1U << 3)   /* PA3: Plug relay module IN */

// Door (GPIO Port A)
#define DOOR_GPIO_RCGC      SYSCTL_RCGCGPIO_R0
#define DOOR_GPIO_PR        SYSCTL_PRGPIO_R0
#define DOOR_GPIO_DATA_R    GPIO_PORTA_DATA_R
#define DOOR_GPIO_DIR_R     GPIO_PORTA_DIR_R
#define DOOR_GPIO_AFSEL_R   GPIO_PORTA_AFSEL_R
#define DOOR_GPIO_PUR_R     GPIO_PORTA_PUR_R
#define DOOR_GPIO_PDR_R     GPIO_PORTA_PDR_R
#define DOOR_GPIO_DEN_R     GPIO_PORTA_DEN_R
#define DOOR_SWITCH_PIN     (1U << 4)   /* PA4: Magnetic door switch (other wire to GND) */

// Temperature Sensor (GPIO Port E, ADC0)
#define TEMP_GPIO_RCGC      SYSCTL_RCGCGPIO_R4
#define TEMP_GPIO_PR        SYSCTL_PRGPIO_R4
#define TEMP_GPIO_DIR_R     GPIO_PORTE_DIR_R
#define TEMP_GPIO_AFSEL_R   GPIO_PORTE_AFSEL_R
#define TEMP_GPIO_DEN_R     GPIO_PORTE_DEN_R
#define TEMP_GPIO_AMSEL_R   GPIO_PORTE_AMSEL_R
#define TEMP_SENSOR_PIN     (1U << 3)   /* PE3 (AIN0): LM35 OUT */
#define TEMP_ADC_CHANNEL    0U          /* ADC0 analog input channel AIN0 */

// Bluetooth UART1 (GPIO Port B)
#define BT_UART_GPIO_RCGC   SYSCTL_RCGCGPIO_R1
#define BT_UART_GPIO_PR     SYSCTL_PRGPIO_R1
#define BT_UART_GPIO_AFSEL_R GPIO_PORTB_AFSEL_R
#define BT_UART_GPIO_PCTL_R GPIO_PORTB_PCTL_R
#define BT_UART_GPIO_DEN_R  GPIO_PORTB_DEN_R
#define BT_UART_RX_PIN      (1U << 0)   /* PB0 (U1Rx): HC-05 TXD */
#define BT_UART_TX_PIN      (1U << 1)   /* PB1 (U1Tx): HC-05 RXD */
#define BT_UART_BAUD        9600U       /* HC-05 UART baud rate */

// Buzzer (GPIO Port A) - Active 5V/6V DC buzzer (BUZZER6V, 7mA @ 6Vdc, 4100Hz internal)
#define BUZZER_GPIO_RCGC    SYSCTL_RCGCGPIO_R0
#define BUZZER_GPIO_PR      SYSCTL_PRGPIO_R0
#define BUZZER_GPIO_DATA_R  GPIO_PORTA_DATA_R
#define BUZZER_GPIO_DIR_R   GPIO_PORTA_DIR_R
#define BUZZER_GPIO_AFSEL_R GPIO_PORTA_AFSEL_R
#define BUZZER_GPIO_PCTL_R  GPIO_PORTA_PCTL_R
#define BUZZER_GPIO_AMSEL_R GPIO_PORTA_AMSEL_R
#define BUZZER_GPIO_PUR_R   GPIO_PORTA_PUR_R
#define BUZZER_GPIO_PDR_R   GPIO_PORTA_PDR_R
#define BUZZER_GPIO_DR8R_R  GPIO_PORTA_DR8R_R
#define BUZZER_GPIO_DEN_R   GPIO_PORTA_DEN_R
#define BUZZER_PIN          (1U << 5)   /* PA5: Buzzer + (or NPN driver base) */
#define BUZZER_PIN_NUM      5U

// Security Red LED (GPIO Port A - external breadboard Red LED)
#define SEC_LED_GPIO_RCGC    SYSCTL_RCGCGPIO_R0
#define SEC_LED_GPIO_PR      SYSCTL_PRGPIO_R0
#define SEC_LED_GPIO_DATA_R  GPIO_PORTA_DATA_R
#define SEC_LED_GPIO_DIR_R   GPIO_PORTA_DIR_R
#define SEC_LED_GPIO_AFSEL_R GPIO_PORTA_AFSEL_R
#define SEC_LED_GPIO_PCTL_R  GPIO_PORTA_PCTL_R
#define SEC_LED_GPIO_AMSEL_R GPIO_PORTA_AMSEL_R
#define SEC_LED_GPIO_PUR_R   GPIO_PORTA_PUR_R
#define SEC_LED_GPIO_PDR_R   GPIO_PORTA_PDR_R
#define SEC_LED_GPIO_DEN_R   GPIO_PORTA_DEN_R
#define SEC_LED_RED_PIN      (1U << 6)  /* PA6: Breadboard Security Red LED (active high) */
#define SEC_LED_RED_PIN_NUM  6U

// Temperature Red LED (GPIO Port A - external breadboard Red LED)
#define TEMP_LED_GPIO_RCGC    SYSCTL_RCGCGPIO_R0
#define TEMP_LED_GPIO_PR      SYSCTL_PRGPIO_R0
#define TEMP_LED_GPIO_DATA_R  GPIO_PORTA_DATA_R
#define TEMP_LED_GPIO_DIR_R   GPIO_PORTA_DIR_R
#define TEMP_LED_GPIO_AFSEL_R GPIO_PORTA_AFSEL_R
#define TEMP_LED_GPIO_PCTL_R  GPIO_PORTA_PCTL_R
#define TEMP_LED_GPIO_AMSEL_R GPIO_PORTA_AMSEL_R
#define TEMP_LED_GPIO_PUR_R   GPIO_PORTA_PUR_R
#define TEMP_LED_GPIO_PDR_R   GPIO_PORTA_PDR_R
#define TEMP_LED_GPIO_DEN_R   GPIO_PORTA_DEN_R
#define TEMP_LED_RED_PIN      (1U << 7)  /* PA7: Breadboard Temperature Red LED (active high) */
#define TEMP_LED_RED_PIN_NUM  7U

// Servo signal: PB5 = M0PWM3 (PWM module 0, generator 1, output B)
#define SERVO_GPIO_RCGC       SYSCTL_RCGCGPIO_R1
#define SERVO_GPIO_PR         SYSCTL_PRGPIO_R1
#define SERVO_GPIO_DIR_R      GPIO_PORTB_DIR_R
#define SERVO_GPIO_AFSEL_R    GPIO_PORTB_AFSEL_R
#define SERVO_GPIO_PCTL_R     GPIO_PORTB_PCTL_R
#define SERVO_GPIO_AMSEL_R    GPIO_PORTB_AMSEL_R
#define SERVO_GPIO_DEN_R      GPIO_PORTB_DEN_R
#define SERVO_PWM_PIN         (1U << 5)   /* PB5: servo signal (orange/yellow wire) */
#define SERVO_PCTL_MASK       0x00F00000U /* PMC5 field (bits 23:20) to reset any old value */
#define SERVO_PCTL_M0PWM3     0x00400000U /* function 4 on PB5 = M0PWM3            */
#endif
