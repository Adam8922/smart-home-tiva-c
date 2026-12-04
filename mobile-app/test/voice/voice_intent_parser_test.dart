import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/voice/voice_intent_parser.dart';

void main() {
  group('VoiceIntentParser', () {
    const parser = VoiceIntentParser();

    group('Lamp intents (basic)', () {
      test('parses "turn on lamp" as LampIntent(turnOn: true)', () {
        final result = parser.parse('turn on lamp');
        expect(result, const LampIntent(turnOn: true));
        expect((result as LampIntent).displayLabel, 'light turning on');
      });

      test('parses "turn off lamp" as LampIntent(turnOn: false)', () {
        final result = parser.parse('turn off lamp');
        expect(result, const LampIntent(turnOn: false));
        expect((result as LampIntent).displayLabel, 'light turning off');
      });

      test('returns Unrecognized for empty or unrelated text', () {
        expect(parser.parse(''), const Unrecognized());
        expect(parser.parse('   '), const Unrecognized());
        expect(parser.parse('hello world'), const Unrecognized());
      });
    });

    group('Lamp intents (synonyms, normalization, filler words)', () {
      test('supports all ON synonyms for lamp and light', () {
        for (final phrase in [
          'open lamp',
          'turn on lamp',
          'switch on lamp',
          'open light',
          'turn on light',
          'switch on light',
        ]) {
          expect(
            parser.parse(phrase),
            const LampIntent(turnOn: true),
            reason: 'Failed for "$phrase"',
          );
        }
      });

      test('supports all OFF synonyms for lamp and light', () {
        for (final phrase in [
          'close lamp',
          'turn off lamp',
          'switch off lamp',
          'close light',
          'turn off light',
          'switch off light',
        ]) {
          expect(
            parser.parse(phrase),
            const LampIntent(turnOn: false),
            reason: 'Failed for "$phrase"',
          );
        }
      });

      test('is case-insensitive, strips punctuation, and tolerates filler words', () {
        expect(
          parser.parse('Please, TURN ON the Light!'),
          const LampIntent(turnOn: true),
        );
        expect(
          parser.parse('Hey app, could you switch off my lamp please?'),
          const LampIntent(turnOn: false),
        );
      });

      test('enforces word boundaries for device and action tokens', () {
        expect(parser.parse('turn on flashlight'), const Unrecognized());
        expect(parser.parse('turn on clamped'), const Unrecognized());
        expect(parser.parse('reopen lamp'), const Unrecognized());
      });
    });

    group('Plug intents', () {
      test('supports all ON synonyms for plug, socket, and outlet', () {
        for (final phrase in [
          'open plug',
          'turn on plug',
          'switch on plug',
          'open socket',
          'turn on socket',
          'switch on socket',
          'open outlet',
          'turn on outlet',
          'switch on outlet',
        ]) {
          final result = parser.parse(phrase);
          expect(
            result,
            const PlugIntent(turnOn: true),
            reason: 'Failed for "$phrase"',
          );
          expect((result as PlugIntent).displayLabel, 'plug turning on');
        }
      });

      test('supports all OFF synonyms for plug, socket, and outlet', () {
        for (final phrase in [
          'close plug',
          'turn off plug',
          'switch off plug',
          'close socket',
          'turn off socket',
          'switch off socket',
          'close outlet',
          'turn off outlet',
          'switch off outlet',
        ]) {
          final result = parser.parse(phrase);
          expect(
            result,
            const PlugIntent(turnOn: false),
            reason: 'Failed for "$phrase"',
          );
          expect((result as PlugIntent).displayLabel, 'plug turning off');
        }
      });

      test('tolerates filler words, case, and punctuation for plug', () {
        expect(
          parser.parse('Could you please TURN ON the power outlet?'),
          const PlugIntent(turnOn: true),
        );
        expect(
          parser.parse('Switch off that socket, thanks.'),
          const PlugIntent(turnOn: false),
        );
      });
    });

    group('Temperature Threshold intents', () {
      test('parses valid temp, temperature, and threshold commands', () {
        final r1 = parser.parse('set temperature to 25');
        expect(r1, const TemperatureThresholdIntent(celsius: 25));
        expect(
          (r1 as TemperatureThresholdIntent).displayLabel,
          'setting temp threshold to 25°C',
        );

        expect(
          parser.parse('set temp threshold 22'),
          const TemperatureThresholdIntent(celsius: 22),
        );
        expect(
          parser.parse('Threshold 30 degrees Celsius'),
          const TemperatureThresholdIntent(celsius: 30),
        );
        expect(
          parser.parse('change temp to 28°C'),
          const TemperatureThresholdIntent(celsius: 28),
        );
      });

      test('accepts exact boundary values 15°C and 50°C', () {
        expect(
          parser.parse('set temp to 15'),
          const TemperatureThresholdIntent(celsius: 15),
        );
        expect(
          parser.parse('set temperature to 50'),
          const TemperatureThresholdIntent(celsius: 50),
        );
      });

      test('returns OutOfRange for values outside 15°C–50°C', () {
        const expected = OutOfRange('Temperature must be between 15°C and 50°C');
        expect(parser.parse('set temp to 14'), expected);
        expect(parser.parse('set temperature to 51'), expected);
        expect(parser.parse('set threshold to 0'), expected);
        expect(parser.parse('set temp to -5'), expected);
        expect(parser.parse('set temp to -15'), expected);
      });
    });

    group('Rejections and conflict rules', () {
      test('rejects decimals as Unrecognized', () {
        expect(parser.parse('set temp to 25.5'), const Unrecognized());
        expect(parser.parse('set temperature to 25.0'), const Unrecognized());
      });

      test('rejects multiple numbers as Unrecognized', () {
        expect(parser.parse('set temp to 20 or 25'), const Unrecognized());
        expect(parser.parse('set threshold 18 22'), const Unrecognized());
      });

      test('rejects non-Celsius units as Unrecognized', () {
        expect(parser.parse('set temp to 75 fahrenheit'), const Unrecognized());
        expect(parser.parse('set temp to 25 fahrenheit'), const Unrecognized());
        expect(parser.parse('set temp to 25°F'), const Unrecognized());
        expect(parser.parse('set temp to 75 °F'), const Unrecognized());
        expect(parser.parse('set temp to 25 degrees f'), const Unrecognized());
      });

      test('rejects missing device or missing action/value as Unrecognized', () {
        expect(parser.parse('lamp'), const Unrecognized());
        expect(parser.parse('plug'), const Unrecognized());
        expect(parser.parse('turn on'), const Unrecognized());
        expect(parser.parse('turn off'), const Unrecognized());
        expect(parser.parse('set temperature'), const Unrecognized());
        expect(parser.parse('25'), const Unrecognized());
      });

      test('rejects conflicting devices or conflicting actions as Unrecognized', () {
        expect(parser.parse('turn on lamp and plug'), const Unrecognized());
        expect(parser.parse('turn on off lamp'), const Unrecognized());
        expect(parser.parse('open and close plug'), const Unrecognized());
        expect(
          parser.parse('switch on lamp and set temperature to 25'),
          const Unrecognized(),
        );
        expect(
          parser.parse('turn off the light or open the socket'),
          const Unrecognized(),
        );
      });
    });

    group('Close All intents', () {
      test('parses all supported standalone Close All phrases', () {
        for (final phrase in [
          'close all',
          'turn off all',
          'switch off all',
          'turn off everything',
          'close everything',
        ]) {
          final result = parser.parse(phrase);
          expect(
            result,
            const CloseAllIntent(),
            reason: 'Failed for "$phrase"',
          );
          expect((result as CloseAllIntent).displayLabel, 'closing all devices');
        }
      });

      test('tolerates filler words, case, and punctuation for Close All', () {
        expect(
          parser.parse('Please, CLOSE ALL!'),
          const CloseAllIntent(),
        );
        expect(
          parser.parse('Hey app, could you turn off everything please?'),
          const CloseAllIntent(),
        );
      });

      test('rejects Close All combined with single-device targets or conflicting ON verbs', () {
        for (final phrase in [
          'turn off all and open lamp',
          'close all security',
          'turn on and close all',
          'open and close all',
          'enable and close everything',
          'arm turn off all',
          'switch on and switch off all',
          'turn off all on',
          'open all',
          'turn on everything',
        ]) {
          expect(
            parser.parse(phrase),
            const Unrecognized(),
            reason: 'Expected Unrecognized for "$phrase"',
          );
        }
      });
    });

    group('Security Mode intents', () {
      test('supports all enable synonyms for security and security mode', () {
        for (final phrase in [
          'open security',
          'turn on security',
          'switch on security',
          'enable security',
          'arm security',
          'open security mode',
          'turn on security mode',
          'switch on security mode',
          'enable security mode',
          'arm security mode',
        ]) {
          final result = parser.parse(phrase);
          expect(
            result,
            const SecurityModeIntent(enable: true),
            reason: 'Failed for "$phrase"',
          );
          expect(
            (result as SecurityModeIntent).displayLabel,
            'enabling security mode',
          );
        }
      });

      test('supports all disable synonyms for security and security mode', () {
        for (final phrase in [
          'close security',
          'turn off security',
          'switch off security',
          'disable security',
          'disarm security',
          'close security mode',
          'turn off security mode',
          'switch off security mode',
          'disable security mode',
          'disarm security mode',
        ]) {
          final result = parser.parse(phrase);
          expect(
            result,
            const SecurityModeIntent(enable: false),
            reason: 'Failed for "$phrase"',
          );
          expect(
            (result as SecurityModeIntent).displayLabel,
            'disabling security mode',
          );
        }
      });

      test('tolerates filler words, case, and punctuation for Security Mode', () {
        expect(
          parser.parse('Please, ARM the Security Mode!'),
          const SecurityModeIntent(enable: true),
        );
        expect(
          parser.parse('Hey app, could you disarm security please?'),
          const SecurityModeIntent(enable: false),
        );
      });

      test('keeps enable/arm/disable/disarm scoped strictly to Security Mode', () {
        for (final phrase in [
          'enable lamp',
          'arm plug',
          'disable light',
          'disarm socket',
          'enable outlet',
          'arm',
          'disarm',
          'enable',
          'disable',
        ]) {
          expect(
            parser.parse(phrase),
            const Unrecognized(),
            reason: 'Expected Unrecognized for "$phrase"',
          );
        }
      });

      test('rejects missing action, conflicting polarity, and multi-target security utterances', () {
        for (final phrase in [
          'security',
          'security mode',
          'enable and disable security',
          'arm and disarm security mode',
          'turn on and off security',
          'turn off and on security mode',
          'open and close security',
          'enable security and turn on lamp',
          'disarm security mode and close plug',
          'rearm security',
          'unarmed security',
        ]) {
          expect(
            parser.parse(phrase),
            const Unrecognized(),
            reason: 'Expected Unrecognized for "$phrase"',
          );
        }
      });
    });
  });
}
