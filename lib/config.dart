/// 내 드라이브 점검 프로그램의 주소. scan/riscope-scan.js 를 구글 Apps Script 웹 앱으로 배포한 것입니다.
///
/// 이 주소를 열면 구글의 허용 화면을 지나 바로 점검하고 결과 파일을 내려 줍니다.
/// 비어 있으면 "내 드라이브로 해 보기"는 결과 파일을 고르는 창만 엽니다.
/// 빌드할 때 --dart-define=SCAN_URL=주소 로 바꿀 수 있습니다.
const scanWebAppUrl = String.fromEnvironment('SCAN_URL');
