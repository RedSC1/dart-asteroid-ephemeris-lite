import 'dart:convert';
import 'dart:typed_data';

const _weights = [2.5, 0.5, 1.0, 1.0, 1.0, 0.8];

/// Rebuild the original little-endian record layout once per referenced body.
ByteData decodeTable({
  required bool stable,
  required double step,
  required int records,
  required String widths,
  required String payload,
}) {
  final input = base64Decode(payload);
  final header = stable ? 272 : 2;
  final record = header + (stable ? 390 * 6 : 24) * 4;
  final data = ByteData(records * record);
  var cursor = 0, field = 0, word = 0, available = 0;

  // Avoid shifts wider than 32 bits on Dart Web, even across byte boundaries.
  int readSmall(int bits) {
    while (available < bits) {
      word |= input[cursor++] << available;
      available += 8;
    }
    final value = word & ((1 << bits) - 1);
    word >>>= bits;
    available -= bits;
    return value;
  }

  int read(int bits) => bits <= 24
      ? readSmall(bits)
      : readSmall(16) + readSmall(bits - 16) * 65536;

  for (var base = 0; base < data.lengthInBytes; base += record) {
    for (var i = 0; i < header; i++) {
      data.setUint8(base + i, readSmall(8));
    }
    for (var i = header; i < record; i += 4) {
      final bits = widths.codeUnitAt(field++) - 65;
      if (bits == 0) continue;
      if (bits == 31) {
        data.setUint32(base + i, read(32), Endian.little);
        continue;
      }
      final encoded = read(bits);
      final high = 1 << (bits - 1);
      final magnitude = high + (encoded & (high - 1));
      final index = (i - header) ~/ 4;
      // The first six rows of orbital elements use finer secular steps.
      final unit = stable
          ? step * _weights[index % 6] * (index < 36 ? 0.25 : 1.0)
          : step;
      final signed = encoded & high == 0 ? magnitude : -magnitude;
      data.setFloat32(base + i, signed * unit, Endian.little);
    }
  }
  if (cursor != input.length || field != widths.length || word != 0) {
    throw const FormatException('Invalid compact asteroid table');
  }
  return data;
}
