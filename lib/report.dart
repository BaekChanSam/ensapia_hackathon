/// 리허설 리포트에 들어가는 내용 계산과 복사용 문구.
///
/// 화면(ui/report_page.dart)과 복사 버튼이 같은 값을 쓰도록 여기서 한 번만 계산합니다.
library;

import 'dart:convert';

import 'exposure.dart';
import 'labels.dart';
import 'models.dart';
import 'scan_import.dart' show ImportReport, anyoneGroupId, isSharingScope;

/// 훈련 메일 체험에서 고른 행동.
enum TrainingChoice { clicked, reported }

String trainingLabel(TrainingChoice? c) => switch (c) {
  TrainingChoice.clicked => '링크를 눌렀습니다',
  TrainingChoice.reported => '의심 메일로 신고했습니다',
  null => '체험하지 않았습니다',
};

class AccountChange {
  const AccountChange(this.account, this.before, this.after);

  final Account account;
  final ExposureSummary before;
  final ExposureSummary after;
}

class RehearsalReport {
  RehearsalReport({
    required this.data,
    required this.account,
    required this.before,
    required this.after,
    required this.revokedGrants,
    required this.remainingHigh,
    required this.remainingCandidates,
    required this.accountChanges,
    required this.orgBefore,
    required this.orgAfter,
    required this.training,
    required this.revokedTotal,
    required this.open,
    required this.toCut,
    required this.afterAll,
  });

  final OrgData data;
  final Account account;
  final ExposureSummary before;
  final ExposureSummary after;

  /// 이 계정에 닿는 권한 중 회수했다고 가정한 것.
  final List<Grant> revokedGrants;

  /// 정리 뒤에도 이 계정으로 열리는 민감 등급 높음 자료.
  final List<Resource> remainingHigh;

  /// 이 계정에 닿는 정리 후보 중 아직 회수하지 않은 것.
  final List<Grant> remainingCandidates;

  /// 모든 계정의 전후 요약(회수 전 레코드가 많은 순).
  final List<AccountChange> accountChanges;

  final OrgSummary orgBefore;
  final OrgSummary orgAfter;
  final TrainingChoice? training;

  /// 조직 전체에서 회수했다고 가정한 권한 수.
  final int revokedTotal;

  /// 지금 이 계정으로 열리는 자료(위험도 높은 순, 같으면 레코드가 많은 순).
  final List<Resource> open;

  /// 실제로 끊어야 할 권한: 화면에서 꺼 본 것과 아직 남은 정리 후보. 화면에서 끈 것도 드라이브에는 그대로 있습니다.
  final List<Grant> toCut;

  /// [toCut] 을 모두 끊은 뒤의 요약.
  final ExposureSummary afterAll;
}

RehearsalReport buildReport(
  OrgData data,
  Account account, {
  Set<String> revoked = const {},
  TrainingChoice? training,
}) {
  final beforeE = computeExposure(data, account);
  final afterE = computeExposure(data, account, revoked: revoked);
  final mine = grantsFor(data, account);
  final remainingHigh = [
    for (final id in afterE.resourceIds)
      if (gradeFor(data.resource(id).piiTypes) == Grade.high) data.resource(id),
  ]..sort((a, b) => b.records.compareTo(a.records));
  final toCut = [
    for (final g in mine)
      if (revoked.contains(g.id) || g.isCleanupCandidate) g,
  ];
  final open = [for (final id in beforeE.resourceIds) data.resource(id)]
    ..sort((a, b) {
      final g = gradeFor(a.piiTypes).index
          .compareTo(gradeFor(b.piiTypes).index);
      return g != 0 ? g : b.records.compareTo(a.records);
    });
  final changes = [
    for (final a in data.accounts)
      AccountChange(
        a,
        summarize(data, computeExposure(data, a)),
        summarize(data, computeExposure(data, a, revoked: revoked)),
      ),
  ]..sort((x, y) => y.before.records.compareTo(x.before.records));

  return RehearsalReport(
    data: data,
    account: account,
    before: summarize(data, beforeE),
    after: summarize(data, afterE),
    revokedGrants: [
      for (final g in mine)
        if (revoked.contains(g.id)) g,
    ],
    remainingHigh: remainingHigh,
    remainingCandidates: [
      for (final g in mine)
        if (g.isCleanupCandidate && !revoked.contains(g.id)) g,
    ],
    accountChanges: changes,
    orgBefore: summarizeOrg(data),
    orgAfter: summarizeOrg(data, revoked: revoked),
    training: training,
    revokedTotal: data.grants.where((g) => revoked.contains(g.id)).length,
    open: open,
    toCut: toCut,
    afterAll: summarize(
      data,
      computeExposure(
        data,
        account,
        revoked: {...revoked, for (final g in toCut) g.id},
      ),
    ),
  );
}

/// 그룹 이름. 링크 공유("링크를 아는 누구나")와 도메인 공유는 사람이 속한 그룹이 아니라 "그룹"을 붙이지 않습니다.
String groupLabel(OrgData data, String groupId) => isSharingScope(groupId)
    ? data.group(groupId).name
    : '${data.group(groupId).name} 그룹';

/// 권한이 누구에게 열려 있는지 한 줄로.
String granteeText(OrgData data, Grant g) => g.isGroup
    ? groupLabel(data, g.grantee)
    : '${data.account(g.grantee).name} 개인 권한';

/// 자료에 든 정보의 종류에 따른 묶음. 같은 종류의 자료는 이유와 할 일이 같으므로 한 번만 적습니다.
/// 자료에 여러 종류가 함께 있으면 위에 적힌 것(더 위험한 것)으로 묶습니다.
class RiskKind {
  const RiskKind(this.kinds, this.title, this.why, this.advice);

  /// 이 묶음에 드는 개인정보 종류. 비어 있으면 "나머지"입니다.
  final Set<String> kinds;
  final String title;
  final String why;
  final String advice;
}

const riskKinds = <RiskKind>[
  RiskKind(
    {'credential'},
    '비밀번호가 적힌 자료',
    '이 자료를 본 사람은 적힌 비밀번호로 다른 계정에도 로그인할 수 있습니다.',
    '문서에서 비밀번호를 지우고, 적혀 있던 비밀번호는 모두 바꾸세요.',
  ),
  RiskKind(
    {'rrn'},
    '주민등록번호가 든 자료',
    '주민등록번호는 바꾸기 어려워서, 한 번 새면 남의 이름으로 가입하거나 돈을 빌리는 데 오래 쓰일 수 있습니다.',
    '주민등록번호 열을 지우세요. 그 일이 이미 끝났다면 파일을 통째로 지우는 것이 가장 안전합니다.',
  ),
  RiskKind(
    {'account'},
    '계좌번호가 든 자료',
    '이름과 계좌번호가 함께 있으면 아는 사람인 척 송금을 요구하는 사기에 쓰일 수 있습니다.',
    '지급이나 정산이 끝났으면 계좌번호 열을 지우세요.',
  ),
  RiskKind(
    {'health'},
    '건강 정보가 든 자료',
    '건강 정보는 알려지면 당사자가 차별이나 불이익을 겪을 수 있습니다.',
    '꼭 봐야 하는 담당자만 남기고, 행사나 학기가 끝나면 지우세요.',
  ),
  RiskKind(
    {'counsel', 'family', 'belief'},
    '상담 내용이나 가정 형편처럼 민감한 사정이 든 자료',
    '당사자가 남에게 알려지기를 가장 꺼리는 정보입니다.',
    '담당자만 볼 수 있게 하고, 다른 명단과 같은 폴더에 두지 마세요.',
  ),
  RiskKind(
    {'address'},
    '집 주소가 든 자료',
    '이름과 집 주소가 함께 있으면 찾아오거나 본인인 척 속이는 데 쓰일 수 있습니다.',
    '주소가 더 필요 없으면 주소 열을 지우고, 필요하면 담당자만 보게 하세요.',
  ),
  RiskKind(
    {'photo', 'signature'},
    '얼굴 사진이나 서명이 든 자료',
    '얼굴 사진과 서명은 본인을 흉내 내거나 합성물을 만드는 데 쓰일 수 있습니다.',
    '원본은 담당자만 보게 하고, 쓰지 않는 것은 지우세요.',
  ),
  RiskKind(
    {'phone', 'email', 'snsId'},
    '연락처가 든 명단',
    '연락처 목록은 광고 문자, 가짜 링크 문자, 사칭 전화에 쓰입니다.',
    '지금 쓰는 명단이 아니면 지우고, 쓰는 명단은 필요한 사람만 보게 하세요.',
  ),
  RiskKind(
    {},
    '이름이나 소속 정도만 든 자료',
    '이 정보만으로 큰 피해가 생기기는 어렵습니다. 다만 다른 명단과 합쳐지면 누가 어디 소속인지 알려 주는 단서가 됩니다.',
    '급하게 할 일은 없습니다. 조직 밖 사람과 공유할 때만 한 번 더 확인하세요.',
  ),
];

/// 자료가 드는 묶음. 개인정보가 없으면 null.
RiskKind? riskKindOf(List<String> piiTypes) => piiTypes.isEmpty
    ? null
    : riskKinds.firstWhere(
        (k) => k.kinds.isEmpty || piiTypes.any(k.kinds.contains),
      );

final _fromFolder = RegExp("폴더 '(.+)' 공유에서 내려옴");

/// 권한 한 건을 실제로 끊는 방법. 드라이브 스캔이면 누르는 순서를 적습니다.
String howToCut(OrgData d, Grant g) {
  final who = g.isGroup ? d.group(g.grantee).name : d.account(g.grantee).name;
  if (d.org.isSample) return '이 자료의 공유 설정에서 $who의 권한을 빼세요.';
  final folder = _fromFolder.firstMatch(g.reason)?.group(1);
  final where = folder == null
      ? '파일을 열고'
      : "이 공유는 '$folder' 폴더에서 내려온 것입니다. 파일이 아니라 그 폴더를 열고";
  return g.isGroup && isSharingScope(g.grantee)
      ? "$where 오른쪽 위 '공유'를 누른 뒤, '일반 액세스'를 '제한됨'으로 바꾸세요."
      : "$where 오른쪽 위 '공유'를 누른 뒤, $who 옆의 권한을 눌러 '액세스 권한 삭제'를 고르세요.";
}

/// 자료 안에 무엇이 몇 건 들어 있는지.
String insideText(Resource x) => x.piiTypes.isEmpty
    ? '개인정보 없음'
    : '${x.piiTypes.map(piiLabel).join(', ')} ${formatNumber(x.records)}건';

/// 같은 종류의 자료 묶음.
class GuideGroup {
  GuideGroup(this.kind);
  final RiskKind kind;
  final items = <GuideItem>[];
  String get title => '${kind.title} ${formatNumber(items.length)}개';
}

class GuideItem {
  const GuideItem(this.resource, this.grade, {required this.cut});
  final Resource resource;
  final Grade grade;

  /// 공유도 끊어야 하는 자료인지.
  final bool cut;
}

/// 공유를 끊어야 하는 자료 하나와 끊을 권한들.
class GuideCut {
  GuideCut(this.resource);
  final Resource resource;
  final grants = <GuideCutGrant>[];
}

class GuideCutGrant {
  const GuideCutGrant(this.who, this.why, this.how);
  final String who;

  /// 끊어야 하는 이유. 링크 공유는 묶음 설명에서 한 번만 말하므로 null 입니다.
  final String? why;
  final String how;
}

/// 리포트에 적는 글. 화면, PDF, 복사용 글이 모두 이것을 그대로 옮깁니다.
///
/// 보안을 잘 모르는 사람이 읽고 바로 움직일 수 있게 "무엇이 열리는지, 왜 위험한지, 무엇을 하면 되는지" 순서로 적습니다.
class ReportGuide {
  ReportGuide({
    required this.title,
    required this.lead,
    required this.groups,
    required this.plain,
    required this.cuts,
    required this.cutIntro,
    required this.notes,
  });

  final String title;
  final String lead;
  final List<GuideGroup> groups;

  /// 개인정보가 없어 그대로 두어도 되는 자료.
  final List<Resource> plain;
  final List<GuideCut> cuts;
  final String cutIntro;
  final List<String> notes;

  int get piiCount => groups.fold(0, (n, g) => n + g.items.length);
  String get groupsTitle => '이 계정으로 열리는 개인정보 자료 ${formatNumber(piiCount)}개';
  String get cutsTitle => '공유를 끊어야 하는 자료 ${formatNumber(cuts.length)}개';
  String? get plainText => plain.isEmpty
      ? null
      : '개인정보가 없어 그대로 두어도 되는 자료 ${formatNumber(plain.length)}개: '
            '${plain.map((x) => x.name).join(', ')}';

  static const ways =
      '계정은 여러 방법으로 넘어갈 수 있습니다. 구글인 척하는 가짜 로그인 메일에 비밀번호를 입력하거나, '
      '다른 사이트에서 샌 비밀번호를 여기서도 쓰고 있거나, 로그인해 둔 휴대폰이나 노트북을 잃어버리거나, '
      '공용 컴퓨터에서 로그아웃하지 않은 경우입니다.';
  static const groupsIntro = '들어 있는 정보가 같은 자료끼리 묶었습니다. 위험한 것부터입니다.';
  static const accountTitle = '계정 자체를 지키세요';
  static const accountIntro = '공유를 정리해도, 이 계정이 주인인 자료는 계정이 뚫리면 그대로 열립니다.';
  static const accountTips = [
    '구글 계정의 2단계 인증을 켜세요. 비밀번호가 새도 휴대폰 확인 없이는 로그인할 수 없게 됩니다. 구글 계정 관리의 보안 메뉴에 있습니다.',
    '다른 사이트와 같은 비밀번호를 쓰고 있다면 바꾸세요.',
    '메일로 온 링크에서 비밀번호를 입력하라고 하면, 주소가 진짜 구글인지 먼저 확인하세요.',
  ];
  static const notesTitle = '이 결과를 읽을 때';
}

/// [scan] 은 드라이브 스캔을 올렸을 때의 읽기 결과입니다.
ReportGuide buildGuide(RehearsalReport r, {ImportReport? scan}) {
  final d = r.data;

  final cutBy = <String, GuideCut>{};
  var anyLink = false;
  for (final g in r.toCut) {
    final link = g.isGroup && g.grantee == anyoneGroupId;
    anyLink = anyLink || link;
    final reason = g.cleanupReason ?? '화면에서 끊어 보기로 고른 권한입니다';
    cutBy
        .putIfAbsent(g.resource, () => GuideCut(d.resource(g.resource)))
        .grants
        .add(
          GuideCutGrant(
            g.isGroup ? groupLabel(d, g.grantee) : d.account(g.grantee).name,
            link
                ? null
                : (RegExp(r'[.!?]$').hasMatch(reason) ? reason : '$reason.'),
            howToCut(d, g),
          ),
        );
  }

  final byKind = <RiskKind, GuideGroup>{};
  for (final x in r.open) {
    final kind = riskKindOf(x.piiTypes);
    if (kind == null) continue;
    byKind
        .putIfAbsent(kind, () => GuideGroup(kind))
        .items
        .add(GuideItem(x, gradeFor(x.piiTypes), cut: cutBy.containsKey(x.id)));
  }

  final lead = StringBuffer(
    '이 계정이 해킹되거나 비밀번호가 남에게 넘어가면, 그 사람은 자료 ${formatNumber(r.before.resources)}개를 열어 '
    '개인정보 ${formatNumber(r.before.records)}건을 볼 수 있습니다.',
  );
  if (cutBy.isNotEmpty) {
    lead.write(
      ' 아래에 적힌 자료 ${formatNumber(cutBy.length)}개의 공유를 끊으면 '
      '${r.afterAll.records == r.before.records ? '다른 사람에게 열린 길이 닫힙니다.' : '${formatNumber(r.afterAll.records)}건으로 줄어듭니다.'}',
    );
  }

  return ReportGuide(
    title: '${r.account.name} 계정 점검 결과',
    lead: '$lead',
    groups: [for (final k in riskKinds) ?byKind[k]],
    plain: [
      for (final x in r.open)
        if (!x.hasPii) x,
    ],
    cuts: cutBy.values.toList(),
    cutIntro:
        '필요 이상으로 열려 있는 자료입니다. 하나에 1분이면 끝납니다.'
        '${anyLink ? " '링크를 아는 누구나'에게 열린 자료는 주소만 알면 로그인하지 않아도 누구나 볼 수 있습니다. 주소는 단체방이나 메일로 한 번 퍼지면 누가 갖고 있는지 알 수 없습니다." : ''}',
    notes: [
      '이 문서는 공유 설정을 보고 "열 수 있는 범위"를 계산한 것입니다. 누가 실제로 열어 봤다는 뜻이 아닙니다.',
      'Riscope 는 드라이브의 공유를 바꾸지 않습니다. 위에 적힌 일은 드라이브에서 직접 해야 합니다.',
      '건수는 자료의 줄 수를 더한 것이라, 같은 사람이 여러 자료에 있으면 여러 번 셉니다.',
      '위험도는 스스로 점검하기 위한 기준이며 법적 판단이 아닙니다.',
      if (d.org.isSample)
        '여기 나온 조직, 계정, 자료는 모두 꾸며 낸 예시입니다.'
      else
        '스캔은 파일 이름, 공유 대상, 표의 열 이름만 읽었습니다. 칸 안의 내용은 저장하지 않았습니다.',
      if (scan?.classifier != null)
        '열 이름에 어떤 정보가 들어 있을지는 AI 가 읽어 판단했습니다.',
      if (scan != null && scan.hiddenSharing > 0)
        '공유 현황을 볼 수 없던 자료 ${formatNumber(scan.hiddenSharing)}개는 주인만 볼 수 있다고 보고 셌습니다.',
    ],
  );
}

/// 메신저나 메일에 붙여 넣을 수 있는 글자만으로 된 리포트.
String reportText(RehearsalReport r, {ImportReport? scan}) {
  final g = buildGuide(r, scan: scan);
  final b = StringBuffer()
    ..writeln('[${g.title}]')
    ..writeln()
    ..writeln(g.lead)
    ..writeln(ReportGuide.ways)
    ..writeln()
    ..writeln('■ ${g.groupsTitle}');
  if (g.groups.isEmpty) b.writeln('이 계정으로 열리는 개인정보 자료가 없습니다.');
  for (final group in g.groups) {
    b
      ..writeln()
      ..writeln('▶ ${group.title}')
      ..writeln('왜 위험한가: ${group.kind.why}')
      ..writeln('이렇게 하세요: ${group.kind.advice}');
    for (final i in group.items) {
      b.writeln(
        '- ${i.resource.name} (${insideText(i.resource)}, 위험도 ${gradeLabel(i.grade)})'
        '${i.cut ? ' → 공유도 끊으세요' : ''}',
      );
    }
  }
  if (g.plainText case final t?) {
    b
      ..writeln()
      ..writeln(t);
  }
  if (g.cuts.isNotEmpty) {
    b
      ..writeln()
      ..writeln('■ ${g.cutsTitle}')
      ..writeln(g.cutIntro);
    var n = 0;
    for (final c in g.cuts) {
      b
        ..writeln()
        ..writeln('${++n}. ${c.resource.name}');
      for (final x in c.grants) {
        b.writeln('- 열려 있는 대상: ${x.who}');
        if (x.why != null) b.writeln('- 끊어야 하는 이유: ${x.why}');
        b.writeln('- 끊는 방법: ${x.how}');
      }
      if (c.resource.link case final link?) b.writeln('- 파일 주소: $link');
    }
  }
  b
    ..writeln()
    ..writeln('■ ${ReportGuide.accountTitle}')
    ..writeln(ReportGuide.accountIntro);
  for (final t in ReportGuide.accountTips) {
    b.writeln('- $t');
  }
  b
    ..writeln()
    ..writeln('■ ${ReportGuide.notesTitle}');
  for (final n in g.notes) {
    b.writeln('- $n');
  }
  return b.toString();
}

/// 로고 표식. 앱의 RiscopeMark(ui/common.dart)와 같은 모양입니다.
const _markPath =
    'M47 4 C58 4 65 10 65 19 C65 30 53 33 50 42 C48 50 53 57 62 56 C71 55 75 45 85 45 '
    'C92 45 96 50 96 55 C94 79 75 96 50 96 C25 96 4 76 4 50 C4 25 22 4 47 4 Z';

const _marginText =
    'font-family:Pretendard,"Apple SD Gothic Neo",sans-serif;font-size:8.5pt;color:#666';

String _e(Object? v) => const HtmlEscape().convert('$v');

/// PDF 로 저장할 결과 문서(A4). [buildGuide] 의 글을 그대로 옮깁니다. [fonts] 는 글꼴 파일이 있는 주소입니다.
///
/// 첫 쪽 왼쪽 위에 로고를, 쪽마다 왼쪽 아래에 만든 날짜([made])와 오른쪽 아래에 쪽 번호를 찍습니다.
/// 날짜와 쪽 번호는 쪽 여백 상자(@page 의 @bottom-left 등)에 적습니다. 문서가 여백 상자를 쓰면
/// 크롬은 자기가 붙이는 머리글·바닥글(날짜, 제목, 주소)을 찍지 않습니다.
String reportHtml(
  RehearsalReport r, {
  ImportReport? scan,
  DateTime? made,
  String fonts = 'assets/assets/fonts/',
}) {
  final day = made ?? DateTime.now();
  final madeOn =
      '${day.year}-${'${day.month}'.padLeft(2, '0')}-${'${day.day}'.padLeft(2, '0')}';
  final g = buildGuide(r, scan: scan);

  final groups = StringBuffer();
  for (final group in g.groups) {
    groups.write(
      '<div class="grp"><h3>${_e(group.title)}</h3>'
      '<dl><dt>왜 위험한가</dt><dd>${_e(group.kind.why)}</dd>'
      '<dt>이렇게 하세요</dt><dd>${_e(group.kind.advice)}</dd></dl><table>',
    );
    for (final i in group.items) {
      groups.write(
        '<tr><td>${_e(i.resource.name)}</td><td>${_e(insideText(i.resource))}</td>'
        '<td>위험도 ${gradeLabel(i.grade)}</td>'
        '<td>${i.cut ? '<b>공유도 끊으세요</b>' : ''}</td></tr>',
      );
    }
    groups.write('</table></div>');
  }

  final cuts = StringBuffer();
  var n = 0;
  for (final c in g.cuts) {
    final x = c.resource;
    cuts.write(
      '<div class="todo"><h3>${++n}. ${_e(x.name)}'
      '${x.hasPii ? '<span class="small"> ${_e(insideText(x))}</span>' : ''}</h3><dl>',
    );
    for (final t in c.grants) {
      cuts.write(
        '<dt>열려 있는 대상</dt><dd>${_e(t.who)}</dd>'
        '${t.why == null ? '' : '<dt>끊어야 하는 이유</dt><dd>${_e(t.why)}</dd>'}'
        '<dt>끊는 방법</dt><dd>${_e(t.how)}</dd>',
      );
    }
    cuts.write(
      '${x.link == null ? '' : '<dt>파일 주소</dt><dd class="small">${_e(x.link)}</dd>'}</dl></div>',
    );
  }

  String section(String title, String body) => '<h2>${_e(title)}</h2>$body';
  String list(Iterable<String> items) =>
      '<ul>${items.map((t) => '<li>${_e(t)}</li>').join()}</ul>';

  return '<!doctype html><html lang="ko"><head><meta charset="utf-8">'
      '<meta name="color-scheme" content="light only">'
      '<title>${_e('Riscope 점검 결과 ${r.account.name} $madeOn')}</title><style>'
      '@font-face{font-family:Pretendard;font-weight:400;src:url(${fonts}Pretendard-Regular.otf)}'
      '@font-face{font-family:Pretendard;font-weight:600;src:url(${fonts}Pretendard-SemiBold.otf)}'
      '@font-face{font-family:Pretendard;font-weight:700;src:url(${fonts}Pretendard-Bold.otf)}'
      '@font-face{font-family:DynaPuff;font-weight:400 700;src:url(${fonts}DynaPuff-Variable.ttf)}'
      '@page{size:A4;margin:16mm 16mm 20mm;'
      '@top-left{content:""}@top-center{content:""}@top-right{content:""}@bottom-center{content:""}'
      '@bottom-left{content:"$madeOn";$_marginText}'
      '@bottom-right{content:counter(page) " / " counter(pages);$_marginText}}'
      '*{box-sizing:border-box}'
      'html{background:#fff;color-scheme:light only}'
      'body{margin:0;background:#fff;font-family:Pretendard,"Apple SD Gothic Neo","Malgun Gothic",sans-serif;'
      'font-size:10.5pt;line-height:1.6;color:#111;word-break:keep-all;overflow-wrap:anywhere;'
      '-webkit-print-color-adjust:exact;print-color-adjust:exact}'
      '.ph{display:flex;align-items:center;gap:5pt;margin:0 0 22pt}'
      '.ph svg{width:15pt;height:15pt}'
      '.ph span{font-family:DynaPuff;font-weight:560;font-size:13pt;line-height:1}'
      'h1{font-size:21pt;font-weight:700;letter-spacing:-.02em;line-height:1.25;margin:0}'
      '.lead{font-size:12pt;font-weight:600;line-height:1.55;margin:14pt 0 0;padding:12pt 0;'
      'border-top:1.5pt solid #111;border-bottom:.5pt solid #bbb}'
      '.lead p{margin:0}.lead .ways{font-size:10.5pt;font-weight:400;color:#444;line-height:1.6;margin-top:6pt}'
      'h2{font-size:13pt;font-weight:700;margin:24pt 0 4pt;break-after:avoid}'
      'h3{font-size:11pt;font-weight:700;margin:0 0 4pt;break-after:avoid}'
      'p{margin:0 0 3pt}.intro{color:#444;margin:0 0 6pt}'
      'dl{display:grid;grid-template-columns:86pt 1fr;gap:2pt 0;margin:0}'
      'dt{color:#555}dd{margin:0}'
      '.grp{padding:10pt 0 4pt;border-top:.5pt solid #bbb}'
      'table{width:100%;border-collapse:collapse;margin-top:5pt}'
      'td{text-align:left;vertical-align:top;padding:4pt 10pt 4pt 0;border-top:.5pt solid #e4e4e4;font-size:10pt}'
      'td:first-child{width:36%;font-weight:600}td:nth-child(2){width:32%;color:#444}'
      'td:nth-child(3){width:14%;color:#444;white-space:nowrap}td:last-child{padding-right:0;white-space:nowrap}'
      'tr,.todo,.sec{break-inside:avoid}'
      'b{font-weight:600}'
      '.small{color:#666;font-size:8.5pt;font-weight:400;line-height:1.45}'
      '.todo{padding:9pt 0;border-top:.5pt solid #bbb}'
      'ul{margin:0;padding-left:14pt}li{margin:2pt 0}'
      '</style></head><body>'
      '<div class="ph"><svg viewBox="0 0 100 100"><path d="$_markPath"/></svg><span>Riscope</span></div>'
      '<h1>${_e(g.title)}</h1>'
      '<div class="lead"><p>${_e(g.lead)}</p><p class="ways">${_e(ReportGuide.ways)}</p></div>'
      '${section(g.groupsTitle, g.groups.isEmpty ? '<p class="intro">이 계정으로 열리는 개인정보 자료가 없습니다.</p>' : '<p class="intro">${_e(ReportGuide.groupsIntro)}</p>$groups')}'
      '${g.plainText == null ? '' : '<p class="small" style="margin-top:8pt">${_e(g.plainText)}</p>'}'
      '${g.cuts.isEmpty ? '' : section(g.cutsTitle, '<p class="intro">${_e(g.cutIntro)}</p>$cuts')}'
      '<div class="sec">${section(ReportGuide.accountTitle, '<p class="intro">${_e(ReportGuide.accountIntro)}</p>${list(ReportGuide.accountTips)}')}</div>'
      '<div class="sec">${section(ReportGuide.notesTitle, list(g.notes))}</div>'
      '</body></html>';
}
