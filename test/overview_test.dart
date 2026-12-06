// 조직 전체 요약과 정리 우선순위 검산.
// 기대값은 tool/build_data.py 가 앱 코드와 별개로 계산해 출력한 숫자입니다.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riscope/exposure.dart';
import 'package:riscope/models.dart';

void main() {
  late OrgData data;

  setUpAll(() {
    final text = File('assets/data/org.json').readAsStringSync();
    data = OrgData.fromJson(jsonDecode(text) as Map<String, dynamic>);
  });

  test('조직 전체 요약: 회수 전', () {
    final s = summarizeOrg(data);
    expect(s.averageRecords, 3610);
    expect(s.maxRecords, 4997);
    expect(s.maxAccount.id, 'a04');
    expect(s.accountsReachingHigh, 11);
  });

  test('조직 전체 요약: 정리 후보를 모두 회수한 뒤', () {
    final s = summarizeOrg(data, revoked: cleanupCandidateIds(data));
    expect(s.averageRecords, 1231);
    expect(s.maxRecords, 2383);
    expect(s.maxAccount.id, 'a10');
    expect(s.accountsReachingHigh, 10);
  });

  test('정리 우선순위: 순서와 효과', () {
    final ranked = rankCleanup(data);
    expect(ranked.length, 16);
    // (권한 id, 닫히는 계정 수, 다른 경로로 계속 열리는 계정 수, 레코드 수)
    const expected = [
      ('p09', 10, 1, 1240),
      ('p10', 10, 1, 1105),
      ('p51', 1, 0, 1240),
      ('p50', 1, 0, 820),
      ('p69', 1, 0, 310),
      ('p60', 1, 0, 132),
      ('p61', 1, 0, 132),
      ('p56', 1, 0, 41),
      ('p62', 1, 0, 30),
      ('p68', 1, 0, 23),
      ('p49', 1, 0, 15),
      ('p55', 1, 0, 9),
      ('p53', 1, 0, 8),
      ('p64', 1, 0, 3),
      ('p63', 0, 1, 1240),
      ('p52', 0, 1, 1105),
    ];
    for (var i = 0; i < expected.length; i++) {
      final (id, closed, still, records) = expected[i];
      final got = ranked[i];
      expect(
        (
          got.grant.id,
          got.closedFor.length,
          got.stillOpenFor.length,
          got.records,
        ),
        (id, closed, still, records),
        reason: '${i + 1}번째',
      );
    }
  });

  test('다른 경로가 남으면 닫히지 않고, 그 경로를 먼저 회수하면 닫힌다', () {
    // p63: 홍보팀장(a05)에게 준 참가 신청자 명단 편집 권한.
    final p63 = data.grants.firstWhere((g) => g.id == 'p63');
    expect(impactOf(data, p63).closedFor, isEmpty);
    // 전체 운영위원 그룹 권한(p09)을 먼저 회수하면 p63 이 마지막 경로가 된다.
    final after = impactOf(data, p63, revoked: {'p09'});
    expect(after.closedFor.map((a) => a.id), ['a05']);
    expect(after.stillOpenFor, isEmpty);
  });

  test('회수한 권한은 우선순위 목록에서 빠진다', () {
    final ranked = rankCleanup(data, revoked: {'p09', 'p51'});
    expect(ranked.length, 14);
    expect(ranked.any((i) => i.grant.id == 'p09'), isFalse);
    // p09 가 빠지면 p63 이 참가 신청자 명단의 마지막 경로가 되어 효과가 생긴다.
    final p63 = ranked.firstWhere((i) => i.grant.id == 'p63');
    expect(p63.closedFor.length, 1);
  });
}
