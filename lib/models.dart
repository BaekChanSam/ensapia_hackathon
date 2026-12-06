/// Riscope 데이터 모델.
///
/// 모든 값은 assets/data/org.json 의 가상 데이터에서 읽습니다.
library;

class Org {
  const Org({
    required this.name,
    required this.kind,
    required this.eventEnded,
    required this.today,
    required this.classificationSource,
  });

  final String name;
  final String kind;
  final String eventEnded;
  final String today;
  final String classificationSource;

  /// 함께 넣어 둔 가상 조직인지. 아니면 사용자가 올린 드라이브 스캔입니다.
  bool get isSample => kind == '가상 조직';

  factory Org.fromJson(Map<String, dynamic> j) => Org(
    name: j['name'] as String,
    kind: j['kind'] as String,
    eventEnded: j['eventEnded'] as String,
    today: j['today'] as String,
    classificationSource: j['classificationSource'] as String,
  );
}

class Group {
  const Group({required this.id, required this.name});

  final String id;
  final String name;

  factory Group.fromJson(Map<String, dynamic> j) =>
      Group(id: j['id'] as String, name: j['name'] as String);
}

class Account {
  const Account({
    required this.id,
    required this.name,
    required this.role,
    required this.groups,
    required this.external,
  });

  final String id;
  final String name;
  final String role;
  final List<String> groups;

  /// 조직 밖의 협력자 계정인지 여부.
  final bool external;

  factory Account.fromJson(Map<String, dynamic> j) => Account(
    id: j['id'] as String,
    name: j['name'] as String,
    role: j['role'] as String,
    groups: (j['groups'] as List).cast<String>(),
    external: j['external'] as bool,
  );
}

/// 자료 한 건(파일, 폴더, 설문 응답 등).
class Resource {
  const Resource({
    required this.id,
    required this.name,
    required this.kind,
    required this.columns,
    required this.records,
    required this.piiTypes,
    required this.rationale,
    this.unlocks = const [],
    this.link,
  });

  final String id;
  final String name;
  final String kind;
  final List<String> columns;

  /// 이 자료에 적힌 비밀번호로 로그인할 수 있는 계정 id.
  /// 자료를 연 사람은 그 계정으로 넘어가 그 계정의 자료까지 열 수 있습니다.
  final List<String> unlocks;

  /// 드라이브에서 이 자료를 여는 주소. 드라이브 스캔으로 읽은 자료에만 있습니다.
  final String? link;

  /// 자료에 들어 있는 행(레코드) 수. 서로 다른 자료에 같은 사람이 겹칠 수 있으므로
  /// 합계는 "사람 수"가 아니라 "레코드 수"로만 읽어야 합니다.
  final int records;

  /// 사전 분류된 개인정보 종류 코드.
  final List<String> piiTypes;

  /// 분류 근거 문장.
  final String rationale;

  bool get hasPii => piiTypes.isNotEmpty;

  factory Resource.fromJson(Map<String, dynamic> j) {
    final c = j['classification'] as Map<String, dynamic>;
    return Resource(
      id: j['id'] as String,
      name: j['name'] as String,
      kind: j['kind'] as String,
      columns: (j['columns'] as List).cast<String>(),
      records: j['records'] as int,
      piiTypes: (c['piiTypes'] as List).cast<String>(),
      rationale: c['rationale'] as String,
      unlocks: (j['unlocks'] as List?)?.cast<String>() ?? const [],
    );
  }
}

/// 자료 하나를 계정 또는 그룹에 열어 준 권한 한 건.
class Grant {
  const Grant({
    required this.id,
    required this.resource,
    required this.granteeType,
    required this.grantee,
    required this.level,
    required this.reason,
    required this.lastAccessDays,
    required this.cleanupReason,
    this.fixed = false,
  });

  final String id;
  final String resource;

  /// 'user' 또는 'group'.
  final String granteeType;
  final String grantee;

  /// 'view' 또는 'edit'.
  final String level;
  final String reason;
  final int? lastAccessDays;

  /// 값이 있으면 정리 후보이며, 그 사유입니다.
  final String? cleanupReason;

  /// 회수할 수 없는 권한인지 (드라이브 파일의 소유자). 최소 차단에서 끊지 않습니다.
  final bool fixed;

  bool get isGroup => granteeType == 'group';
  bool get isCleanupCandidate => cleanupReason != null;

  factory Grant.fromJson(Map<String, dynamic> j) => Grant(
    id: j['id'] as String,
    resource: j['resource'] as String,
    granteeType: j['granteeType'] as String,
    grantee: j['grantee'] as String,
    level: j['level'] as String,
    reason: j['reason'] as String,
    lastAccessDays: j['lastAccessDays'] as int?,
    cleanupReason: j['cleanupReason'] as String?,
  );
}

class OrgData {
  OrgData({
    required this.org,
    required this.groups,
    required this.accounts,
    required this.resources,
    required this.grants,
  }) : _groupById = {for (final g in groups) g.id: g},
       _accountById = {for (final a in accounts) a.id: a},
       _resourceById = {for (final r in resources) r.id: r};

  final Org org;
  final List<Group> groups;
  final List<Account> accounts;
  final List<Resource> resources;
  final List<Grant> grants;

  final Map<String, Group> _groupById;
  final Map<String, Account> _accountById;
  final Map<String, Resource> _resourceById;

  Group group(String id) => _groupById[id]!;
  Account account(String id) => _accountById[id]!;
  Resource resource(String id) => _resourceById[id]!;

  factory OrgData.fromJson(Map<String, dynamic> j) => OrgData(
    org: Org.fromJson(j['org'] as Map<String, dynamic>),
    groups: [
      for (final g in j['groups'] as List)
        Group.fromJson(g as Map<String, dynamic>),
    ],
    accounts: [
      for (final a in j['accounts'] as List)
        Account.fromJson(a as Map<String, dynamic>),
    ],
    resources: [
      for (final r in j['resources'] as List)
        Resource.fromJson(r as Map<String, dynamic>),
    ],
    grants: [
      for (final g in j['grants'] as List)
        Grant.fromJson(g as Map<String, dynamic>),
    ],
  );
}
