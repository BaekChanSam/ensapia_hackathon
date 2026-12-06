/// 노출 범위 계산.
///
/// "이 계정이 탈취되면 어떤 자료가 열리는가"를 권한 표만으로 계산합니다.
/// 화면 코드와 분리된 순수 함수라 test/exposure_test.dart 에서 검산합니다.
library;

import 'models.dart';

/// 민감 등급. 식별 가능성과 민감도를 함께 본 자체 점검 기준입니다.
enum Grade { high, medium, low, none }

const _highAlone = {
  'rrn',
  'health',
  'credential',
  // 아래 셋은 값에 모양이 없어 열 이름의 뜻으로만 알 수 있습니다 (llm_columns.dart).
  'family',
  'counsel',
  'belief',
};
const _extraIdentifiers = {'address', 'account', 'birth'};
const _directIdentifiers = {
  'phone',
  'studentId',
  'email',
  'snsId',
  'plate',
  'license',
  'signature',
};

/// 개인정보 종류 조합으로 등급을 정합니다.
///
/// - 높음: 고유식별정보(주민등록번호), 민감정보(건강, 종교·신념), 인증정보,
///   가정 형편, 상담 기록이 있거나
///   이름에 주소·계좌·생년월일이 결합된 경우
/// - 중간: 이름에 연락처·학번 등 직접 식별자가 결합됐거나 얼굴 사진·영상인 경우
/// - 낮음: 이름만 또는 학과만 있는 경우
/// - 없음: 개인정보가 없는 경우
Grade gradeFor(List<String> piiTypes) {
  final s = piiTypes.toSet();
  if (s.isEmpty) return Grade.none;
  if (s.intersection(_highAlone).isNotEmpty) return Grade.high;
  if (s.contains('name') && s.intersection(_extraIdentifiers).isNotEmpty) {
    return Grade.high;
  }
  if (s.contains('name') && s.intersection(_directIdentifiers).isNotEmpty) {
    return Grade.medium;
  }
  if (s.contains('photo')) return Grade.medium;
  return Grade.low;
}

/// 권한이 이 계정에 적용되는지 여부.
bool grantAppliesTo(Grant g, Account a) =>
    g.isGroup ? a.groups.contains(g.grantee) : g.grantee == a.id;

/// 한 계정의 노출 범위.
class Exposure {
  Exposure({required this.account, required this.paths});

  final Account account;

  /// 자료 id -> 그 자료에 닿는 (회수되지 않은) 권한 목록.
  final Map<String, List<Grant>> paths;

  Set<String> get resourceIds => paths.keys.toSet();
  int get resourceCount => paths.length;

  bool canOpen(String resourceId) => paths.containsKey(resourceId);
}

/// 요약 숫자.
class ExposureSummary {
  const ExposureSummary({
    required this.resources,
    required this.piiResources,
    required this.records,
    required this.high,
  });

  /// 열 수 있는 자료 수.
  final int resources;

  /// 그중 개인정보가 들어 있는 자료 수.
  final int piiResources;

  /// 개인정보 레코드 수의 합(사람 수가 아님).
  final int records;

  /// 민감 등급이 높음인 자료 수.
  final int high;
}

/// [account]가 탈취됐을 때 열리는 자료를 계산합니다.
/// [revoked]에 든 권한 id는 회수된 것으로 보고 제외합니다.
Exposure computeExposure(
  OrgData data,
  Account account, {
  Set<String> revoked = const {},
}) {
  final paths = <String, List<Grant>>{};
  for (final g in data.grants) {
    if (revoked.contains(g.id)) continue;
    if (!grantAppliesTo(g, account)) continue;
    paths.putIfAbsent(g.resource, () => []).add(g);
  }
  return Exposure(account: account, paths: paths);
}

ExposureSummary summarize(OrgData data, Exposure e) {
  var pii = 0, records = 0, high = 0;
  for (final id in e.paths.keys) {
    final r = data.resource(id);
    if (r.hasPii) {
      pii++;
      records += r.records;
    }
    if (gradeFor(r.piiTypes) == Grade.high) high++;
  }
  return ExposureSummary(
    resources: e.resourceCount,
    piiResources: pii,
    records: records,
    high: high,
  );
}

/// 이 계정에 적용되는 모든 권한(회수 여부와 무관).
List<Grant> grantsFor(OrgData data, Account account) => [
  for (final g in data.grants)
    if (grantAppliesTo(g, account)) g,
];

/// 정리 후보로 표시된 권한 id 전체.
Set<String> cleanupCandidateIds(OrgData data) => {
  for (final g in data.grants)
    if (g.isCleanupCandidate) g.id,
};

/// 권한 하나를 회수했을 때 조직 전체에서 생기는 변화.
class GrantImpact {
  const GrantImpact({
    required this.grant,
    required this.closedFor,
    required this.stillOpenFor,
    required this.records,
  });

  final Grant grant;

  /// 이 권한을 회수하면 해당 자료가 닫히는 계정.
  final List<Account> closedFor;

  /// 이 권한이 적용되지만 다른 경로가 남아 여전히 자료를 열 수 있는 계정.
  final List<Account> stillOpenFor;

  /// 자료에 담긴 개인정보 레코드 수(개인정보가 없으면 0).
  final int records;

  /// 우선순위 점수: 닫히는 계정 수 x 레코드 수.
  int get score => closedFor.length * records;
}

/// [g] 하나만 추가로 회수한다고 가정하고 효과를 계산합니다.
/// [revoked]는 이미 회수한 권한이며, 남은 경로를 셀 때 제외합니다.
GrantImpact impactOf(OrgData data, Grant g, {Set<String> revoked = const {}}) {
  final closed = <Account>[];
  final still = <Account>[];
  for (final a in data.accounts) {
    if (!grantAppliesTo(g, a)) continue;
    final otherPath = data.grants.any(
      (o) =>
          o.id != g.id &&
          o.resource == g.resource &&
          !revoked.contains(o.id) &&
          grantAppliesTo(o, a),
    );
    (otherPath ? still : closed).add(a);
  }
  final r = data.resource(g.resource);
  return GrantImpact(
    grant: g,
    closedFor: closed,
    stillOpenFor: still,
    records: r.hasPii ? r.records : 0,
  );
}

/// 아직 회수하지 않은 정리 후보를 효과가 큰 순서로 돌려줍니다.
List<GrantImpact> rankCleanup(OrgData data, {Set<String> revoked = const {}}) {
  final list = [
    for (final g in data.grants)
      if (g.isCleanupCandidate && !revoked.contains(g.id))
        impactOf(data, g, revoked: revoked),
  ];
  list.sort((a, b) {
    final s = b.score.compareTo(a.score);
    if (s != 0) return s;
    final c = b.closedFor.length.compareTo(a.closedFor.length);
    if (c != 0) return c;
    final r = b.records.compareTo(a.records);
    return r != 0 ? r : a.grant.id.compareTo(b.grant.id);
  });
  return list;
}

/// 조직 전체 요약. "계정 하나가 탈취될 때"를 모든 계정에 대해 계산한 값입니다.
class OrgSummary {
  const OrgSummary({
    required this.averageRecords,
    required this.maxRecords,
    required this.maxAccount,
    required this.accountsReachingHigh,
    required this.openPairs,
  });

  /// 계정 하나가 탈취될 때 열리는 개인정보 레코드 수의 평균(반올림).
  final int averageRecords;

  /// 그 값이 가장 큰 계정과 레코드 수.
  final int maxRecords;
  final Account maxAccount;

  /// 민감 등급 높음 자료를 하나라도 열 수 있는 계정 수.
  final int accountsReachingHigh;

  /// 열려 있는 (계정, 자료) 쌍의 수.
  final int openPairs;
}

OrgSummary summarizeOrg(OrgData data, {Set<String> revoked = const {}}) {
  var total = 0, max = -1, reachHigh = 0, pairs = 0;
  var maxAccount = data.accounts.first;
  for (final a in data.accounts) {
    final s = summarize(data, computeExposure(data, a, revoked: revoked));
    total += s.records;
    pairs += s.resources;
    if (s.high > 0) reachHigh++;
    if (s.records > max) {
      max = s.records;
      maxAccount = a;
    }
  }
  return OrgSummary(
    averageRecords: (total / data.accounts.length).round(),
    maxRecords: max,
    maxAccount: maxAccount,
    accountsReachingHigh: reachHigh,
    openPairs: pairs,
  );
}
