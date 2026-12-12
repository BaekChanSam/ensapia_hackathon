// 리포트에 들어가는 값과 복사용 문구.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riscope/exposure.dart';
import 'package:riscope/models.dart';
import 'package:riscope/report.dart';
import 'package:riscope/scan_import.dart';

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
  });

  group('리포트에 적는 글', () {
    test('같은 종류의 자료는 묶어서 이유와 할 일을 한 번만 적는다', () {
      final g = buildGuide(buildReport(data, data.account('a01')));
      expect(g.title, '김하늘 계정 점검 결과');
      final titles = [for (final x in g.groups) x.kind.title];
      // 묶음은 위험한 순서이고 겹치지 않는다.
      expect(titles.toSet().length, titles.length);
      expect(titles.first, '비밀번호가 적힌 자료');
      expect(g.piiCount + g.plain.length, 22);
      final text = reportText(buildReport(data, data.account('a01')));
      for (final k in g.groups) {
        expect(k.kind.why.allMatches(text).length, 1);
      }
      expect(text, isNot(contains('훈련 메일')));
      expect(text, isNot(contains('기준일')));
    });

    test('연락처가 없는 자료를 연락처 명단이라고 하지 않는다', () {
      expect(riskKindOf([]), isNull);
      expect(riskKindOf(['name', 'phone'])!.title, '연락처가 든 명단');
      expect(riskKindOf(['name'])!.title, '이름이나 소속 정도만 든 자료');
      expect(riskKindOf(['dept'])!.title, '이름이나 소속 정도만 든 자료');
      expect(riskKindOf(['name', 'studentId', 'dept'])!.kinds, isEmpty);
      expect(riskKindOf(['name', 'rrn'])!.advice, contains('주민등록번호 열을 지우세요'));
      // 비밀번호가 함께 있으면 그쪽으로 묶는다.
      expect(riskKindOf(['rrn', 'credential'])!.title, '비밀번호가 적힌 자료');
      expect(riskKindOf(['counsel'])!.advice, contains('담당자만'));
    });

    test('복사용 글에 끊을 자료와 방법이 들어간다', () {
      final r = buildReport(data, data.account('a12'));
      final text = reportText(r);
      expect(text, contains('[송태민 계정 점검 결과]'));
      expect(text, contains('개인정보 2,429건을 볼 수 있습니다.'));
      expect(text, contains('26건으로 줄어듭니다.'));
      expect(text, contains('■ 공유를 끊어야 하는 자료'));
      expect('- 끊는 방법: '.allMatches(text).length, r.toCut.length);
      expect(text, contains('2단계 인증'));
    });
  });

  group('PDF 로 저장하는 문서', () {
    test('무엇이 열리는지, 왜 위험한지, 무엇을 할지를 적는다', () {
      final r = buildReport(data, data.account('a12'));
      final html = reportHtml(r, made: DateTime(2026, 12, 5));
      expect(html, startsWith('<!doctype html>'));
      // 쪽 번호와 날짜는 쪽 여백 상자에 적는다. 그러면 브라우저의 머리글·바닥글이 찍히지 않는다.
      expect(
        html,
        contains('@bottom-right{content:counter(page) " / " counter(pages)'),
      );
      expect(html, contains('@bottom-left{content:"2026-12-05"'));
      expect('class="ph"'.allMatches(html).length, 1);
      // 조직 이름, 기준일, 훈련 메일 줄은 적지 않는다.
      expect(html, isNot(contains('기준일')));
      expect(html, isNot(contains('훈련 메일')));

      expect(html, contains('송태민 계정 점검 결과'));
      expect(html, contains('이 계정이 해킹되거나 비밀번호가 남에게 넘어가면'));
      expect(html, contains('개인정보 2,429건을 볼 수 있습니다.'));
      expect(html, contains('계정은 여러 방법으로 넘어갈 수 있습니다.'));
      expect(html, contains('26건으로 줄어듭니다.'));
      expect(html, contains('<dt>왜 위험한가</dt>'));
      expect(html, contains('<dt>이렇게 하세요</dt>'));
      expect(html, contains('공유를 끊어야 하는 자료'));
      expect(
        'class="todo"'.allMatches(html).length,
        r.toCut.map((g) => g.resource).toSet().length,
      );
      expect('<dt>끊는 방법</dt>'.allMatches(html).length, r.toCut.length);
      expect(html, contains('2단계 인증'));
      expect(html, contains('모두 꾸며 낸 예시입니다.'));
    });

    test('화면에서 끈 권한도 실제로 끊을 일로 적는다', () {
      final all = cleanupCandidateIds(data);
      final before = buildReport(data, data.account('a12'));
      final after = buildReport(data, data.account('a12'), revoked: all);
      expect(after.toCut.map((g) => g.id), before.toCut.map((g) => g.id));
      expect(after.afterAll.records, before.afterAll.records);
      expect(before.afterAll.records, 26);
    });

    test('이름에 든 꺾쇠와 따옴표는 글자로 적는다', () {
      final j = jsonDecode(
        File('assets/data/org.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      ((j['resources'] as List).first as Map)['name'] =
          '<script>alert("x")</script>';
      ((j['accounts'] as List).first as Map)['name'] = '<b>굵게</b>';
      final odd = OrgData.fromJson(j);
      final html = reportHtml(buildReport(odd, odd.accounts.first));
      expect(html, isNot(contains('<script>')));
      expect(html, isNot(contains('<b>굵게</b>')));
      expect(html, contains('&lt;b&gt;굵게&lt;&#47;b&gt;'));
      expect(html, contains('&lt;script&gt;'));
    });

    test('드라이브 스캔이면 누르는 순서와 읽은 범위를 적는다', () {
      final text = File('test/fixtures/scan_sample.json').readAsStringSync();
      final scan = readScanText(text);
      final d = scan.data;
      final anyone = d.grants.firstWhere(
        (g) => g.isGroup && g.grantee == anyoneGroupId && g.isCleanupCandidate,
      );
      expect(howToCut(d, anyone), contains("'일반 액세스'를 '제한됨'으로"));
      final person = d.grants.firstWhere((g) => !g.isGroup && !g.fixed);
      expect(howToCut(d, person), contains("'액세스 권한 삭제'"));
      final inherited = d.grants.where((g) => g.reason.contains('공유에서 내려옴'));
      if (inherited.isNotEmpty) {
        expect(howToCut(d, inherited.first), contains('그 폴더를 열고'));
      }

      final account = d.accounts.firstWhere(
        (a) => buildReport(d, a).toCut.isNotEmpty,
      );
      final html = reportHtml(buildReport(d, account), scan: scan.report);
      expect(html, contains('칸 안의 내용은 저장하지 않았습니다.'));
      expect(html, isNot(contains('꾸며 낸 예시')));
      expect(html, contains('https:&#47;&#47;'));
    });
  });
}
