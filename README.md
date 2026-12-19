# Home Appliances Control (Smart Home)

CSE322 - Introduction to Embedded Systems, Fall 2026, Ain Shams University.

A Bluetooth-controlled smart-home prototype. A Flutter Android app (**SH-Controller**) talks to a **TM4C123GH6PM (Tiva C)** board through an **HC-05** Bluetooth Classic module. The board switches a 220 V lamp and power plug, automates the lamp with a motion sensor, drives a motorized window/curtain servo, monitors a magnetic door switch and an LM35 temperature sensor, enforces a hardware security mode with buzzer and status LEDs, and reports all state back to the app.

## Features

### Hardware & Firmware (`tiva-code/`)
- **Lamp & Power Plug Relays:** Remote on/off switching over Bluetooth (lamp relay wired in parallel with the manual switch).
- **Motion-Aware Lamp Control:** A motion sensor on `PE1` automatically turns the lamp relay on when movement is detected and turns it off after **30 seconds** of inactivity (`MOTION_LAMP_DEFAULT_HOLD_TIME_MS`), pushing `LAMP:1` / `LAMP:0` updates to the app. Motion-triggered control can be enabled or disabled from the app (`MOTION:1` / `MOTION:0`).
- **Smart Window / Curtain Servo:** An SG90 hobby servo driven by 50 Hz hardware PWM (`PB6` / `M0PWM0`) with smooth ramping (10 µs steps every 20 ms between `1000 µs` closed and `2000 µs` open, ~2 s full travel). Supports open, close, stop, and 0–100% positioning.
- **Magnetic Door Switch:** Debounced door contact sensor reporting `OPEN` / `CLOSED` transitions in real time.
- **Room Temperature & Overtemperature Alarm:** LM35 sensor sampled every second via `ADC0` (`PE3` / `AIN0`), compared against a configurable limit (default **30 °C**). Exceeding the limit activates the hardware buzzer (`PA5`), the temperature red LED (`PA7`), and sends `ALARM:1`.
- **Security Mode & Breach Buzzer:** Arming Security Mode (`SEC:1`) triggers the hardware buzzer (`PA5`) and security red LED (`PA6`) if the door opens (or is already open when armed), and notifies the app (`BUZZER:1`). The buzzer can be silenced (`BUZZER:0`) without disarming, or cleared by disarming (`SEC:0`).

### Mobile App (`mobile-app/`, **SH-Controller**)
- **Controls & Sensors Dashboard:** Live room temperature, door contact badge, pessimistic relay toggles (updated on `ACK`), motion-lamp toggle, **Close All** quick action, and a **Window** card with Open/Stop/Close buttons and a 0–100% position slider.
- **Temperature Threshold & Alerts:** Configurable limit (**15 °C – 50 °C**) with an in-app safety alarm banner and haptic feedback.
- **Security Mode & Breach Banner:** Arm/disarm Security Mode from the dashboard header; an active door breach displays a high-visibility alert banner with haptic feedback and a **Silence** button (`BUZZER:0`).
- **Phone Buzzer:** The phone beeps and vibrates (on the alarm volume stream) whenever the board's buzzer is on, using the same rule as the firmware (`s_active || temp_alarm`): a security breach (`BUZZER:1`) or the over-temperature alarm (`ALARM:1`). It stops when the buzzer is silenced, the alarm clears, or Bluetooth disconnects.
- **Voice Command Control:** On-device English speech-to-text (`speech_to_text`) with interim transcript support for:
  - Lamp on/off (e.g., *"turn on the light"*, *"lamp off"*)
  - Power plug on/off (e.g., *"turn on the plug"*, *"outlet off"*)
  - Window / curtain control (e.g., *"open the window"*, *"close the curtain"*, *"stop the window"*)
  - Temperature limit (e.g., *"set temperature limit to 25"*)
  - Security mode (e.g., *"enable security mode"*, *"disarm security"*)
  - Close all devices (e.g., *"turn everything off"*, *"close all"*)
- **Countdown Task Scheduling:** Create persisted one-shot countdown timers for **Lamp ON/OFF**, **Plug ON/OFF**, and **Close All**, with status tracking (`PENDING`, `COMPLETED`, `FAILED`).
- **Door Event History:** Persistent local log of the 20 most recent door transitions (newest first) with a clear-history option.
- **Bluetooth & Simulator Mode:** Classic Bluetooth (RFCOMM SPP) device picker, connection status badge, manual `STATUS?` sync, light/dark/system theme toggle, and a built-in **Simulator Mode** (enabled by default) for testing without hardware.

## Repository structure

```text
.
├── docs/
│   ├── Project Description.pdf   # assignment brief
│   └── Diagrams.pdf              # architecture and flow diagrams
├── tiva-code/                    # firmware (C, 16 MHz, SysTick & UART1)
│   ├── main.c
│   ├── iar-workspace.eww         # IAR Embedded Workbench workspace
│   ├── app/                      # protocol parser/dispatcher & system_ctrl loop
│   ├── config/                   # pin_map.h, tm4c123gh6pm.h register definitions
│   ├── drivers/                  # adc, gpio, pwm, systick, uart
│   └── modules/                  # bluetooth, buzzer, door, motion_lamp, motor, relays, temperature
└── mobile-app/                   # Flutter Android app (SH-Controller)
    ├── docs/                     # ADRs, design specs, GLOSSARY.md
    ├── lib/                      # protocol, state, storage, transport, ui, voice
    └── test/                     # unit and widget tests
```

## Hardware, ports, and pins

| Port | Board pin | Signal / Peripheral | Direction / Mode | Part / Function |
|---|---|---|---|---|
| **Port A** | `PA2` | GPIO | Digital Output | Lamp relay module `IN` |
| **Port A** | `PA3` | GPIO | Digital Output | Plug relay module `IN` |
| **Port A** | `PA4` | GPIO | Digital Input | Magnetic door switch (other wire to GND) |
| **Port A** | `PA5` | GPIO | Digital Output (8 mA) | Active 5V/6V DC buzzer (temperature alarm or security breach) |
| **Port A** | `PA6` | GPIO | Digital Output | Security Red LED (active high) |
| **Port A** | `PA7` | GPIO | Digital Output | Temperature Red LED (active high) |
| **Port B** | `PB0` | `U1Rx` | UART1 RX (9600 baud) | HC-05 `TXD` to board |
| **Port B** | `PB1` | `U1Tx` | UART1 TX (9600 baud) | HC-05 `RXD` from board |
| **Port B** | `PB6` | `M0PWM0` | PWM0 Gen0 Out A (50 Hz) | Servo motor signal (window/curtain) |
| **Port E** | `PE1` | GPIO | Digital Input (pull-down) | Motion sensor (PIR) output |
| **Port E** | `PE3` | `AIN0` | ADC0 Channel 0 (Analog) | LM35 temperature sensor output |

Relays, LM35, servo, buzzer, and HC-05 run from an external 5 V supply whose GND is shared with the LaunchPad. The LaunchPad is powered over USB.

## Bluetooth protocol

Newline-terminated ASCII lines (`\n`) over UART1 / RFCOMM SPP at **9600 baud**.

| Direction | Message | Meaning |
|---|---|---|
| App to board | `LAMP:1` / `LAMP:0` | Turn lamp relay on / off |
| App to board | `PLUG:1` / `PLUG:0` | Turn power plug relay on / off |
| App to board | `MOTION:1` / `MOTION:0` | Enable / disable motion-triggered lamp control |
| App to board | `LIMIT:<n>` | Set temperature alert limit in °C (15–50 in app) |
| App to board | `SEC:1` / `SEC:0` | Arm / disarm Security Mode |
| App to board | `BUZZER:1` / `BUZZER:0` | Activate / silence security buzzer |
| App to board | `MOTOR:OPEN` / `MOTOR:CLOSE` / `MOTOR:STOP` | Open, close, or stop window servo |
| App to board | `MOTOR:<0-100>` | Move window servo to target percentage (0–100%) |
| App to board | `STATUS?` | Request full state snapshot |
| Board to app | `TEMP:<float>` | Room temperature in °C (e.g. `TEMP:27.5`), sent every 1 s and on `STATUS?` |
| Board to app | `DOOR:OPEN` / `DOOR:CLOSED` | Door contact state, sent on change and on `STATUS?` |
| Board to app | `ALARM:1` / `ALARM:0` | Overtemperature alarm active / cleared, sent on change and on `STATUS?` |
| Board to app | `SEC:1` / `SEC:0` | Security Mode state, sent on `STATUS?` |
| Board to app | `BUZZER:1` / `BUZZER:0` | Security buzzer state, sent when board triggers buzzer and on `STATUS?` |
| Board to app | `MOTION:1` / `MOTION:0` | Motion-triggered lamp control state, sent on `STATUS?` |
| Board to app | `MOTOR:<OPENING\|CLOSING\|OPEN\|CLOSED\|STOPPED>` | Window servo state, sent on change and on `STATUS?` |
| Board to app | `MPOS:<0-100>` | Window servo position (0–100%), sent on motor change and on `STATUS?` |
| Board to app | `LAMP:1` / `LAMP:0` | Lamp relay state, sent on motion-lamp change and on `STATUS?` |
| Board to app | `PLUG:1` / `PLUG:0` | Power plug relay state, sent on `STATUS?` |
| Board to app | `LIMIT:<n>` | Current temperature limit in °C, sent on `STATUS?` |
| Board to app | `ACK:<command>` | Confirms a received command (`LAMP`, `PLUG`, `MOTION`, `LIMIT`, `SEC`, `BUZZER`, `MOTOR`) |

## Build and run

### Firmware (`tiva-code/`)
Open `tiva-code/iar-workspace.eww` in **IAR Embedded Workbench**, select the `TM4C123GH6PM` device, build, and flash through the LaunchPad's ICDI debugger.

### Mobile App (`mobile-app/`)
Pair the HC-05 module in Android Bluetooth settings first if connecting to physical hardware (Bluetooth Classic SPP, not BLE). Voice commands require microphone permission (`RECORD_AUDIO`).

```bash
cd mobile-app
flutter pub get
flutter run
```

To run the app's test suite:

```bash
cd mobile-app
flutter test
```
