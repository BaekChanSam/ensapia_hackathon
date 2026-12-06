// 노출 범위 계산 검산.
// 기대값은 tool/build_data.py 가 앱 코드와 별개로 계산해 출력한 숫자입니다.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riscope/exposure.dart';
import 'package:riscope/labels.dart';
import 'package:riscope/models.dart';

void main() {
  late OrgData data;

  setUpAll(() {
    final text = File('assets/data/org.json').readAsStringSync();
    data = OrgData.fromJson(jsonDecode(text) as Map<String, dynamic>);
  });

  ExposureSummary sum(String accountId, {Set<String> revoked = const {}}) =>
      summarize(
        data,
        computeExposure(data, data.account(accountId), revoked: revoked),
      );

  void expectSummary(
    ExposureSummary s,
    int resources,
    int pii,
    int records,
    int high,
  ) {
    expect(
      [s.resources, s.piiResources, s.records, s.high],
      [resources, pii, records, high],
    );
  }

  test('데이터 규모', () {
    expect(data.accounts.length, 12);
    expect(data.resources.length, 40);
    expect(data.grants.length, 69);
    expect(cleanupCandidateIds(data).length, 16);
  });

  test('등급 분포', () {
    final counts = <Grade, int>{};
    for (final r in data.resources) {
      counts.update(gradeFor(r.piiTypes), (v) => v + 1, ifAbsent: () => 1);
    }
    expect(counts[Grade.high], 8);
    expect(counts[Grade.medium], 21);
    expect(counts[Grade.low], 3);
    expect(counts[Grade.none], 8);
  });

  test('등급 규칙', () {
    expect(gradeFor([]), Grade.none);
    expect(gradeFor(['dept']), Grade.low);
    expect(gradeFor(['name']), Grade.low);
    expect(gradeFor(['photo']), Grade.medium);
    expect(gradeFor(['name', 'phone']), Grade.medium);
    expect(gradeFor(['name', 'phone', 'address']), Grade.high);
    expect(gradeFor(['name', 'account']), Grade.high);
    expect(gradeFor(['credential']), Grade.high);
    expect(gradeFor(['name', 'studentId', 'health']), Grade.high);
  });

  test('회수 전 노출 범위', () {
    expectSummary(sum('a01'), 22, 14, 3980, 4);
    expectSummary(sum('a04'), 19, 12, 4997, 2);
    expectSummary(sum('a08'), 20, 13, 2792, 4);
    expectSummary(sum('a11'), 4, 4, 2090, 0);
    expectSummary(sum('a12'), 15, 7, 2429, 1);
  });

  test('정리 후보를 모두 회수한 뒤', () {
    final revoked = cleanupCandidateIds(data);
    expectSummary(sum('a01', revoked: revoked), 20, 12, 1635, 4);
    expectSummary(sum('a04', revoked: revoked), 16, 9, 2342, 2);
    expectSummary(sum('a08', revoked: revoked), 17, 10, 315, 3);
    expectSummary(sum('a11', revoked: revoked), 1, 1, 15, 0);
    expectSummary(sum('a12', revoked: revoked), 10, 2, 26, 0);
  });

  test('권한 하나만 회수하면 그 경로만 닫힌다', () {
    // p09: 참가 신청자 명단을 전체 운영위원에게 연 권한.
    final g = data.grants.firstWhere(
      (g) => g.resource == 'r01' && g.grantee == 'g_all',
    );
    final before = computeExposure(data, data.account('a08'));
    final after = computeExposure(data, data.account('a08'), revoked: {g.id});
    expect(before.canOpen('r01'), isTrue);
    expect(after.canOpen('r01'), isFalse);
    expect(before.resourceCount - after.resourceCount, 1);
    // 홍보팀장은 개인 편집 권한이 따로 있어 여전히 열 수 있다.
    expect(
      computeExposure(
        data,
        data.account('a05'),
        revoked: {g.id},
      ).canOpen('r01'),
      isTrue,
    );
  });

  test('숫자 표기', () {
    expect(formatNumber(0), '0');
    expect(formatNumber(999), '999');
    expect(formatNumber(1240), '1,240');
    expect(formatNumber(1234567), '1,234,567');
    expect(reductionText(100, 100), isNull);
    expect(reductionText(2090, 15), '-99%');
  });
}
