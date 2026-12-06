import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// [url] 을 새 탭으로 엽니다. 연 쪽 창을 건드릴 수 없게 noopener 를 붙입니다.
void openUrl(String url) {
  globalContext.callMethod<JSAny?>(
    'open'.toJS,
    url.toJS,
    '_blank'.toJS,
    'noopener,noreferrer'.toJS,
  );
}
