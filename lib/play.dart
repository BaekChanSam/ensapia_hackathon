/// 직접 해 보는 체험의 규칙.
///
/// 사용자가 공격자가 되어 자료를 하나씩 열고, 비밀번호가 적힌 자료를 열면 그 계정으로 넘어갑니다.
/// 그다음 방어자가 되어 권한을 끊고 같은 공격을 다시 돌려 봅니다.
/// 화면과 분리된 순수 코드이며 test/play_test.dart 에서 확인합니다.
library;

import 'attack_path.dart';
import 'exposure.dart';
import 'models.dart';
import 'scan_import.dart' show anyoneAccountId;

/// 체험할 사고 하나. 어떤 계정이 공격자 손에 들어갔는지로 정해집니다.
class Scenario {
  const Scenario({
    required this.kind,
    required this.account,
    required this.title,
    required this.detail,
  });

  /// 'phishing', 'vendor', 'stale', 'link'. 화면에서 소품을 고르는 데 씁니다.
  final String kind;
  final Account account;
  final String title;
  final String detail;
}

/// 이 조직에서 해 볼 수 있는 사고를 고릅니다. 같은 계정이 두 번 나오지 않게 합니다.
List<Scenario> scenariosFor(OrgData data) {
  int records(Account a) =>
      summarizeSpread(data, computeSpread(data, a)).records;
  Account? best(Iterable<Account> list) {
    Account? top;
    for (final a in list) {
      if (top == null || records(a) > records(top)) top = a;
    }
    return top;
  }

  final used = <String>{};
  final out = <Scenario>[];
  void add(String kind, Account? a, String title, String detail) {
    if (a == null || !used.add(a.id)) return;
    out.add(Scenario(kind: kind, account: a, title: title, detail: detail));
  }

  final anyone = data.accounts
      .where((a) => a.id == anyoneAccountId)
      .firstOrNull;
  add('link', anyone, '공유 링크가 밖에 돌았다', '링크만 알면 로그인 없이 열리는 자료가 어디까지인지 봅니다.');

  // 비밀번호가 적힌 자료를 거쳐 다른 계정으로 넘어갈 수 있는 계정 가운데,
  // 넘어가서 늘어나는 레코드가 가장 많은 계정.
  int gain(Account a) =>
      records(a) - summarize(data, computeExposure(data, a)).records;
  Account? bridging;
  for (final a in data.accounts) {
    if (computeSpread(data, a).indirectIds.isEmpty) continue;
    if (bridging == null || gain(a) > gain(bridging)) bridging = a;
  }
  if (bridging != null) {
    add(
      'stale',
      bridging,
      '${bridging.name} 계정이 아직 살아 있다',
      '${bridging.role} 계정입니다. 남아 있는 권한으로 어디까지 가는지 봅니다.',
    );
  }

  final inside = best(
    data.accounts.where((a) => !a.external && !a.id.startsWith('group:')),
  );
  if (inside != null) {
    add(
      'phishing',
      inside,
      '${inside.name} 님이 피싱 메일에 속았다',
      '${inside.role} 계정의 비밀번호가 넘어갔습니다.',
    );
  }

  final outside = best(
    data.accounts.where((a) => a.external && a.id != anyoneAccountId),
  );
  if (outside != null) {
    add(
      'vendor',
      outside,
      '${outside.name} 계정이 해킹당했다',
      '조직 밖 계정입니다. 우리 자료가 얼마나 딸려 나가는지 봅니다.',
    );
  }
  return out;
}

/// 공격자 입장에서 진행 중인 한 판.
///
/// 손에 넣은 계정으로 열 수 있는 자료만 열 수 있고, 연 자료에 비밀번호가 있으면 그 계정으로 넘어갑니다.
class AttackRun {
  AttackRun(this.data, Account start, {this.revoked = const {}})
    : identities = [start];

  final OrgData data;

  /// 방어자가 끊어 둔 권한.
  final Set<String> revoked;

  /// 공격자가 쓸 수 있는 계정. 처음 탈취한 계정부터 넘어간 순서대로.
  final List<Account> identities;

  /// 연 자료 id. 연 순서대로.
  final List<String> opened = [];

  Account get start => identities.first;

  /// 지금 손에 있는 계정들로 열 수 있는 자료.
  Set<String> get openable => {
    for (final a in identities)
      ...computeExposure(data, a, revoked: revoked).resourceIds,
  };

  /// 열 수 있지만 아직 열지 않은 자료.
  Set<String> get unopened => openable.difference(opened.toSet());

  bool isOpen(String id) => opened.contains(id);
  bool canOpen(String id) => openable.contains(id) && !isOpen(id);

  /// 자료를 엽니다. 열 수 없는 자료면 아무 일도 없고 false 를 돌려줍니다.
  bool open(String id) {
    if (!canOpen(id)) return false;
    opened.add(id);
    return true;
  }

  /// [resourceId] 에 적힌 비밀번호로 넘어갈 수 있는, 아직 손에 없는 계정.
  List<Account> loginsFrom(String resourceId) {
    if (!isOpen(resourceId)) return const [];
    final have = {for (final a in identities) a.id};
    return [
      for (final id in data.resource(resourceId).unlocks)
        if (!have.contains(id)) data.account(id),
    ];
  }

  /// 연 자료 가운데 아직 쓰지 않은 비밀번호: (자료, 넘어갈 계정).
  List<(Resource, Account)> get pendingLogins => [
    for (final id in opened)
      for (final a in loginsFrom(id)) (data.resource(id), a),
  ];

  /// 연 자료에 적힌 비밀번호로 [accountId] 계정에 넘어갑니다.
  bool login(String accountId) {
    final ok = pendingLogins.any((p) => p.$2.id == accountId);
    if (ok) identities.add(data.account(accountId));
    return ok;
  }

  /// 더 열 것도, 넘어갈 계정도 없는지.
  bool get finished => unopened.isEmpty && pendingLogins.isEmpty;

  /// 남은 것을 끝까지 진행합니다: 열 수 있는 것은 모두 열고, 넘어갈 수 있으면 넘어갑니다.
  void playOut() {
    while (!finished) {
      unopened.toList().forEach(open);
      for (final (_, a) in pendingLogins) {
        login(a.id);
      }
    }
  }

  /// 지금까지 연 자료의 요약 숫자.
  ExposureSummary get loot {
    var pii = 0, records = 0, high = 0;
    for (final id in opened) {
      final r = data.resource(id);
      if (r.hasPii) {
        pii++;
        records += r.records;
      }
      if (gradeFor(r.piiTypes) == Grade.high) high++;
    }
    return ExposureSummary(
      resources: opened.length,
      piiResources: pii,
      records: records,
      high: high,
    );
  }
}

/// 막아 보기의 목표와 정답.
class DefenseGoal {
  const DefenseGoal({
    required this.targets,
    required this.highOnly,
    required this.best,
    required this.budget,
    required this.choices,
    this.locked = 0,
  });

  /// 지켜야 하는 자료 id. 공격자가 끝까지 가면 닿던 자료입니다.
  final Set<String> targets;

  /// 목표가 민감 등급 높음 자료인지. 닿는 높음 자료가 없으면 개인정보 자료 전체가 목표입니다.
  final bool highOnly;

  /// 가장 적게 끊는 답(최소 컷).
  final CutPlan best;

  /// 사용자가 끊을 수 있는 권한 수. 정답보다 한 건 넉넉합니다.
  final int budget;

  /// 사용자가 고를 수 있는 권한: 목표 자료나 길목 자료로 가는 데 쓰인 권한.
  final List<Grant> choices;

  /// 권한을 끊어서는 지킬 수 없어 목표에서 뺀 개인정보 자료 수.
  /// 소유자 권한처럼 회수할 수 없는 권한만으로 열리는 자료입니다.
  final int locked;

  /// 막아 볼 것이 있는지. 닿는 개인정보 자료가 모두 [locked] 이면 거짓입니다.
  bool get defensible => targets.isNotEmpty;
}

/// [start] 가 탈취된 사고에서 무엇을 지킬지와 그 정답을 정합니다.
DefenseGoal defenseGoalFor(OrgData data, Account start) {
  final spread = computeSpread(data, start);
  bool high(String id) => gradeFor(data.resource(id).piiTypes) == Grade.high;
  // 회수할 수 있는 권한을 모두 끊어도 열리는 자료는 권한 정리로 지킬 수 없습니다.
  // 드라이브 스캔에서 소유자 계정이 털린 사고가 그렇습니다. 그런 자료는 목표에서 뺍니다.
  final stuck = computeSpread(
    data,
    start,
    revoked: {
      for (final g in data.grants)
        if (!g.fixed) g.id,
    },
  ).resourceIds;
  final reached = spread.resourceIds.where((id) => !stuck.contains(id));
  final reachedHigh = reached.where(high).toSet();
  final targets = reachedHigh.isNotEmpty
      ? reachedHigh
      : reached.where((id) => data.resource(id).hasPii).toSet();
  final best = minimumCut(data, start, targets);

  // 고를 수 있는 권한: 공격자가 거친 계정에 적용되고, 목표 자료나 다른 계정으로 넘어가는 길목 자료를 여는 권한.
  final actors = [start, ...spread.takenOver];
  final bridges = {
    for (final id in spread.resourceIds)
      if (data
          .resource(id)
          .unlocks
          .any((a) => spread.takenOver.any((t) => t.id == a)))
        id,
  };
  final choices = [
    for (final g in data.grants)
      if (!g.fixed &&
          (targets.contains(g.resource) || bridges.contains(g.resource)) &&
          actors.any((a) => grantAppliesTo(g, a)))
        g,
  ];
  return DefenseGoal(
    targets: targets,
    highOnly: reachedHigh.isNotEmpty,
    best: best,
    budget: best.grants.length + 1,
    choices: choices,
    locked: stuck.where((id) => data.resource(id).hasPii).length,
  );
}

/// 사용자가 [revoked] 를 끊은 뒤 같은 공격을 끝까지 돌린 결과.
class DefenseResult {
  const DefenseResult({required this.run, required this.leaked});

  /// 끝까지 진행한 공격.
  final AttackRun run;

  /// 그래도 열린 목표 자료 id.
  final Set<String> leaked;

  bool get held => leaked.isEmpty;
}

DefenseResult replay(
  OrgData data,
  Account start,
  DefenseGoal goal,
  Set<String> revoked,
) {
  final run = AttackRun(data, start, revoked: revoked)..playOut();
  return DefenseResult(
    run: run,
    leaked: run.opened.toSet().intersection(goal.targets),
  );
}
