import 'dart:async';
import 'dart:convert';

/// A [StreamTransformer] that buffers incoming string chunks, splits on '\n',
/// and strips any trailing carriage returns ('\r' / CRLF).
///
/// Designed to reliably handle serial UART packet fragmentation where chunks
/// may be split across multiple read buffers or multiple lines arrive in a single packet.
class LineSplitterTransformer extends StreamTransformerBase<String, String> {
  const LineSplitterTransformer();

  @override
  Stream<String> bind(Stream<String> stream) {
    return Stream<String>.eventTransformed(
      stream,
      (EventSink<String> sink) => _LineSplitterSink(sink),
    );
  }
}

class _LineSplitterSink implements EventSink<String> {
  final EventSink<String> _outputSink;
  final StringBuffer _buffer = StringBuffer();

  _LineSplitterSink(this._outputSink);

  @override
  void add(String chunk) {
    _buffer.write(chunk);
    final text = _buffer.toString();
    final parts = text.split('\n');

    if (parts.length > 1) {
      // All segments except the last one are complete lines
      for (var i = 0; i < parts.length - 1; i++) {
        var line = parts[i];
        if (line.endsWith('\r')) {
          line = line.substring(0, line.length - 1);
        }
        _outputSink.add(line);
      }
      _buffer.clear();
      _buffer.write(parts.last);
    }
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) {
    _outputSink.addError(error, stackTrace);
  }

  @override
  void close() {
    if (_buffer.isNotEmpty) {
      var remaining = _buffer.toString();
      if (remaining.endsWith('\r')) {
        remaining = remaining.substring(0, remaining.length - 1);
      }
      if (remaining.isNotEmpty) {
        _outputSink.add(remaining);
      }
      _buffer.clear();
    }
    _outputSink.close();
  }
}

/// A [StreamTransformer] that transforms raw byte chunks ([List<int>]) into sanitized lines,
/// decoding with UTF-8 (allowing malformed bytes) and splitting on newline boundaries.
class ByteLineSplitterTransformer extends StreamTransformerBase<List<int>, String> {
  const ByteLineSplitterTransformer();

  @override
  Stream<String> bind(Stream<List<int>> stream) {
    return stream
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitterTransformer());
  }
}

/// Extension methods for ergonomic pipeline transformations.
extension LineSplitterStreamExtension on Stream<String> {
  Stream<String> splitLines() => transform(const LineSplitterTransformer());
}

extension ByteLineSplitterStreamExtension on Stream<List<int>> {
  Stream<String> splitLinesFromBytes() =>
      transform(const ByteLineSplitterTransformer());
}
