import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// 숨긴 파일 선택 칸을 만들어 누르고, 고른 파일을 글자로 읽습니다.
/// 고르지 않고 닫으면 null 입니다. 외부 패키지 없이 브라우저 기능만 씁니다.
Future<String?> pickTextFile({String accept = '.json'}) {
  final done = Completer<String?>();
  final document = globalContext['document']! as JSObject;
  final input = document.callMethod<JSObject>(
    'createElement'.toJS,
    'input'.toJS,
  );
  input['type'] = 'file'.toJS;
  input['accept'] = accept.toJS;

  void finish(String? text) {
    if (!done.isCompleted) done.complete(text);
  }

  input['onchange'] = ((JSAny? _) {
    final files = input['files'] as JSObject?;
    final file = files?.callMethod<JSObject?>('item'.toJS, 0.toJS);
    if (file == null) return finish(null);
    file
        .callMethod<JSPromise<JSString>>('text'.toJS)
        .toDart
        .then((s) => finish(s.toDart), onError: (_) => finish(null));
  }).toJS;
  input['oncancel'] = ((JSAny? _) => finish(null)).toJS;
  input.callMethod<JSAny?>('click'.toJS);
  return done.future;
}
