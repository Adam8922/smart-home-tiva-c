# Smart Home Controller

A Flutter app for monitoring and controlling the Tiva C smart-home controller over Bluetooth Classic. It provides live sensor readings, appliance controls, and a persistent door-activity history.

## Features

- **Controls & Sensors dashboard:** View live temperature and door-contact state, with a prominent over-temperature warning and haptic alert.
- **Phone buzzer:** The phone beeps and vibrates whenever the controller's buzzer is on (security buzzer `BUZZER:1` or over-temperature `ALARM:1`, the same rule as the firmware) and stops when both are clear or the Bluetooth link drops. It uses the alarm volume. In simulator mode it reacts to the injected alarm and buzzer states.
- **Appliance controls:** Switch the 220 V lamp and power plug relays on or off. Changes are reflected after the controller acknowledges the command.
- **Motion control:** Enable or disable motion-triggered lamp automation. Disabling it leaves the lamp in its current state.
- **Voice commands:** Hold the microphone button while speaking, then release to send commands for the lamp, plug, motion sensor, window, temperature threshold, all relays, or security mode. For example, say “turn the motion sensor off” or “enable motion control.” “Of” is also accepted as a transcription of “off.”
- **Window control:** Open, close, stop, or set the window position from a dedicated control screen.
- **Temperature alert limit:** Set the threshold from **15 °C to 50 °C**.
- **Door event history:** Review the 20 most recent open/closed transitions, shown newest first. History is saved locally and can be cleared from the app.
- **Bluetooth connection settings:** Choose a paired device, connect or disconnect, view connection status, and request a controller state sync.
- **Simulator:** Run the app without hardware and inject sample readings, door events, alarm states, and relay acknowledgements.
- **Appearance:** Follows the device's system light or dark theme.

## Bluetooth package

The app uses [`flutter_classic_bluetooth`](https://pub.dev/packages/flutter_classic_bluetooth) (`^1.7.6`) for Android Bluetooth Classic connections. The production transport communicates with an **HC-05** module using an **RFCOMM Serial Port Profile (SPP)** connection. Incoming serial data is processed as newline-delimited messages; outgoing commands are sent as newline-terminated text.

This is Bluetooth Classic serial communication, not Bluetooth Low Energy (BLE). Pair the HC-05 with the Android device in Android's Bluetooth settings before connecting in the app.

## Run the app

You will need Flutter installed with a Dart SDK satisfying the constraint in [`pubspec.yaml`](pubspec.yaml), and an Android device or emulator.

From this directory:

```sh
flutter pub get
flutter run
```

The app starts in **simulator mode** by default. To use the physical controller, open the **Bluetooth** tab, turn off **Simulator Mode**, select the paired HC-05, and tap **Connect**. Use **Sync State (STATUS?)** to request a fresh controller snapshot.

To run the tests:

```sh
flutter test
```

## App navigation

The bottom navigation bar contains three sections:

1. **Controls** — sensor readings, temperature limit, alarm, relay and motion controls, and a window-control shortcut.
2. **Door Logs** — recent door transitions and the clear-history action.
3. **Bluetooth** — paired-device selection, connection controls, state sync, and simulator tools.
