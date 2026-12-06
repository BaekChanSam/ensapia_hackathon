/// 화면에 쓰는 한국어 이름과 숫자 표기.
library;

import 'exposure.dart';

const piiLabels = <String, String>{
  'name': '이름',
  'phone': '연락처',
  'email': '이메일',
  'studentId': '학번',
  'dept': '학과',
  'address': '주소',
  'birth': '생년월일',
  'rrn': '주민등록번호',
  'account': '계좌번호',
  'health': '건강 정보',
  'photo': '얼굴 사진·영상',
  'signature': '서명',
  'credential': '계정 비밀번호',
  'snsId': 'SNS 계정',
  'plate': '차량번호',
  'license': '자격증 번호',
  'family': '가정 형편',
  'counsel': '상담 기록',
  'belief': '종교·신념',
};

/// 유출됐을 때 특히 위험해 따로 강조하는 종류.
const criticalPii = {
  'rrn',
  'health',
  'credential',
  'account',
  'address',
  'family',
  'counsel',
  'belief',
};

String piiLabel(String code) => piiLabels[code] ?? code;

const kindLabels = <String, String>{
  'sheet': '스프레드시트',
  'form': '설문 응답',
  'doc': '문서',
  'folder': '폴더',
  'image': '이미지',
  'video': '영상',
  'scan': '스캔 문서',
};

String kindLabel(String kind) => kindLabels[kind] ?? kind;

String gradeLabel(Grade g) => switch (g) {
  Grade.high => '높음',
  Grade.medium => '중간',
  Grade.low => '낮음',
  Grade.none => '없음',
};

/// 1234567 -> "1,234,567"
String formatNumber(int n) {
  final s = n.abs().toString();
  final buf = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return buf.toString();
}

/// 줄어든 비율을 "-59%" 꼴로 돌려줍니다. 변화가 없으면 null.
String? reductionText(int before, int after) {
  if (before == 0 || before == after) return null;
  final pct = ((before - after) * 100 / before).round();
  return pct > 0 ? '-$pct%' : '+${-pct}%';
}
