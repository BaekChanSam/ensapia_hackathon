/// HTML 문서를 브라우저의 인쇄 창으로 보냅니다. 거기서 "PDF로 저장"을 고르면 파일이 됩니다.
/// 웹이 아닌 곳(테스트)에서는 아무 일도 하지 않습니다.
library;

export 'print_doc_stub.dart' if (dart.library.js_interop) 'print_doc_web.dart';
