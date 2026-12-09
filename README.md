# Home Appliances Control (Smart Home)

CSE322 - Introduction to Embedded Systems, Fall 2026, Ain Shams University.

A Bluetooth-controlled home-appliance prototype. A Flutter phone app talks to a
TM4C123GH6PM (Tiva C) board through an HC-05 module. The board switches a 220 V
lamp and a power plug, reads a magnetic door switch and an LM35 temperature sensor,
and reports everything back to the app.

## Features

- Lamp on/off from the app (relay wired in parallel with the manual switch)
- Motion-triggered lamp control can be enabled or disabled from the app
- Power plug on/off from the app
- Window open/close/stop controls and adjustable position from the app
- Door status (open/closed) with a saved, timestamped log in the app
- Room temperature shown in the app, refreshed every second
- Temperature limit set from the app, with an alert when it is exceeded

## Repository structure

```
.
├── Project Description.pdf   # assignment brief
├── Diagrams.pdf              # architecture and flow diagrams
├── tiva-code/                # firmware (C, interrupt-driven)
│   ├── main.c
│   ├── app/                  # protocol and system control
│   ├── config/               # pin map, register definitions
│   ├── drivers/              # adc, gpio, systick, uart
│   └── modules/              # bluetooth, door, motion lamp, motor, relays, temperature
└── mobile-app/               # Flutter app
    └── lib/                  # protocol, state, storage, transport, ui
```

## Hardware and pins

| Part | Board pin |
|---|---|
| Lamp relay input | PA2 |
| Plug relay input | PA3 |
| Door switch (other wire to GND) | PA4 |
| Motion sensor output | PE1 |
| LM35 output | PE3 (AIN0) |
| HC-05 TXD to board | PB0 (UART1 RX) |
| HC-05 RXD from board | PB1 (UART1 TX) |

Relays, LM35 and HC-05 run from an external 5 V supply whose GND is shared with
the LaunchPad. The LaunchPad is powered over USB.

## Bluetooth protocol

ASCII lines ending in a newline, 9600 baud.

| Direction | Message | Meaning |
|---|---|---|
| App to board | `LAMP:1` / `LAMP:0` | Lamp on / off |
| App to board | `PLUG:1` / `PLUG:0` | Plug on / off |
| App to board | `MOTION:1` / `MOTION:0` | Enable / disable motion-triggered lamp control (sensor stays powered) |
| App to board | `LIMIT:<n>` | Set temperature limit in °C |
| App to board | `STATUS?` | Ask for full status |
| Board to app | `TEMP:27.5` | Temperature, every second |
| Board to app | `DOOR:OPEN` / `DOOR:CLOSED` | Sent on every door change |
| Board to app | `ALARM:1` / `ALARM:0` | Above / back within the limit |
| Board to app | `MOTION:1` / `MOTION:0` | Motion-triggered lamp control state in status snapshot |
| Board to app | `ACK:<command>` | Confirms a received command |

## Build and run

**Firmware with IAR:** open `tiva-code/iar-workspace.eww` in IAR Embedded
Workbench, select the TM4C123GH6PM target, then build and use Download and Debug
with the LaunchPad's ICDI debugger.

**App:**

```bash
cd mobile-app
flutter pub get
flutter run
```
