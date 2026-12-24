Regenerate from the compact JS asteroid package (c3cef47 or compatible):

```sh
python3 tool/port_js_data.py ../taiyin-lite/packages/asteroids lib/src/generated/asteroid_data.dart
python3 tool/port_js_data.py ../taiyin-lite/packages/asteroids lib/src/generated/asteroid_data.dart --check
dart test
dart test -p node test/compact_test.dart
```

Use a JS checkout containing src/generated/*.js. The importer preserves the
packed bitstream and quantization scales. The decoder fingerprint is computed
over the JS decoder's little-endian bytes, not the generated Dart text.
The public position fixture combines the compact JS heliocentric vectors with
the original JS v1.2.0 Earth model used for the Dart comparison.
