// 리포트에 들어가는 값과 복사용 문구.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riscope/exposure.dart';
import 'package:riscope/models.dart';
import 'package:riscope/report.dart';

void main() {
  late OrgData data;

  setUpAll(() {
    final text = File('assets/data/org.json').readAsStringSync();
    data = OrgData.fromJson(jsonDecode(text) as Map<String, dynamic>);
  });

  test('회수 전: 회수한 권한이 없고 정리 후보가 남아 있다', () {
    final r = buildReport(data, data.account('a12'));
    expect(r.revokedGrants, isEmpty);
    expect(r.remainingCandidates.length, 6);
    expect(r.remainingHigh.map((x) => x.name), ['인수인계 문서']);
    expect(r.revokedTotal, 0);
  });

  test('전년도 위원장 계정: 정리 후보를 모두 회수한 뒤', () {
    final r = buildReport(
      data,
      data.account('a12'),
      revoked: cleanupCandidateIds(data),
      training: TrainingChoice.clicked,
    );
    expect(r.before.records, 2429);
    expect(r.after.records, 26);
    expect(r.revokedGrants.length, 6);
    expect(r.remainingCandidates, isEmpty);
    expect(r.remainingHigh, isEmpty);
    expect(r.revokedTotal, 16);
    expect(r.accountChanges.length, 12);
    expect(r.accountChanges.first.account.id, 'a04');

    final text = reportText(r);
    expect(text, contains('송태민(전년도 위원장) 계정이 탈취된다고 가정'));
    expect(text, contains('개인정보 레코드: 2,429건 → 26건 (-99%)'));
    expect(text, contains('훈련 메일 체험: 링크를 눌렀습니다'));
    expect(text, contains('회수했다고 가정한 권한 6건'));
    expect(text, contains('평균: 3,610건 → 1,231건 (-66%)'));
  });

  test('변화가 없으면 변화 없음으로 적는다', () {
    final text = reportText(buildReport(data, data.account('a01')));
    expect(text, contains('열 수 있는 자료: 22개 (변화 없음)'));
    expect(text, contains('훈련 메일 체험: 체험하지 않았습니다'));
  });
}
