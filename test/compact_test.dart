import 'package:asteroid_ephemeris_lite/src/generated/asteroid_data.dart';
import 'package:test/test.dart';

void main() {
  test(
    'decoded bytes match JS c3cef47 including unaligned Float32 escapes',
    () {
      for (final (data, expected) in [
        (ceresData, 1525094312),
        (pallasData, 1561156586),
        (junoData, 3109862169),
        (vestaData, 2543919702),
        (erosData, 3677732622),
        (lilith1181Data, 3233486092),
        (chironData, 4122686518),
        (pholusData, 2114587830),
        (nessusData, 4130632595),
      ]) {
        var checksum = 0;
        for (final byte in data.buffer.asUint8List()) {
          checksum = (checksum * 31 + byte) & 0xffffffff;
        }
        expect(checksum, expected);
      }
    },
  );
}
