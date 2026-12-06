/// 리허설 리포트에 들어가는 내용 계산과 복사용 문구.
///
/// 화면(ui/report_page.dart)과 복사 버튼이 같은 값을 쓰도록 여기서 한 번만 계산합니다.
library;

import 'exposure.dart';
import 'labels.dart';
import 'models.dart';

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
  );
}

/// 권한이 누구에게 열려 있는지 한 줄로.
String granteeText(OrgData data, Grant g) => g.isGroup
    ? '${data.group(g.grantee).name} 그룹'
    : '${data.account(g.grantee).name} 개인 권한';

String _change(int before, int after, String unit) {
  if (before == after) return '${formatNumber(after)}$unit (변화 없음)';
  final pct = reductionText(before, after);
  return '${formatNumber(before)}$unit → ${formatNumber(after)}$unit'
      '${pct == null ? '' : ' ($pct)'}';
}

/// 메신저나 메일에 붙여 넣을 수 있는 글자만으로 된 리포트.
String reportText(RehearsalReport r) {
  final d = r.data;
  final b = StringBuffer()
    ..writeln('[데이터 유출 리허설 리포트]')
    ..writeln('${d.org.name} (${d.org.kind}) · 기준일 ${d.org.today}')
    ..writeln()
    ..writeln('■ 시나리오')
    ..writeln('${r.account.name}(${r.account.role}) 계정이 탈취된다고 가정')
    ..writeln('훈련 메일 체험: ${trainingLabel(r.training)}')
    ..writeln()
    ..writeln('■ 이 계정의 노출 범위 (권한 정리 전 → 후)')
    ..writeln(
      '- 열 수 있는 자료: ${_change(r.before.resources, r.after.resources, '개')}',
    )
    ..writeln('- 개인정보 레코드: ${_change(r.before.records, r.after.records, '건')}')
    ..writeln('- 민감 등급 높음 자료: ${_change(r.before.high, r.after.high, '개')}')
    ..writeln()
    ..writeln('■ 회수했다고 가정한 권한 ${formatNumber(r.revokedGrants.length)}건');
  if (r.revokedGrants.isEmpty) b.writeln('- 없음');
  for (final g in r.revokedGrants) {
    b.writeln(
      '- ${d.resource(g.resource).name} · ${granteeText(d, g)}'
      '${g.cleanupReason == null ? '' : ' · ${g.cleanupReason}'}',
    );
    // 드라이브 스캔이면 어디서 고치는지도 적습니다: 권한의 출처(내려온 폴더)와 파일 주소.
    if (d.resource(g.resource).link case final link?) {
      b.writeln('  ${g.reason} · $link');
    }
  }
  b
    ..writeln()
    ..writeln(
      '■ 정리 뒤에도 열리는 민감 등급 높음 자료 ${formatNumber(r.remainingHigh.length)}개',
    );
  if (r.remainingHigh.isEmpty) b.writeln('- 없음');
  for (final x in r.remainingHigh) {
    b.writeln(
      '- ${x.name} (${formatNumber(x.records)}건, '
      '${x.piiTypes.map(piiLabel).join('·')})',
    );
  }
  b
    ..writeln()
    ..writeln('■ 조직 전체 (계정 ${formatNumber(d.accounts.length)}개 기준)')
    ..writeln(
      '- 계정 하나가 탈취될 때 열리는 개인정보 레코드 평균: '
      '${_change(r.orgBefore.averageRecords, r.orgAfter.averageRecords, '건')}',
    )
    ..writeln(
      '- 민감 등급 높음 자료에 닿는 계정: '
      '${_change(r.orgBefore.accountsReachingHigh, r.orgAfter.accountsReachingHigh, '개')}',
    )
    ..writeln()
    ..writeln('■ 읽는 법')
    ..writeln('- 권한 표에서 확인되는 범위만 계산했습니다. 실제 열람이나 반출이 있었다는 뜻이 아닙니다.')
    ..writeln('- 레코드 수는 자료의 행 수 합계이며 사람 수와 다릅니다.')
    ..writeln('- 민감 등급은 자체 점검 기준이며 법적 판단이 아닙니다.')
    ..writeln(
      d.org.isSample
          ? '- 모든 조직·계정·자료는 가상 데이터입니다.'
          : '- 드라이브 스캔 결과로 계산했습니다. 공유 현황을 볼 수 없던 자료는 소유자만 셉니다.',
    );
  return b.toString();
}
