#include "relays.h"
#include "../drivers/gpio.h"

#define LAMP_RELAY_PIN   2u /* PA2 */
#define PLUG_RELAY_PIN   3u /* PA3 */

#define RELAY_ACTIVE_LOW 1

static bool s_lamp_on = false; //status of lamp and plug
static bool s_plug_on = false;

static bool Relay_LevelForState(bool on)
{
#if RELAY_ACTIVE_LOW
    return !on;
#else
    return on;
#endif
}

void Relays_Init(void) //we initalize both relays here
{
    GPIO_PortA_InitPin(LAMP_RELAY_PIN, GPIO_OUTPUT, GPIO_PULL_NONE);
    GPIO_PortA_InitPin(PLUG_RELAY_PIN, GPIO_OUTPUT, GPIO_PULL_NONE);

    /* Safe start: make sure both relays start OFF */
    Relays_SetLamp(false);
    Relays_SetPlug(false);
}

void Relays_SetLamp(bool on) //turns on the lamba
{
    s_lamp_on = on;
    GPIO_PortA_WritePin(LAMP_RELAY_PIN, Relay_LevelForState(on)); //on cuz it's active low
}

void Relays_SetPlug(bool on) //turns on the plugaya
{
    s_plug_on = on;
    GPIO_PortA_WritePin(PLUG_RELAY_PIN, Relay_LevelForState(on));
}

bool Relays_IsLampOn(void) //main.c calls these to return the status
{
    return s_lamp_on;
}

bool Relays_IsPlugOn(void)
{
    return s_plug_on;
}