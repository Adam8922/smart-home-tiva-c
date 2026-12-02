#ifndef BLUETOOTH_H
#define BLUETOOTH_H

#include <stdbool.h>
#include <stdint.h>

void Bluetooth_Init(void);
void Bluetooth_SendString(const char *s);   /* blocking send over UART1 */
bool Bluetooth_ReadByte(uint8_t *byte);     /* true if a byte was received */

#endif