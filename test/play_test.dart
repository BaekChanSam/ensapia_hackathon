// 직접 해 보는 체험의 규칙 확인.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riscope/attack_path.dart';
import 'package:riscope/models.dart';
import 'package:riscope/play.dart';
import 'package:riscope/scan_import.dart';

void main() {
  late OrgData data;

  setUpAll(() {
    final text = File('assets/data/org.json').readAsStringSync();
    data = OrgData.fromJson(jsonDecode(text) as Map<String, dynamic>);
  });

  group('사고 고르기', () {
    test('가상 조직의 사고는 서로 다른 계정이고, 넘어가는 길이 있는 사고가 들어 있다', () {
      final list = scenariosFor(data);
      expect(list.map((s) => s.kind), ['stale', 'phishing', 'vendor']);
      expect({for (final s in list) s.account.id}.length, 3);
      // 전년도 위원장, 노출이 가장 큰 조직 안 계정, 외주 업체
      expect(list.map((s) => s.account.id), ['a12', 'a04', 'a11']);
      expect(computeSpread(data, list.first.account).takenOver, isNotEmpty);
    });

    test('드라이브 스캔: 공유 링크 사고가 맨 앞에 나온다', () {
      final scan = importScan(
        jsonDecode(File('assets/data/scan_example.json').readAsStringSync())
            as Map<String, dynamic>,
      ).data;
      final list = scenariosFor(scan);
      expect(list.first.kind, 'link');
      expect(list.first.account.id, anyoneAccountId);
      expect(list.map((s) => s.kind), containsAll(['phishing', 'vendor']));
    });
  });

  group('공격', () {
    test('손에 있는 계정으로 열 수 있는 자료만 열린다', () {
      final run = AttackRun(data, data.account('a12'));
      expect(run.openable.length, 15);
      expect(run.open('r05'), isFalse); // 위원장만 여는 보험 명단
      expect(run.open('r38'), isTrue);
      expect(run.open('r38'), isFalse); // 이미 연 자료
      expect(run.loot.resources, 1);
    });

    test('비밀번호가 적힌 자료를 열어야 그 계정으로 넘어갈 수 있다', () {
      final run = AttackRun(data, data.account('a12'));
      expect(run.login('a01'), isFalse);
      run.open('r38');
      expect(run.pendingLogins.single.$2.id, 'a01');
      expect(run.login('a01'), isTrue);
      expect(run.identities.map((a) => a.id), ['a12', 'a01']);
      expect(run.pendingLogins, isEmpty);
      // 넘어간 뒤에는 위원장만 열던 자료가 열린다
      expect(run.open('r05'), isTrue);
    });

    test('끝까지 진행하면 번지는 범위 계산과 같은 결과가 된다', () {
      for (final a in data.accounts) {
        final run = AttackRun(data, a)..playOut();
        final spread = computeSpread(data, a);
        expect(run.opened.toSet(), spread.resourceIds, reason: a.id);
        expect(run.loot.records, summarizeSpread(data, spread).records);
        expect(run.finished, isTrue);
      }
    });
  });

  group('막아 보기', () {
    test('전임자 계정: 높음 자료 4개가 목표이고 정답은 1건, 고를 수 있는 권한에 정답이 들어 있다', () {
      final a12 = data.account('a12');
      final goal = defenseGoalFor(data, a12);
      expect(goal.highOnly, isTrue);
      expect(goal.targets.length, 4);
      expect(goal.best.grants.map((g) => g.id), ['p53']);
      expect(goal.budget, 2);
      expect(goal.choices.map((g) => g.id), contains('p53'));
      expect(goal.choices.length, greaterThan(goal.budget));
    });

    test('정답대로 끊으면 막히고, 엉뚱한 권한을 끊으면 뚫린다', () {
      final a12 = data.account('a12');
      final goal = defenseGoalFor(data, a12);
      expect(replay(data, a12, goal, {'p53'}).held, isTrue);
      final wrong = goal.choices.firstWhere((g) => g.id != 'p53').id;
      final r = replay(data, a12, goal, {wrong});
      expect(r.held, isFalse);
      expect(r.leaked, isNotEmpty);
    });

    test('높음 자료에 닿지 않는 계정은 개인정보 자료 전체가 목표다', () {
      final goal = defenseGoalFor(data, data.account('a11'));
      expect(goal.highOnly, isFalse);
      expect(goal.targets.length, 4);
      expect(goal.best.possible, isTrue);
      final ids = {for (final g in goal.best.grants) g.id};
      expect(replay(data, data.account('a11'), goal, ids).held, isTrue);
    });

    test('모든 사고에서 정답이 고를 수 있는 권한 안에 있고, 그대로 끊으면 막힌다', () {
      for (final s in scenariosFor(data)) {
        final goal = defenseGoalFor(data, s.account);
        final ids = {for (final g in goal.best.grants) g.id};
        expect({for (final g in goal.choices) g.id}, containsAll(ids));
        expect(
          replay(data, s.account, goal, ids).held,
          isTrue,
          reason: s.title,
        );
      }
    });

    test('가상 조직의 사고에는 막을 수 없어 목표에서 빠지는 자료가 없다', () {
      for (final s in scenariosFor(data)) {
        final goal = defenseGoalFor(data, s.account);
        expect([goal.defensible, goal.locked], [true, 0], reason: s.title);
      }
    });
  });

  group('드라이브 스캔의 사고', () {
    Map<String, dynamic> file(
      String id,
      List<Map<String, dynamic>> permissions,
    ) => {
      'id': id,
      'name': '명단 $id',
      'kind': 'sheet',
      'owner': permissions.first['email'],
      'created': '2024-03-01T09:00:00Z',
      'modified': '2026-12-01T00:00:00Z',
      'parent': null,
      'sharingVisible': true,
      'permissions': permissions,
      'tables': [
        {
          'title': 't',
          'columns': ['이름', '주민등록번호'],
          'records': 100,
        },
      ],
    };
    Map<String, dynamic> perm(String role, String email) => {
      'id': email,
      'type': 'user',
      'role': role,
      'email': email,
    };
    OrgData scan(List<Map<String, dynamic>> files) => importScan({
      'format': 'riscope-scan',
      'version': 2,
      'scannedAt': '2026-12-06T06:00:00.000Z',
      'scanner': {'email': 'me@org.kr', 'name': '나', 'domain': 'org.kr'},
      'complete': true,
      'notes': <String>[],
      'files': files,
      'since': null,
    }).data;

    test('소유자 계정이 털린 사고는 권한으로 막을 수 없다고 알린다', () {
      final d = scan([
        file('a', [perm('owner', 'me@org.kr'), perm('writer', 'kim@org.kr')]),
        file('b', [perm('owner', 'me@org.kr')]),
      ]);
      final goal = defenseGoalFor(d, d.account('me@org.kr'));
      expect(goal.defensible, isFalse);
      expect(goal.locked, 2);
      expect(goal.targets, isEmpty);
      expect(goal.best.grants, isEmpty);
    });

    test('소유한 자료는 목표에서 빼고, 공유받은 자료만 지키게 한다', () {
      final d = scan([
        file('mine', [perm('owner', 'kim@org.kr')]),
        file('shared', [
          perm('owner', 'me@org.kr'),
          perm('writer', 'kim@org.kr'),
        ]),
      ]);
      final kim = d.account('kim@org.kr');
      final goal = defenseGoalFor(d, kim);
      expect(goal.targets, {'shared'});
      expect(goal.locked, 1);
      expect(goal.best.possible, isTrue);
      final ids = {for (final g in goal.best.grants) g.id};
      expect(ids, hasLength(1));
      final result = replay(d, kim, goal, ids);
      expect(result.held, isTrue);
      // 소유한 자료는 여전히 열리지만 목표가 아니다
      expect(result.run.isOpen('mine'), isTrue);
    });
  });
}
