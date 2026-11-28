import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/transport/line_splitter_transformer.dart';

void main() {
  group('LineSplitterTransformer', () {
    test('emits single complete line terminated by LF', () async {
      final input = Stream.fromIterable(['TEMP:25.5\n']);
      final output = await input.transform(const LineSplitterTransformer()).toList();

      expect(output, equals(['TEMP:25.5']));
    });

    test('strips trailing CR from CRLF terminated lines', () async {
      final input = Stream.fromIterable(['DOOR:OPEN\r\n', 'ALARM:1\r\n']);
      final output = await input.transform(const LineSplitterTransformer()).toList();

      expect(output, equals(['DOOR:OPEN', 'ALARM:1']));
    });

    test('accumulates fragmented chunks across multiple stream ticks', () async {
      final input = Stream.fromIterable(['TE', 'MP:25.', '5\r\n']);
      final output = await input.transform(const LineSplitterTransformer()).toList();

      expect(output, equals(['TEMP:25.5']));
    });

    test('splits multiple lines delivered within a single buffer chunk', () async {
      final input = Stream.fromIterable([
        'LAMP:1\nPLUG:0\r\nDOOR:OPEN\nLIMIT:30\r\n',
      ]);
      final output = await input.transform(const LineSplitterTransformer()).toList();

      expect(output, equals(['LAMP:1', 'PLUG:0', 'DOOR:OPEN', 'LIMIT:30']));
    });

    test('handles inter-chunk fragmentation with multiple lines', () async {
      final input = Stream.fromIterable([
        'LAMP:1\nPLUG',
        ':0\r\nDOOR:CL',
        'OSED\nTEMP:2',
        '8.4\r\n',
      ]);
      final output = await input.transform(const LineSplitterTransformer()).toList();

      expect(output, equals(['LAMP:1', 'PLUG:0', 'DOOR:CLOSED', 'TEMP:28.4']));
    });

    test('emits remaining buffer on stream close without final newline', () async {
      final input = Stream.fromIterable(['LAST_LINE_WITHOUT_NEWLINE']);
      final output = await input.transform(const LineSplitterTransformer()).toList();

      expect(output, equals(['LAST_LINE_WITHOUT_NEWLINE']));
    });

    test('emits remaining buffer on stream close stripping trailing CR', () async {
      final input = Stream.fromIterable(['LAST_LINE_WITH_CR\r']);
      final output = await input.transform(const LineSplitterTransformer()).toList();

      expect(output, equals(['LAST_LINE_WITH_CR']));
    });

    test('handles empty chunks and empty lines gracefully', () async {
      final input = Stream.fromIterable(['', 'TEMP:20.0\n', '', '\n']);
      final output = await input.transform(const LineSplitterTransformer()).toList();

      expect(output, equals(['TEMP:20.0', '']));
    });

    test('works with StreamExtension helper method', () async {
      final input = Stream.fromIterable(['ACK:LAMP:1\r\n']);
      final output = await input.splitLines().toList();

      expect(output, equals(['ACK:LAMP:1']));
    });
  });

  group('ByteLineSplitterTransformer', () {
    test('decodes byte chunks into sanitized lines', () async {
      final bytesList = [
        [84, 69, 77, 80, 58], // "TEMP:"
        [50, 53, 46, 53, 13, 10], // "25.5\r\n"
      ];
      final input = Stream.fromIterable(bytesList);
      final output =
          await input.transform(const ByteLineSplitterTransformer()).toList();

      expect(output, equals(['TEMP:25.5']));
    });

    test('works with ByteStreamExtension helper method', () async {
      final bytesList = [
        [65, 67, 75, 58, 80, 76, 85, 71, 58, 49, 10], // "ACK:PLUG:1\n"
      ];
      final input = Stream.fromIterable(bytesList);
      final output = await input.splitLinesFromBytes().toList();

      expect(output, equals(['ACK:PLUG:1']));
    });
  });
}
