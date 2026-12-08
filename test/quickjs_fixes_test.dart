import 'dart:ffi';
import 'dart:io';

import 'package:flutter_js/flutter_js.dart';
import 'package:flutter_test/flutter_test.dart';

// QuickJS (the Windows, Linux and Android runtime): a thrown value of any type is
// an error result, convertValue gives the value itself
void main() {
  late JavascriptRuntime runtime;

  setUpAll(() {
    // the plugin's build puts the library next to the app; a test loads it
    // from the package
    if (Platform.isWindows)
      DynamicLibrary.open('windows/shared/quickjs_c_bridge.dll');
  });

  setUp(() => runtime = getJavascriptRuntime(xhr: false));
  tearDown(() => runtime.dispose());

  test('a thrown string is an error result, not a crash', () {
    final result = runtime.evaluate('throw "boom"');
    expect(result.isError, isTrue);
    expect(result.stringResult, contains('boom'));
  });

  test('a thrown Error is an error result', () {
    final result = runtime.evaluate('throw new Error("bad")');
    expect(result.isError, isTrue);
    expect(result.stringResult, contains('bad'));
  });

  test('convertValue gives the evaluated value', () {
    expect(runtime.convertValue<int>(runtime.evaluate('6 * 7')), 42);
    expect(runtime.convertValue<String>(runtime.evaluate('"a" + "b"')), 'ab');
  });
}
