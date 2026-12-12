import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// [html] 을 보이지 않는 틀(iframe)에 넣고 그 틀만 인쇄합니다.
///
/// 앱 화면은 캔버스에 그려져 그대로 인쇄하면 한 쪽에 잘린 그림만 나옵니다.
/// 그래서 리포트를 글자로 된 문서로 따로 만들어 인쇄합니다. 문서는 브라우저 밖으로 나가지 않습니다.
void printDocument(String html) {
  final document = globalContext['document'] as JSObject;
  final old = document.callMethod<JSAny?>(
    'getElementById'.toJS,
    'riscope-print'.toJS,
  );
  if (old != null) (old as JSObject).callMethod<JSAny?>('remove'.toJS);

  final frame = document.callMethod<JSAny?>(
    'createElement'.toJS,
    'iframe'.toJS,
  ) as JSObject;
  frame['id'] = 'riscope-print'.toJS;
  (frame['style'] as JSObject)['cssText'] = 'position:fixed;right:0;bottom:0;width:0;height:0;border:0;visibility:hidden'
      .toJS;
  frame['onload'] = (() {
    final window = frame['contentWindow'] as JSObject;
    final fonts = (window['document'] as JSObject)['fonts'] as JSObject;
    // 글꼴을 다 받은 뒤에 인쇄 창을 엽니다. 먼저 열면 기본 글꼴로 찍힙니다.
    (fonts['ready'] as JSPromise).toDart.whenComplete(() {
      window.callMethod<JSAny?>('focus'.toJS);
      window.callMethod<JSAny?>('print'.toJS);
    });
  }).toJS;
  frame['srcdoc'] = html.toJS;
  (document['body'] as JSObject).callMethod<JSAny?>('appendChild'.toJS, frame);
}
