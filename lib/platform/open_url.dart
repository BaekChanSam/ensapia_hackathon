/// 주소를 새 탭으로 엽니다. 웹이 아닌 곳(테스트)에서는 아무 일도 하지 않습니다.
library;

export 'open_url_stub.dart' if (dart.library.js_interop) 'open_url_web.dart';
