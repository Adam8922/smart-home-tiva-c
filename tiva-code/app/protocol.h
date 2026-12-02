#ifndef PROTOCOL_H
#define PROTOCOL_H


void Protocol_Init(void);

/* Call every main-loop iteration: reads incoming commands and sends
   TEMP / DOOR / ALARM messages when something changed. */
void Protocol_Process(void);

#endif