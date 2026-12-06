/// 번지는 경로와 최소 차단.
///
/// exposure.dart 는 "이 계정으로 바로 열리는 자료"만 셉니다. 실제 사고는 한 단계에서 끝나지 않습니다.
/// 연 자료에 다른 계정의 비밀번호가 적혀 있으면 그 계정으로 넘어가 더 많은 자료를 엽니다.
/// 이 파일은 그 경로를 끝까지 따라가고([computeSpread]), 정해 둔 자료로 가는 길을 모두 끊는
/// 가장 적은 권한 회수를 구합니다([minimumCut]).
///
/// 화면과 분리된 순수 함수이며 test/attack_path_test.dart 에서 검산합니다.
library;

import 'dart:collection';
import 'dart:math' as math;

import 'exposure.dart';
import 'models.dart';

/// 경로의 한 걸음: [account] 가 [grant] 로 [resource] 를 엽니다.
class Hop {
  const Hop(this.account, this.grant, this.resource);
  final Account account;
  final Grant grant;
  final Resource resource;
}

/// 한 계정에서 시작해 번져 나간 결과.
class Spread {
  Spread({required this.start, required this.paths, required this.takenOver});

  final Account start;

  /// 자료 id -> 시작 계정에서 그 자료까지 가는 가장 짧은 경로.
  /// 길이가 1 이면 바로 열리는 자료, 2 이상이면 다른 계정을 거쳐 열리는 자료입니다.
  final Map<String, List<Hop>> paths;

  /// 비밀번호를 거쳐 넘어간 계정. 넘어간 순서입니다.
  final List<Account> takenOver;

  Set<String> get resourceIds => paths.keys.toSet();

  /// 다른 계정을 거쳐야 열리는 자료.
  Set<String> get indirectIds => {
    for (final e in paths.entries)
      if (e.value.length > 1) e.key,
  };
}

/// [start] 가 탈취됐을 때, 비밀번호가 적힌 자료를 거쳐 번지는 범위까지 계산합니다.
/// 가까운 자료부터 넓혀 가므로 경로는 거치는 계정 수가 가장 적은 것입니다.
Spread computeSpread(
  OrgData data,
  Account start, {
  Set<String> revoked = const {},
}) {
  final paths = <String, List<Hop>>{};
  final seen = {start.id};
  final taken = <Account>[];
  final queue = Queue<(Account, List<Hop>)>()..add((start, const []));
  while (queue.isNotEmpty) {
    final (account, prefix) = queue.removeFirst();
    final opened = <Resource>[];
    for (final g in data.grants) {
      if (revoked.contains(g.id) || !grantAppliesTo(g, account)) continue;
      if (paths.containsKey(g.resource)) continue;
      final r = data.resource(g.resource);
      paths[r.id] = [...prefix, Hop(account, g, r)];
      opened.add(r);
    }
    for (final r in opened) {
      for (final id in r.unlocks) {
        if (!seen.add(id)) continue;
        final next = data.account(id);
        taken.add(next);
        queue.add((next, paths[r.id]!));
      }
    }
  }
  return Spread(start: start, paths: paths, takenOver: taken);
}

/// 번진 범위의 요약 숫자. 같은 자료는 한 번만 셉니다.
ExposureSummary summarizeSpread(OrgData data, Spread s) {
  var pii = 0, records = 0, high = 0;
  for (final id in s.paths.keys) {
    final r = data.resource(id);
    if (r.hasPii) {
      pii++;
      records += r.records;
    }
    if (gradeFor(r.piiTypes) == Grade.high) high++;
  }
  return ExposureSummary(
    resources: s.paths.length,
    piiResources: pii,
    records: records,
    high: high,
  );
}

/// [targets] 로 가는 길을 모두 끊는 권한 회수 계획.
class CutPlan {
  const CutPlan({
    required this.grants,
    required this.possible,
    required this.reachable,
  });

  /// 회수할 권한. 비어 있고 [possible] 이 참이면 처음부터 닿는 길이 없다는 뜻입니다.
  final List<Grant> grants;

  /// 끊을 수 있는지. 회수할 수 없는 권한만으로 이어진 길이 있으면 거짓입니다.
  final bool possible;

  /// 끊기 전에 닿던 목표 자료 id.
  final Set<String> reachable;
}

/// [start] 에서 [targets] 자료로 가는 길을 모두 끊는 가장 적은 권한 회수를 구합니다.
///
/// 권한 표를 그래프로 봅니다. 계정 -> 소속 그룹, 계정·그룹 -> 자료(권한), 자료 -> 계정(비밀번호).
/// 끊을 수 있는 것은 권한뿐이고, 권한마다 끊는 비용이 있습니다. 시작 계정과 목표를 가르는 비용이
/// 가장 작은 권한 묶음(최소 컷)은 최대 유량과 같으므로 Dinic 알고리즘으로 구합니다.
///
/// [cost] 를 주지 않으면 건수가 가장 적은 답을 고르고, 건수가 같으면 오래 쓰지 않은 권한을 먼저 끊습니다.
/// 회수할 수 없는 권한([Grant.fixed], 예: 소유자)은 끊지 않습니다. [fixed] 로 그 판단을 바꿀 수 있습니다.
CutPlan minimumCut(
  OrgData data,
  Account start,
  Set<String> targets, {
  Set<String> revoked = const {},
  int Function(Grant g)? cost,
  bool Function(Grant g)? fixed,
}) {
  final before = computeSpread(data, start, revoked: revoked);
  final reachable = before.resourceIds.intersection(targets);
  if (reachable.isEmpty) {
    return CutPlan(grants: const [], possible: true, reachable: reachable);
  }

  final live = [
    for (final g in data.grants)
      if (!revoked.contains(g.id)) g,
  ];
  // 건수가 먼저, 그다음이 "덜 쓰는 권한"이 되도록 건당 기본 비용을 충분히 크게 잡습니다.
  final base = live.length * _maxPenalty + 1;
  int costOf(Grant g) => cost?.call(g) ?? base + _recencyPenalty(g);

  // 마디 번호: 계정, 그룹, 자료, 끝점.
  final node = <String, int>{};
  int of(String key) => node.putIfAbsent(key, () => node.length);
  for (final a in data.accounts) {
    of('a:${a.id}');
  }
  for (final g in data.groups) {
    of('g:${g.id}');
  }
  for (final r in data.resources) {
    of('r:${r.id}');
  }
  final sink = of('sink');
  final flow = _Dinic(node.length);

  for (final a in data.accounts) {
    for (final g in a.groups) {
      flow.add(of('a:${a.id}'), of('g:$g'), _inf);
    }
  }
  final edgeOf = <int, Grant>{};
  for (final g in live) {
    final from = of(g.isGroup ? 'g:${g.grantee}' : 'a:${g.grantee}');
    final cap = (fixed?.call(g) ?? g.fixed) ? _inf : costOf(g);
    edgeOf[flow.add(from, of('r:${g.resource}'), cap)] = g;
  }
  for (final r in data.resources) {
    for (final a in r.unlocks) {
      flow.add(of('r:${r.id}'), of('a:$a'), _inf);
    }
    if (targets.contains(r.id)) flow.add(of('r:${r.id}'), sink, _inf);
  }

  final source = of('a:${start.id}');
  final total = flow.maxFlow(source, sink);
  if (total >= _inf) {
    return CutPlan(grants: const [], possible: false, reachable: reachable);
  }
  // 남은 용량으로 시작점에서 갈 수 있는 쪽과 없는 쪽을 가르는 권한이 답입니다.
  final side = flow.reachableFrom(source);
  final cut = [
    for (final e in edgeOf.entries)
      if (side[flow.from(e.key)] && !side[flow.to(e.key)]) e.value,
  ];
  return CutPlan(grants: cut, possible: true, reachable: reachable);
}

// 2의 50제곱. 브라우저에서는 비트 연산이 32비트로 잘리므로 숫자를 그대로 적습니다.
const _inf = 1125899906842624;
const _maxPenalty = 3;

/// 최근에 쓴 권한일수록 끊으면 일에 지장이 크다고 보고 조금 더 비싸게 칩니다.
int _recencyPenalty(Grant g) => switch (g.lastAccessDays) {
  null => 2,
  >= 180 => 0,
  >= 60 => 1,
  >= 14 => 2,
  _ => _maxPenalty,
};

/// 최대 유량(Dinic). 간선은 짝수 번호가 정방향, 그 다음 홀수 번호가 역방향입니다.
class _Dinic {
  _Dinic(int n)
    : _head = List.filled(n, -1),
      _level = List.filled(n, 0),
      _next = List.filled(n, 0);

  final List<int> _head;
  final List<int> _level;
  final List<int> _next;
  final _to = <int>[];
  final _cap = <int>[];
  final _link = <int>[];

  /// 간선을 더하고 그 번호를 돌려줍니다.
  int add(int from, int to, int cap) {
    final id = _to.length;
    _to
      ..add(to)
      ..add(from);
    _cap
      ..add(cap)
      ..add(0);
    _link
      ..add(_head[from])
      ..add(_head[to]);
    _head[from] = id;
    _head[to] = id + 1;
    return id;
  }

  int from(int edge) => _to[edge ^ 1];
  int to(int edge) => _to[edge];

  bool _layers(int s, int t) {
    _level.fillRange(0, _level.length, -1);
    _level[s] = 0;
    final queue = Queue<int>()..add(s);
    while (queue.isNotEmpty) {
      final u = queue.removeFirst();
      for (var e = _head[u]; e != -1; e = _link[e]) {
        if (_cap[e] > 0 && _level[_to[e]] < 0) {
          _level[_to[e]] = _level[u] + 1;
          queue.add(_to[e]);
        }
      }
    }
    return _level[t] >= 0;
  }

  int _push(int u, int t, int limit) {
    if (u == t) return limit;
    for (; _next[u] != -1; _next[u] = _link[_next[u]]) {
      final e = _next[u];
      final v = _to[e];
      if (_cap[e] <= 0 || _level[v] != _level[u] + 1) continue;
      final sent = _push(v, t, math.min(limit, _cap[e]));
      if (sent > 0) {
        _cap[e] -= sent;
        _cap[e ^ 1] += sent;
        return sent;
      }
    }
    return 0;
  }

  int maxFlow(int s, int t) {
    var total = 0;
    while (_layers(s, t)) {
      _next.setAll(0, _head);
      for (var sent = _push(s, t, _inf); sent > 0; sent = _push(s, t, _inf)) {
        total += sent;
        if (total >= _inf) return total;
      }
    }
    return total;
  }

  /// 남은 용량이 있는 간선만 따라 [s] 에서 갈 수 있는 마디.
  List<bool> reachableFrom(int s) {
    final seen = List.filled(_head.length, false);
    seen[s] = true;
    final queue = Queue<int>()..add(s);
    while (queue.isNotEmpty) {
      final u = queue.removeFirst();
      for (var e = _head[u]; e != -1; e = _link[e]) {
        if (_cap[e] > 0 && !seen[_to[e]]) {
          seen[_to[e]] = true;
          queue.add(_to[e]);
        }
      }
    }
    return seen;
  }
}
