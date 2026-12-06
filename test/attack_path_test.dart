// 번지는 경로와 최소 차단 검산.
// 가상 조직의 기대값은 tool/build_data.py 가 앱 코드와 별개로 계산해 출력한 숫자입니다.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:riscope/attack_path.dart';
import 'package:riscope/exposure.dart';
import 'package:riscope/models.dart';

Set<String> highIds(OrgData d) => {
  for (final r in d.resources)
    if (gradeFor(r.piiTypes) == Grade.high) r.id,
};

/// 권한을 작은 묶음부터 모두 따져 봐서, 목표에 닿지 못하게 하는 최소 건수를 구합니다.
int? bruteForceCut(OrgData d, Account start, Set<String> targets) {
  bool cutOff(Set<String> revoked) => computeSpread(
    d,
    start,
    revoked: revoked,
  ).resourceIds.intersection(targets).isEmpty;
  final ids = [for (final g in d.grants) g.id];
  bool tryFrom(int from, int left, Set<String> picked) {
    if (left == 0) return cutOff(picked);
    for (var i = from; i <= ids.length - left; i++) {
      picked.add(ids[i]);
      if (tryFrom(i + 1, left - 1, picked)) return true;
      picked.remove(ids[i]);
    }
    return false;
  }

  for (var k = 0; k <= ids.length; k++) {
    if (tryFrom(0, k, {})) return k;
  }
  return null;
}

/// 계정, 그룹, 자료, 권한, 비밀번호 연결을 무작위로 만든 작은 조직.
OrgData randomOrg(Random rnd) {
  final groups = [for (var i = 0; i < 3; i++) Group(id: 'g$i', name: 'g$i')];
  final accounts = [
    for (var i = 0; i < 6; i++)
      Account(
        id: 'a$i',
        name: 'a$i',
        role: '',
        external: false,
        groups: [
          for (final g in groups)
            if (rnd.nextInt(3) == 0) g.id,
        ],
      ),
  ];
  final resources = [
    for (var i = 0; i < 8; i++)
      Resource(
        id: 'r$i',
        name: 'r$i',
        kind: 'sheet',
        columns: const [],
        records: 10,
        piiTypes: rnd.nextInt(3) == 0 ? const ['rrn'] : const ['name'],
        rationale: '',
        unlocks: rnd.nextInt(3) == 0 ? ['a${rnd.nextInt(6)}'] : const [],
      ),
  ];
  final grants = [
    for (var i = 0; i < 12; i++)
      () {
        final group = rnd.nextBool();
        return Grant(
          id: 'p$i',
          resource: 'r${rnd.nextInt(8)}',
          granteeType: group ? 'group' : 'user',
          grantee: group ? 'g${rnd.nextInt(3)}' : 'a${rnd.nextInt(6)}',
          level: 'view',
          reason: '',
          lastAccessDays: rnd.nextInt(300),
          cleanupReason: null,
        );
      }(),
  ];
  return OrgData(
    org: const Org(
      name: 't',
      kind: 't',
      eventEnded: '',
      today: '',
      classificationSource: '',
    ),
    groups: groups,
    accounts: accounts,
    resources: resources,
    grants: grants,
  );
}

void main() {
  late OrgData data;

  setUpAll(() {
    final text = File('assets/data/org.json').readAsStringSync();
    data = OrgData.fromJson(jsonDecode(text) as Map<String, dynamic>);
  });

  group('번지는 경로', () {
    test('비밀번호가 없는 길에서는 바로 열리는 범위와 같다', () {
      for (final id in ['a03', 'a04', 'a11']) {
        final a = data.account(id);
        final s = computeSpread(data, a);
        expect(s.takenOver, isEmpty);
        expect(s.resourceIds, computeExposure(data, a).resourceIds);
      }
    });

    test('전년도 위원장은 인수인계 문서를 거쳐 위원장 계정까지 넘어간다', () {
      final s = computeSpread(data, data.account('a12'));
      expect(s.takenOver.map((a) => a.id), ['a01']);
      final sum = summarizeSpread(data, s);
      // build_data.py: spread a12 resources 22 records 3980 high 4, direct 15 2429
      expect([sum.resources, sum.records, sum.high], [22, 3980, 4]);
      expect(s.indirectIds.length, 22 - 15);

      // 넘어가서 여는 자료의 경로: a12 -> 인수인계 문서 -> a01 -> 자료
      final path = s.paths[s.indirectIds.first]!;
      expect(path.length, 2);
      expect(path[0].account.id, 'a12');
      expect(path[0].resource.id, 'r38');
      expect(path[1].account.id, 'a01');
    });

    test('모든 계정의 번진 범위가 검산 값과 같다', () {
      // build_data.py 의 "spread" 줄: [자료 수, 레코드 수, 높음 자료 수]
      const expected = {
        'a01': [22, 3980, 4],
        'a02': [23, 4003, 5],
        'a03': [19, 4690, 2],
        'a04': [19, 4997, 2],
        'a05': [16, 3921, 1],
        'a06': [17, 3951, 2],
        'a07': [19, 2660, 3],
        'a08': [20, 2792, 4],
        'a09': [17, 3233, 2],
        'a10': [21, 4728, 2],
        'a11': [4, 2090, 0],
        'a12': [22, 3980, 4],
      };
      for (final e in expected.entries) {
        final s = summarizeSpread(
          data,
          computeSpread(data, data.account(e.key)),
        );
        expect([s.resources, s.records, s.high], e.value, reason: e.key);
      }
    });

    test('회수한 권한으로는 넘어가지 못한다', () {
      final s = computeSpread(data, data.account('a12'), revoked: {'p53'});
      expect(s.takenOver, isEmpty);
    });
  });

  group('최소 차단', () {
    test('전년도 위원장은 권한 한 건으로 높음 자료 4개가 모두 끊긴다', () {
      final a12 = data.account('a12');
      final plan = minimumCut(data, a12, highIds(data));
      expect(plan.possible, isTrue);
      expect(plan.reachable.length, 4);
      expect(plan.grants.map((g) => g.id), [
        'p53',
      ]); // build_data.py: mincut a12 1
      final after = computeSpread(data, a12, revoked: {'p53'});
      expect(after.resourceIds.intersection(highIds(data)), isEmpty);
    });

    test('닿는 높음 자료가 없으면 끊을 것도 없다', () {
      final plan = minimumCut(data, data.account('a11'), highIds(data));
      expect(plan.possible, isTrue);
      expect(plan.grants, isEmpty); // build_data.py: mincut a11 0
    });

    test('모든 계정에서 답이 실제로 길을 끊고, 하나라도 빼면 다시 이어진다', () {
      final targets = highIds(data);
      for (final a in data.accounts) {
        final plan = minimumCut(data, a, targets);
        final ids = {for (final g in plan.grants) g.id};
        expect(
          computeSpread(
            data,
            a,
            revoked: ids,
          ).resourceIds.intersection(targets),
          isEmpty,
          reason: a.id,
        );
        for (final id in ids) {
          final fewer = {...ids}..remove(id);
          expect(
            computeSpread(
              data,
              a,
              revoked: fewer,
            ).resourceIds.intersection(targets),
            isNotEmpty,
            reason: '${a.id} without $id',
          );
        }
      }
      // build_data.py: mincut a06 2
      expect(minimumCut(data, data.account('a06'), targets).grants.length, 2);
    });

    test('회수할 수 없는 권한만으로 이어지면 끊을 수 없다고 답한다', () {
      final plan = minimumCut(
        data,
        data.account('a12'),
        highIds(data),
        fixed: (g) => true,
      );
      expect(plan.possible, isFalse);
    });

    test('건수가 같으면 오래 쓰지 않은 권한을 고른다', () {
      // 자료 하나로 가는 길이 "계정 -> 문서 -> 다른 계정 -> 자료" 한 줄이면, 두 권한 중 하나만 끊으면 됩니다.
      OrgData chain(int firstDays, int secondDays) => OrgData(
        org: const Org(
          name: 't',
          kind: 't',
          eventEnded: '',
          today: '',
          classificationSource: '',
        ),
        groups: const [],
        accounts: const [
          Account(id: 'a', name: 'a', role: '', groups: [], external: false),
          Account(id: 'b', name: 'b', role: '', groups: [], external: false),
        ],
        resources: const [
          Resource(
            id: 'memo',
            name: 'memo',
            kind: 'doc',
            columns: [],
            records: 0,
            piiTypes: [],
            rationale: '',
            unlocks: ['b'],
          ),
          Resource(
            id: 'list',
            name: 'list',
            kind: 'sheet',
            columns: [],
            records: 9,
            piiTypes: ['rrn'],
            rationale: '',
          ),
        ],
        grants: [
          Grant(
            id: 'first',
            resource: 'memo',
            granteeType: 'user',
            grantee: 'a',
            level: 'view',
            reason: '',
            lastAccessDays: firstDays,
            cleanupReason: null,
          ),
          Grant(
            id: 'second',
            resource: 'list',
            granteeType: 'user',
            grantee: 'b',
            level: 'view',
            reason: '',
            lastAccessDays: secondDays,
            cleanupReason: null,
          ),
        ],
      );
      String pick(OrgData d) =>
          minimumCut(d, d.account('a'), {'list'}).grants.single.id;
      expect(pick(chain(300, 3)), 'first');
      expect(pick(chain(3, 300)), 'second');
    });

    test('무작위 조직 300개에서 모든 조합을 따져 본 최소 건수와 같다', () {
      final rnd = Random(20261206);
      var nontrivial = 0;
      for (var i = 0; i < 300; i++) {
        final d = randomOrg(rnd);
        final start = d.accounts[rnd.nextInt(d.accounts.length)];
        final targets = highIds(d);
        final plan = minimumCut(d, start, targets);
        final best = bruteForceCut(d, start, targets);
        expect(plan.possible, isTrue);
        expect(plan.grants.length, best, reason: 'org $i');
        if (best! >= 2) nontrivial++;
      }
      // 시험이 쉬운 경우만 지나가지 않았는지 확인합니다.
      expect(nontrivial, greaterThan(30));
    });
  });
}
