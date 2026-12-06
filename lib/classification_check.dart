/// 사전 분류 결과 교차 확인.
///
/// 개인정보 종류는 Claude가 열 이름을 보고 미리 분류해 org.json 에 저장해 두었습니다.
/// 이 파일은 그 결과를 단순한 키워드 규칙으로 한 번 더 확인합니다.
/// 둘이 다르면 화면에 "사람 검토 필요"로 표시해, 분류 결과를 그대로 믿지 않게 합니다.
library;

import 'models.dart';

/// 열 이름에 이 낱말이 있으면 해당 개인정보 종류로 봅니다.
const keywordRules = <String, String>{
  '주민등록번호': 'rrn',
  '생년월일': 'birth',
  '계좌': 'account',
  '주소': 'address',
  '비밀번호': 'credential',
  '알레르기': 'health',
  '증상': 'health',
  '건강': 'health',
  '이름': 'name',
  '학번': 'studentId',
  '학과': 'dept',
  '연락처': 'phone',
  '전화': 'phone',
  '이메일': 'email',
  '서명': 'signature',
  '얼굴': 'photo',
  '사진': 'photo',
  '영상': 'photo',
  '인스타그램': 'snsId',
  '차량번호': 'plate',
  '자격증': 'license',
};

/// 열 이름만 보고 키워드 규칙으로 찾은 개인정보 종류.
Set<String> expectedPiiFromColumns(List<String> columns) => {
  for (final c in columns)
    for (final e in keywordRules.entries)
      if (c.contains(e.key)) e.value,
};

class ClassificationCheck {
  const ClassificationCheck({
    required this.resource,
    required this.missing,
    required this.extra,
  });

  final Resource resource;

  /// 키워드 규칙은 찾았는데 사전 분류에는 없는 종류.
  final Set<String> missing;

  /// 사전 분류에는 있는데 키워드 규칙은 찾지 못한 종류.
  final Set<String> extra;

  bool get matches => missing.isEmpty && extra.isEmpty;
}

ClassificationCheck checkClassification(Resource r) {
  final expected = expectedPiiFromColumns(r.columns);
  final classified = r.piiTypes.toSet();
  return ClassificationCheck(
    resource: r,
    missing: expected.difference(classified),
    extra: classified.difference(expected),
  );
}

/// 교차 확인이 일치한 자료 수.
int matchedCount(OrgData data) =>
    data.resources.where((r) => checkClassification(r).matches).length;
