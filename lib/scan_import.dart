/// 드라이브 스캔 결과(scan/riscope-scan.js 가 만든 파일)를 Riscope 데이터로 바꿉니다.
///
/// 가상 데이터와 같은 [OrgData] 로 바꾸므로 노출 범위, 등급, 정리 우선순위 계산은 그대로 씁니다.
/// 가상 데이터와 다른 점은 두 가지입니다.
/// - 개인정보 종류를 열 이름 규칙과 값의 모양(스캔이 세어 온 개수)으로 그 자리에서 분류합니다.
/// - 정리 후보를 사람이 표시하지 않고 아래 [cleanupRules] 로 찾습니다.
library;

import 'dart:convert';

import 'exposure.dart';
import 'labels.dart';
import 'models.dart';

/// 공유 방식마다 만드는 가짜 계정과 그룹의 id.
const anyoneAccountId = 'anyone';
const anyoneGroupId = 'g:anyone';
String domainGroupId(String domain) => 'g:domain:$domain';

/// 링크 공유와 도메인 공유는 계산에서 그룹처럼 다루지만, 사람이 속한 그룹은 아닙니다.
/// 화면에서 "어느 그룹 소속"을 적을 때는 뺍니다.
bool isSharingScope(String groupId) =>
    groupId == anyoneGroupId || groupId.startsWith('g:domain:');
String groupAccountId(String email) => 'group:$email';

/// 실제 드라이브의 열 이름에서 개인정보 종류를 찾는 규칙.
/// 낱말이 열 이름에 들어 있으면 그 종류로 봅니다. 영어 열 이름은 소문자로 바꿔 비교합니다.
const scanKeywordRules = <String, List<String>>{
  'rrn': ['주민등록번호', '주민번호', '주민 번호', '주민뒷자리', '주민 뒷자리', '신분증'],
  'health': ['건강', '질환', '병력', '알레르기', '복용', '증상', '장애'],
  'credential': ['비밀번호', '패스워드', 'password', 'passwd'],
  'account': ['계좌', '은행', 'bank'],
  'address': ['주소', 'address'],
  'birth': ['생년월일', '생일', 'birth'],
  'name': ['이름', '성명', '성함', '보호자명', 'name'],
  'phone': ['연락처', '전화', '휴대폰', '핸드폰', 'phone', 'mobile', 'tel'],
  'email': ['이메일', '메일 주소', 'e-mail', 'email'],
  'studentId': ['학번'],
  'dept': ['학과', '전공'],
  'signature': ['서명'],
  'photo': ['사진', '얼굴'],
  'snsId': ['인스타', 'sns', '카카오톡 id', '카톡 id'],
  'plate': ['차량번호'],
  'license': ['자격증', '면허'],
};

/// 열 이름 [column] 에서 찾은 개인정보 종류.
Set<String> piiInColumn(String column) {
  // '이메일 주소'의 '주소'를 집 주소로 읽지 않게 먼저 바꿉니다.
  final c = column.toLowerCase().replaceAll(RegExp('(이메일|메일) ?주소'), '이메일');
  return {
    for (final e in scanKeywordRules.entries)
      if (e.value.any(c.contains)) e.key,
  };
}

/// 지난 스캔 이후 새로 생긴 공유 한 건.
class ShareChange {
  const ShareChange({
    required this.resource,
    required this.who,
    required this.detail,
    required this.grade,
    required this.risky,
  });

  /// 파일 이름.
  final String resource;

  /// 누구에게 열렸는지.
  final String who;

  /// 어떻게 달라졌는지: '보기 권한이 생김', '보기에서 편집으로 바뀜', '새 파일, 편집 권한'.
  final String detail;
  final Grade grade;

  /// 개인정보가 든 자료가 조직 밖이나 링크로 열린 경우.
  final bool risky;
}

/// 지난 스캔과 견준 결과.
class ScanChanges {
  const ScanChanges({
    required this.previous,
    required this.opened,
    required this.openedTotal,
    required this.closedTotal,
  });

  /// 지난 스캔 날짜 (YYYY-MM-DD).
  final String previous;

  /// 새로 생긴 공유. 위험한 것부터.
  final List<ShareChange> opened;
  final int openedTotal;
  final int closedTotal;

  int get risky => opened.where((c) => c.risky).length;
}

/// 스캔 결과를 읽은 뒤 화면에 알릴 사항.
class ImportReport {
  const ImportReport({
    required this.files,
    required this.resources,
    required this.hiddenSharing,
    required this.unknownRecords,
    required this.skipped,
    required this.complete,
    required this.notes,
    this.foundByValue = 0,
    this.foundByLlm = 0,
    this.clearedByLlm = 0,
    this.changedByLlm = 0,
    this.regradedByLlm = 0,
    this.classifier,
    this.since,
  });

  /// 스캔 파일에 든 파일 수.
  final int files;

  /// 자료로 올린 수 (폴더, 사진·영상은 뺍니다).
  final int resources;

  /// 내가 공유 권한이 없어 공유 현황을 볼 수 없었던 자료 수.
  final int hiddenSharing;

  /// 개인정보가 있지만 행 수를 모르는 자료 수 (엑셀, 읽지 못한 시트).
  final int unknownRecords;

  /// 자료로 올리지 않은 파일 수.
  final int skipped;

  /// 스캔이 끝까지 돌았는지.
  final bool complete;
  final List<String> notes;

  /// 열 이름에는 없는 개인정보를 값의 모양에서 찾아낸 자료 수.
  final int foundByValue;

  /// 낱말 규칙이 놓친 열을 LLM 이 뜻으로 읽어 개인정보를 찾은 자료 수.
  final int foundByLlm;

  /// 낱말 규칙이 잘못 잡은 열을 LLM 이 개인정보가 아니라고 바로잡은 자료 수.
  final int clearedByLlm;

  /// LLM 이 낱말 규칙과 다르게 읽은 열이 하나라도 있는 자료 수.
  final int changedByLlm;

  /// LLM 판단 때문에 민감 등급이 달라진 자료 수.
  final int regradedByLlm;

  /// 열 이름을 읽은 모델 이름. LLM 판단이 없는 스캔 파일이면 null.
  final String? classifier;

  /// 지난 스캔과 견준 결과. 처음 스캔이면 null.
  final ScanChanges? since;
}

class ScanImport {
  const ScanImport(this.data, this.report);
  final OrgData data;
  final ImportReport report;
}

/// 정리 후보를 찾는 규칙. 순서대로 보고 처음 맞는 규칙의 사유를 씁니다.
/// 소유자 권한과 만료일이 걸린 권한은 후보로 올리지 않습니다.
class CleanupRule {
  const CleanupRule(this.reason, this.test);
  final String reason;
  final bool Function(GrantFacts f) test;
}

/// 정리 후보 규칙이 보는 권한 한 건의 사실.
class GrantFacts {
  GrantFacts({
    required this.via,
    required this.edit,
    required this.externalUser,
    required this.grade,
    required this.daysSinceModified,
  });

  /// 'user', 'group', 'domain', 'anyone'
  final String via;
  final bool edit;
  final bool externalUser;
  final Grade grade;
  final int? daysSinceModified;

  bool get pii => grade != Grade.none;
  bool idleFor(int days) => (daysSinceModified ?? 0) >= days;
}

final cleanupRules = <CleanupRule>[
  CleanupRule('링크만 있으면 누구나 열 수 있는 개인정보 자료', (f) => f.via == 'anyone' && f.pii),
  CleanupRule(
    '조직 밖 계정이 개인정보 자료를 편집할 수 있음',
    (f) => f.externalUser && f.edit && f.pii,
  ),
  CleanupRule(
    '조직 전체에 열린 민감 등급 높음 자료',
    (f) => f.via == 'domain' && f.grade == Grade.high,
  ),
  CleanupRule(
    '6개월 넘게 고치지 않은 개인정보 자료에 조직 밖 계정 권한이 남아 있음',
    (f) => f.externalUser && f.pii && f.idleFor(180),
  ),
  CleanupRule(
    '1년 넘게 고치지 않은 민감 자료의 편집 권한',
    (f) => f.edit && f.grade == Grade.high && f.idleFor(365),
  ),
];

/// 파일 하나에서 찾은 개인정보.
class _Found {
  /// 열 이름 -> 이름 규칙으로 찾은 종류.
  final byName = <String, Set<String>>{};

  /// 열 이름 -> 값의 모양으로만 찾은 종류와 그 근거 (표본 몇 행 중 몇 행).
  final byValue = <String, Map<String, (int, int)>>{};

  /// 열 이름 -> LLM 이 뜻으로 읽은 종류와 그 이유. 낱말 규칙이 놓친 것만 담습니다.
  final byLlm = <String, (Set<String>, String)>{};

  /// LLM 이 개인정보가 아니라고 본 열 가운데 낱말 규칙은 잡았을 것. 열 이름 -> 이유.
  final clearedByLlm = <String, String>{};

  /// 파일 이름에서 찾은 종류 (열 이름을 읽지 못한 파일).
  var byFileName = <String>{};

  int? records = 0;
  var approx = false;

  List<String> get types => {
    ...byName.values.expand((s) => s),
    ...byLlm.values.expand((v) => v.$1),
    ...byValue.values.expand((m) => m.keys),
    ...byFileName,
  }.toList()..sort();
}

/// 올린 파일의 글자를 읽습니다. 어떤 파일이 와도 [FormatException] 만 내고,
/// 그 안에 사용자에게 보여 줄 한국어 문장을 담습니다.
ScanImport readScanText(String text, {bool useLlm = true}) {
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    throw FormatException(
      text.trim().isEmpty
          ? '빈 파일입니다.'
          : 'JSON 파일이 아닙니다. 스캔 스크립트가 만든 riscope-scan-날짜.json 파일을 올려 주세요.',
    );
  }
  if (json is! Map<String, dynamic>) {
    throw const FormatException('Riscope 드라이브 스캔 파일이 아닙니다.');
  }
  try {
    return importScan(json, useLlm: useLlm);
  } on FormatException catch (e) {
    // 날짜 파싱처럼 안쪽에서 난 영어 오류는 풀어서 적습니다.
    final ours = RegExp('[가-힣]').hasMatch(e.message);
    throw FormatException(
      ours ? e.message : '스캔 파일의 내용이 형식과 다릅니다. 파일이 잘렸거나 손으로 고친 것일 수 있습니다.',
    );
  } catch (_) {
    // 있어야 할 칸이 없거나 종류가 다른 경우. 브라우저에서는 오류 종류가 달라질 수 있어 모두 받습니다.
    throw const FormatException(
      '스캔 파일의 내용이 형식과 다릅니다. 파일이 잘렸거나 손으로 고친 것일 수 있습니다.',
    );
  }
}

/// 스캔 결과 JSON 을 읽습니다. 형식이 다르면 [FormatException] 을 냅니다.
///
/// [useLlm] 을 끄면 스캔 파일에 LLM 판단이 있어도 쓰지 않고 낱말 규칙으로만 읽습니다.
/// LLM 판단이 숫자를 얼마나 바꾸는지 견줄 때 씁니다.
ScanImport importScan(Map<String, dynamic> j, {bool useLlm = true}) {
  if (j['format'] != 'riscope-scan') {
    throw const FormatException('Riscope 드라이브 스캔 파일이 아닙니다.');
  }
  if (j['version'] != 1 && j['version'] != 2) {
    throw FormatException('지원하지 않는 스캔 파일 버전입니다: ${j['version']}');
  }
  final scanner = j['scanner'] as Map<String, dynamic>;
  final me = (scanner['email'] as String).toLowerCase();
  final domain = scanner['domain'] as String?;
  final scannedAt = DateTime.parse(j['scannedAt'] as String);

  // 조직 도메인이 있으면 그 도메인 밖이 "조직 밖"입니다. 개인 gmail 계정처럼 조직 도메인이 없으면
  // 누가 같은 조직인지 알 길이 없으므로, 스캔한 계정이 아닌 계정은 모두 바깥으로 봅니다.
  bool isExternal(String email) =>
      domain == null ? email != me : email.split('@').last != domain;

  // 계정과 그룹. 처음 나온 순서대로 쌓되, 스캔한 사람을 맨 앞에 둡니다.
  final accounts = <String, _AccountDraft>{};
  final groups = <String, Group>{};
  _AccountDraft user(String email, [String? name]) => accounts.putIfAbsent(
    email,
    () => _AccountDraft(
      id: email,
      // 조직 안 계정은 이름(없으면 @ 앞), 조직 밖 계정은 주소 전체를 써서 바깥 사람임을 드러냅니다.
      name: isExternal(email) ? email : (name ?? email.split('@').first),
      role: email == me
          ? '스캔한 계정'
          // 화면이 조직 밖 계정에는 "외부"를 따로 붙이므로 여기서는 되풀이하지 않습니다.
          : isExternal(email)
          ? '공유받은 계정'
          : '같은 조직 계정',
      external: isExternal(email),
    ),
  );
  final myName = (scanner['name'] as String?) ?? '';
  user(me, myName.isEmpty ? null : myName);

  final resources = <Resource>[];
  final grants = <Grant>[];
  final gradeOf = <String, Grade>{};
  var hidden = 0, unknown = 0, skipped = 0, foundByValue = 0;
  var foundByLlm = 0, clearedByLlm = 0, changedByLlm = 0, regradedByLlm = 0;
  final classifier = useLlm ? j['classifier'] as Map<String, dynamic>? : null;
  final files = (j['files'] as List).cast<Map<String, dynamic>>();

  for (final f in files) {
    final kind = f['kind'] as String;
    if (kind == 'folder' || kind == 'media') {
      // 폴더의 공유는 안의 파일에 그대로 적혀 오므로 폴더를 따로 세지 않습니다.
      skipped++;
      continue;
    }
    final id = f['id'] as String;
    final name = f['name'] as String;
    final tables = (f['tables'] as List?)?.cast<Map<String, dynamic>>();
    final found = _find(name, tables, useLlm: useLlm);
    final pii = found.types;
    if (pii.isNotEmpty && found.records == null) unknown++;
    if (found.byValue.isNotEmpty) foundByValue++;
    if (found.byLlm.isNotEmpty) foundByLlm++;
    if (found.clearedByLlm.isNotEmpty) clearedByLlm++;
    if (found.byLlm.isNotEmpty || found.clearedByLlm.isNotEmpty) {
      changedByLlm++;
      final byRules = _find(name, tables, useLlm: false).types;
      if (gradeFor(byRules) != gradeFor(pii)) regradedByLlm++;
    }

    resources.add(
      Resource(
        id: id,
        name: name,
        kind: kind,
        columns: [
          for (final t in tables ?? const <Map<String, dynamic>>[])
            ...(t['columns'] as List).cast<String>(),
        ],
        records: pii.isEmpty ? 0 : (found.records ?? 0),
        piiTypes: pii,
        rationale: _rationale(found, f),
        link: f['link'] as String?,
      ),
    );

    final visible = f['sharingVisible'] as bool;
    if (!visible) hidden++;
    final grade = gradeOf[id] = gradeFor(pii);
    final modified = f['modified'] == null
        ? null
        : DateTime.parse(f['modified'] as String);
    final idle = modified == null
        ? null
        : scannedAt.difference(modified).inDays;

    var perms = (f['permissions'] as List).cast<Map<String, dynamic>>();
    if (perms.isEmpty) {
      final owner = (f['owner'] as String?)?.toLowerCase();
      perms = [
        // 공유 현황을 못 봐도 소유자는 압니다.
        if (owner != null) {'type': 'user', 'role': 'owner', 'email': owner},
        // 목록에 나온 파일은 스캔한 계정이 적어도 볼 수는 있는 파일입니다.
        if (!visible && owner != me)
          {'type': 'user', 'role': 'reader', 'email': me, 'unseen': true},
      ];
    }
    for (final p in perms) {
      final type = p['type'] as String;
      final role = p['role'] as String;
      final edit = role != 'reader' && role != 'commenter';
      final String granteeType, grantee, via;
      var externalUser = false;
      // 지워진 계정처럼 구글이 주소를 주지 않는 권한이 있습니다. 권한은 살아 있으므로 주소를 모르는 계정으로 둡니다.
      final address = (p['email'] as String?)?.toLowerCase();
      switch (type) {
        case 'user' || 'group' when address == null:
          final unknownId = 'unknown:${p['id'] ?? grants.length}';
          accounts.putIfAbsent(
            unknownId,
            () => _AccountDraft(
              id: unknownId,
              name: (p['name'] as String?) ?? '주소를 알 수 없는 계정',
              role: '주소 모름',
              external: true,
            ),
          );
          granteeType = 'user';
          grantee = unknownId;
          via = type == 'group' ? '그룹 공유' : '직접 공유';
          externalUser = true;
        case 'user':
          final email = address!;
          user(email, p['name'] as String?);
          granteeType = 'user';
          grantee = email;
          via = role == 'owner'
              ? '소유자'
              : p['unseen'] == true
              ? '공유받음, 공유 현황은 볼 수 없음'
              : '직접 공유';
          externalUser = isExternal(email);
        case 'group':
          final email = address!;
          final gid = 'g:$email';
          groups.putIfAbsent(gid, () => Group(id: gid, name: email));
          accounts.putIfAbsent(
            groupAccountId(email),
            () => _AccountDraft(
              id: groupAccountId(email),
              name: email,
              role: '그룹, 구성원 모름',
              external: isExternal(email),
            )..groups.add(gid),
          );
          granteeType = 'group';
          grantee = gid;
          via = '그룹 공유';
          externalUser = isExternal(email);
        case 'domain':
          final d = p['domain'] as String;
          final gid = domainGroupId(d);
          groups.putIfAbsent(gid, () => Group(id: gid, name: '$d 의 모든 계정'));
          granteeType = 'group';
          grantee = gid;
          via = p['discoverable'] == true ? '도메인 공개' : '도메인 링크 공유';
        case 'anyone':
          groups.putIfAbsent(
            anyoneGroupId,
            () => const Group(id: anyoneGroupId, name: '링크를 아는 누구나'),
          );
          accounts.putIfAbsent(
            anyoneAccountId,
            () => _AccountDraft(
              id: anyoneAccountId,
              name: '링크를 아는 누구나',
              role: '로그인 없이 열람',
              external: true,
            ),
          );
          granteeType = 'group';
          grantee = anyoneGroupId;
          via = p['discoverable'] == true ? '인터넷 공개' : '링크 공유';
        default:
          continue;
      }
      final facts = GrantFacts(
        via: type,
        edit: edit,
        externalUser: externalUser,
        grade: grade,
        daysSinceModified: idle,
      );
      final expires = p['expires'] as String?;
      final from = (p['from'] as Map<String, dynamic>?)?['name'] as String?;
      // 소유자는 회수할 수 없고, 만료일이 걸린 권한은 때가 되면 스스로 닫힙니다.
      final rule = role == 'owner' || expires != null
          ? null
          : cleanupRules.where((r) => r.test(facts)).firstOrNull;
      grants.add(
        Grant(
          id: 'p${grants.length + 1}',
          resource: id,
          granteeType: granteeType,
          grantee: grantee,
          level: edit ? 'edit' : 'view',
          reason: [
            '$via, ${_roleLabel(role)}',
            // 정리하려면 이 파일이 아니라 그 폴더의 공유를 고쳐야 합니다.
            if (from != null) "폴더 '$from' 공유에서 내려옴",
            if (expires != null) '${_date(DateTime.parse(expires))} 만료',
          ].join(', '),
          lastAccessDays: null,
          cleanupReason: rule?.reason,
          fixed: role == 'owner',
        ),
      );
    }
  }

  // 도메인 공유와 링크 공유는 해당하는 모든 계정에 적용됩니다.
  for (final a in accounts.values) {
    if (groups.containsKey(anyoneGroupId)) a.groups.add(anyoneGroupId);
    final d = a.id.contains('@') ? a.id.split('@').last : null;
    if (d != null && groups.containsKey(domainGroupId(d))) {
      a.groups.add(domainGroupId(d));
    }
  }

  final data = OrgData(
    org: Org(
      name: domain ?? '${myName.isEmpty ? me : myName}의 드라이브',
      kind: '내 드라이브 스캔',
      eventEnded: '',
      today: _date(scannedAt),
      classificationSource: '열 이름과 값의 모양으로 분류 (드라이브 스캔)',
    ),
    groups: groups.values.toList(),
    accounts: [for (final a in accounts.values) a.build()],
    resources: resources,
    grants: grants,
  );
  return ScanImport(
    data,
    ImportReport(
      files: files.length,
      resources: resources.length,
      hiddenSharing: hidden,
      unknownRecords: unknown,
      skipped: skipped,
      complete: j['complete'] as bool,
      notes: (j['notes'] as List).cast<String>(),
      foundByValue: foundByValue,
      foundByLlm: foundByLlm,
      clearedByLlm: clearedByLlm,
      changedByLlm: changedByLlm,
      regradedByLlm: regradedByLlm,
      classifier: classifier == null ? null : classifier['model'] as String?,
      since: _changes(j['since'] as Map<String, dynamic>?, gradeOf, isExternal),
    ),
  );
}

/// 파일 하나의 개인정보 종류와 행 수.
/// 시트·CSV 는 열 이름과 값의 모양을, 그 밖의 파일은 파일 이름을 봅니다.
/// [useLlm] 이 참이고 표에 LLM 판단(llm)이 적혀 있으면, 그 열의 이름은 낱말 규칙 대신 LLM 판단으로 읽습니다.
/// 값의 모양(patterns)은 어느 쪽이든 그대로 씁니다.
_Found _find(
  String fileName,
  List<Map<String, dynamic>>? tables, {
  bool useLlm = true,
}) {
  final found = _Found();
  if (tables == null) {
    found
      ..byFileName = piiInColumn(fileName)
      ..records = null;
    return found;
  }
  for (final t in tables) {
    var hasPii = false;
    final verdicts = <String, Map>{};
    if (useLlm) {
      for (final v in (t['llm'] as List? ?? const []).cast<Map>()) {
        final column = v['column'] as String;
        final seen = verdicts[column];
        if (seen == null) {
          verdicts[column] = v;
          continue;
        }
        // 같은 이름의 열이 여럿이면 판단을 합칩니다. 하나라도 개인정보로 읽혔으면 개인정보입니다.
        final first = (seen['kinds'] as List).isNotEmpty ? seen : v;
        verdicts[column] = {
          'column': column,
          'kinds': {...seen['kinds'] as List, ...v['kinds'] as List}.toList(),
          'why': first['why'],
        };
      }
    }
    for (final c in (t['columns'] as List).cast<String>()) {
      final byRule = piiInColumn(c);
      final verdict = verdicts[c];
      if (verdict == null) {
        if (byRule.isEmpty) continue;
        hasPii = true;
        found.byName.putIfAbsent(c, () => {}).addAll(byRule);
        continue;
      }
      final kinds = (verdict['kinds'] as List).cast<String>().toSet();
      final why = (verdict['why'] as String?) ?? '';
      if (kinds.isEmpty) {
        if (byRule.isNotEmpty) found.clearedByLlm[c] = why;
        continue;
      }
      hasPii = true;
      // 규칙도 똑같이 읽은 열은 규칙이 찾은 것으로 적고, 달라진 열만 LLM 이 읽은 것으로 적습니다.
      if (kinds.length == byRule.length && kinds.containsAll(byRule)) {
        found.byName.putIfAbsent(c, () => {}).addAll(kinds);
      } else {
        found.byLlm[c] = (kinds, why);
      }
    }
    for (final p in (t['patterns'] as List? ?? const []).cast<Map>()) {
      hasPii = true;
      final column = p['column'] as String;
      final type = p['type'] as String;
      // 열 이름이 이미 말해 준 종류는 다시 적지 않습니다.
      if (found.byName[column]?.contains(type) ?? false) continue;
      if (found.byLlm[column]?.$1.contains(type) ?? false) continue;
      found.byValue.putIfAbsent(column, () => {})[type] = (
        p['hits'] as int,
        p['of'] as int,
      );
    }
    if (!hasPii) continue;
    final n = t['records'] as int?;
    if (n == null) {
      found.records = null;
    } else if (found.records != null) {
      found.records = found.records! + n;
    }
    if (t['approx'] == true) found.approx = true;
  }
  return found;
}

ScanChanges? _changes(
  Map<String, dynamic>? since,
  Map<String, Grade> gradeOf,
  bool Function(String email) isExternal,
) {
  if (since == null) return null;
  final opened = [
    for (final o in (since['opened'] as List).cast<Map<String, dynamic>>())
      () {
        final type = o['type'] as String;
        final who = o['who'] as String?;
        final grade = gradeOf[o['id']] ?? Grade.none;
        final role = _roleLabel(o['role'] as String);
        final outside =
            type == 'anyone' ||
            ((type == 'user' || type == 'group') && isExternal(who ?? ''));
        return ShareChange(
          resource: o['name'] as String,
          who: switch (type) {
            'anyone' => '링크를 아는 누구나',
            'domain' => '$who 의 모든 계정',
            _ => who ?? '',
          },
          detail: o['was'] != null
              ? '${_roleLabel(o['was'] as String)}에서 $role${role == '편집' || role == '댓글' ? '으로' : '로'} 바뀜'
              : o['newFile'] == true
              ? '새 파일, $role 권한'
              : '$role 권한이 생김',
          grade: grade,
          risky: outside && grade != Grade.none,
        );
      }(),
  ];
  // 위험한 것 먼저, 그 안에서는 민감한 자료 먼저. 같은 것끼리는 스캔 순서를 지킵니다.
  final order = {for (var i = 0; i < opened.length; i++) opened[i]: i};
  opened.sort((a, b) {
    final r = (b.risky ? 1 : 0).compareTo(a.risky ? 1 : 0);
    if (r != 0) return r;
    final g = a.grade.index.compareTo(b.grade.index);
    return g != 0 ? g : order[a]!.compareTo(order[b]!);
  });
  return ScanChanges(
    previous: _date(DateTime.parse(since['scannedAt'] as String)),
    opened: opened,
    openedTotal: since['openedTotal'] as int,
    closedTotal: since['closedTotal'] as int,
  );
}

class _AccountDraft {
  _AccountDraft({
    required this.id,
    required this.name,
    required this.role,
    required this.external,
  });
  final String id, name, role;
  final bool external;
  final groups = <String>{};

  Account build() => Account(
    id: id,
    name: name,
    role: role,
    groups: groups.toList(),
    external: external,
  );
}

/// 낱말 끝의 받침에 맞춰 '로' 또는 '으로'를 붙입니다. 받침이 없거나 ㄹ 이면 '로'입니다.
String _withRo(String word) {
  if (word.isEmpty) return word;
  final last = word.codeUnitAt(word.length - 1);
  if (last < 0xAC00 || last > 0xD7A3) return '$word(으)로';
  final tail = (last - 0xAC00) % 28;
  return tail == 0 || tail == 8 ? '$word로' : '$word으로';
}

String _rationale(_Found found, Map<String, dynamic> f) {
  final parts = <String>[];
  if (found.byName.isNotEmpty) {
    final cols = found.byName.keys.map((c) => "'$c'").join(', ');
    parts.add('열 이름 $cols 에서 개인정보 항목을 찾았습니다.');
  }
  for (final e in found.byLlm.entries) {
    final (kinds, why) = e.value;
    final labels = (kinds.toList()..sort()).map(piiLabel).join(', ');
    parts.add(
      "'${e.key}' 열은 AI 가 ${_withRo(labels)} 읽었습니다"
      '${why.isEmpty ? '.' : ' ($why).'}',
    );
  }
  for (final e in found.clearedByLlm.entries) {
    parts.add(
      "'${e.key}' 열은 AI 가 개인정보가 아니라고 읽었습니다"
      '${e.value.isEmpty ? '.' : ' (${e.value}).'}',
    );
  }
  for (final e in found.byValue.entries) {
    for (final t in e.value.entries) {
      final (hits, of) = t.value;
      parts.add(
        "'${e.key}' 열은 이름에는 드러나지 않지만 값의 모양이 ${piiLabel(t.key)}입니다 "
        '(표본 $of행 중 $hits행).',
      );
    }
  }
  if (parts.isNotEmpty) {
    if (found.records == null) parts.add('행 수는 알 수 없어 0건으로 셉니다.');
    if (found.approx) parts.add('행 수는 파일 크기로 어림한 값입니다.');
    return parts.join(' ');
  }
  if (found.byFileName.isNotEmpty) {
    return '파일 이름에 개인정보 항목이 들어 있습니다. 내용은 읽지 않아 행 수는 0건으로 셉니다.';
  }
  return switch (f['tablesNote']) {
    'unsupported' => '엑셀 파일이라 열 이름을 읽지 못했습니다. 구글 시트로 변환하면 읽습니다.',
    'error' => '열 이름을 읽지 못했습니다.',
    'limit' => '시트가 많아 최근에 고친 것부터 읽었고, 이 파일은 열 이름을 읽지 않았습니다.',
    _ => '열 이름, 값의 모양, 파일 이름에서 개인정보 항목을 찾지 못했습니다.',
  };
}

String _roleLabel(String role) => switch (role) {
  'owner' => '소유',
  'organizer' || 'fileOrganizer' => '관리',
  'writer' => '편집',
  'commenter' => '댓글',
  _ => '보기',
};

String _date(DateTime t) {
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)}';
}
