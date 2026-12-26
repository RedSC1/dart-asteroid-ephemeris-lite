Regenerate from the matching JS Lite workspace (run `npm ci` there first):

```sh
JS_ROOT=../taiyin-lite-compact
python3 tool/port_js_data.py "$JS_ROOT/packages/asteroids" lib/src/generated/asteroid_data.dart
python3 tool/port_js_data.py "$JS_ROOT/packages/asteroids" lib/src/generated/asteroid_data.dart --check
node tool/generate_js_positions.mjs "$JS_ROOT"
node tool/generate_js_positions.mjs "$JS_ROOT" --check
dart test
dart test -p node test/compact_test.dart
```

Use a JS checkout containing src/generated/*.js. The importer preserves the
packed bitstream and quantization scales. The decoder fingerprint is computed
over the JS decoder's little-endian bytes, not the generated Dart text.
The position fixture uses the public JS heliocentric and geocentric functions
for all nine bodies at seven TT dates. The generator rejects a mismatched core
or an Earth model resolved outside the supplied workspace.
