import 'dart:ffi';
import 'dart:io';

import 'package:flutter_js/flutter_js.dart';
import 'package:flutter_test/flutter_test.dart';

// answers a promise the way JavaScriptCore does: "[object Promise]", its state
// asked with evaluate; the promise stays pending
class _PendingPromiseRuntime extends FlutterJsPlatformEmpty {
  int calls = 0;

  @override
  JsEvalResult evaluate(String code, {String? sourceUrl}) {
    calls++;
    return JsEvalResult('true', nullptr);
  }

  @override
  JsEvalResult callFunction(Pointer<NativeType> fn, Pointer<NativeType> obj) =>
      JsEvalResult('0', nullptr);

  @override
  int executePendingJob() {
    calls++;
    return 0;
  }

  @override
  void dispose() => disposed = true;
}

// A widget test fails when a timer is still pending at its end: a promise that
// never ends must not keep its polling alive once the runtime is disposed.
void main() {
  const pollInterval = Duration(milliseconds: 20);

  setUpAll(() {
    // the plugin's build puts the library next to the app; a test loads it
    // from the package
    if (Platform.isWindows)
      DynamicLibrary.open('windows/shared/quickjs_c_bridge.dll');
  });

  testWidgets('disposed with a promise pending: no timer left', (tester) async {
    final runtime = getJavascriptRuntime(xhr: false);
    var ended = false;
    runtime
        .handlePromise(runtime.evaluate('new Promise(() => {})'))
        .then((_) => ended = true);
    await tester.pump(pollInterval);
    runtime.dispose();
    await tester.pump(pollInterval);
    expect(ended, isFalse);
  });

  testWidgets('a promise that ends later is still answered', (tester) async {
    final runtime = getJavascriptRuntime(xhr: false);
    String? answer;
    runtime
        .handlePromise(runtime.evaluate(
            'var end; new Promise((resolve) => { end = resolve; })'))
        .then((r) => answer = r.stringResult);
    await tester.pump(pollInterval);
    expect(answer, isNull);
    runtime.evaluate('end("done")');
    await tester.pump(pollInterval);
    // JavaScriptCore answers with JSON text, in quotes
    expect(answer, anyOf('done', '"done"'));
    await tester.pump(pollInterval);
    runtime.dispose();
  });

  // a wait of minutes, ended by its answer or by the dispose
  for (final answered in [true, false])
    testWidgets(
        'a promise pending for long, ${answered ? 'answered' : 'disposed'}: no error',
        (tester) async {
      final runtime = getJavascriptRuntime(xhr: false);
      String? answer;
      runtime
          .handlePromise(runtime.evaluate(
              'var end; new Promise((resolve) => { end = resolve; })'))
          .then((r) => answer = r.stringResult);
      for (var i = 0; i < 20000; i++) await tester.pump(pollInterval);
      if (answered)
        runtime.evaluate('end("done")');
      else
        runtime.dispose();
      await tester.pump(pollInterval);
      await tester.pump(pollInterval);
      expect(tester.takeException(), isNull);
      expect(answer, answered ? anyOf('done', '"done"') : isNull);
      if (answered) runtime.dispose();
    });

  testWidgets('a rejected promise: its polling ends', (tester) async {
    final runtime = getJavascriptRuntime(xhr: false);
    Object? error;
    runtime
        .handlePromise(runtime.evaluate(
            'var fail; new Promise((_, reject) => { fail = reject; })'))
        .then<void>((_) {}, onError: (Object e) {
      error = e;
    });
    await tester.pump(pollInterval);
    runtime.evaluate('fail("no")');
    await tester.pump(pollInterval);
    await tester.pump(pollInterval);
    // not disposed: a timer still pending fails the test
    expect(error, isNotNull);
  });

  testWidgets('JavaScriptCore style promise: the disposed engine is not used',
      (tester) async {
    final runtime = _PendingPromiseRuntime();
    runtime.handlePromise(JsEvalResult('[object Promise]', nullptr));
    final before = runtime.calls;
    await tester.pump(pollInterval);
    expect(runtime.calls, greaterThan(before), reason: 'polled while open');
    runtime.dispose();
    final atDispose = runtime.calls;
    await tester.pump(pollInterval);
    expect(runtime.calls, atDispose);
  });
}
