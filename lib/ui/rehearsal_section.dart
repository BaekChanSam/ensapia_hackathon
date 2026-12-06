import 'package:flutter/material.dart';

import '../attack_path.dart';
import '../exposure.dart';
import '../labels.dart';
import '../models.dart';
import '../scan_import.dart' show isSharingScope;
import 'account_panel.dart';
import 'app_shell.dart' show barHeight;
import 'breakdown_sheet.dart';
import 'common.dart';
import 'props.dart';
import 'grant_panel.dart';
import 'resource_panel.dart';
import 'stage.dart';
import 'theme.dart';

/// 무대 그림에서 빈 바닥을 잘라 낸 범위.
const stageView = Rect.fromLTRB(0.03, 0.17, 0.97, 0.92);

/// 블록 위 말풍선의 둘째 줄: 레코드 수와 가장 위험한 개인정보 종류.
String calloutBody(Resource r) {
  if (!r.hasPii) return '개인정보 없음';
  final critical = [
    for (final c in r.piiTypes)
      if (criticalPii.contains(c)) piiLabel(c),
  ];
  final what = critical.isNotEmpty
      ? critical.take(2).join(', ')
      : r.piiTypes.take(2).map(piiLabel).join(', ');
  return '${formatNumber(r.records)}건, $what';
}

/// 리허설 구간: 계정 하나가 탈취됐다고 가정하고, 열리는 범위와 정리 효과를 봅니다.
class RehearsalSection extends StatelessWidget {
  const RehearsalSection({
    super.key,
    required this.data,
    required this.layout,
    required this.account,
    required this.revoked,
    required this.onSelect,
    required this.onRevokedChanged,
    required this.onRevokeAll,
    required this.onRestoreAll,
    required this.onReport,
  });

  final OrgData data;
  final StageLayout layout;
  final Account account;
  final Set<String> revoked;
  final ValueChanged<String> onSelect;
  final void Function(String grantId, bool revoked) onRevokedChanged;
  final void Function(Iterable<String> ids) onRevokeAll;
  final VoidCallback onRestoreAll;
  final VoidCallback onReport;

  static const _shown = 4;

  @override
  Widget build(BuildContext context) {
    final before = computeExposure(data, account);
    final after = computeExposure(data, account, revoked: revoked);
    final sBefore = summarize(data, before);
    final sAfter = summarize(data, after);
    final grants = sortedGrants(data, account);
    final candidates = [
      for (final g in grants)
        if (g.isCleanupCandidate) g,
    ];
    final pending = [
      for (final g in candidates)
        if (!revoked.contains(g.id)) g.id,
    ];
    final revokedHere = grants.where((g) => revoked.contains(g.id)).length;
    final opened = sortedResources(data, before.resourceIds);
    final title = sectionTitle;

    // 링크 공유·도메인 공유는 그룹이 아니고, 그룹 계정은 자기 이름과 같은 그룹 하나뿐이라 뺍니다.
    final groups = account.groups
        .where((g) => !isSharingScope(g))
        .map((g) => data.group(g).name)
        .where((name) => name != account.name)
        .join(', ');
    final String change;
    if (sBefore.records != sAfter.records) {
      final pct = reductionText(sBefore.records, sAfter.records)!.substring(1);
      // 줄어든 비율이 1%에 못 미치면 건수로 적습니다.
      final less = pct == '0%'
          ? '${formatNumber(sBefore.records - sAfter.records)}건'
          : pct;
      change =
          '권한 ${formatNumber(revokedHere)}건을 회수해 ${formatNumber(sBefore.records)}건에서 $less 줄었습니다.';
    } else if (revokedHere > 0) {
      change = '권한 ${formatNumber(revokedHere)}건을 회수했지만 열리는 개인정보 레코드는 그대로입니다.';
    } else {
      // 회수한 것이 없을 때는 같은 자리에 이 계정이 누구인지 적습니다.
      // 스캔한 드라이브에는 그룹이 없는 계정이 많습니다. 그럴 때는 역할만 적습니다.
      change = groups.isEmpty
          ? '${account.role}${account.external ? ', 조직 외부 계정' : ''}입니다.'
          : '${account.role}, $groups 그룹 소속'
                '${account.external ? '인 조직 외부 계정' : ''}입니다.';
    }
    final scope = sAfter.high == 0
        ? '열 수 있는 자료 ${formatNumber(sAfter.resources)}개에 민감 등급 높음 자료는 없습니다.'
        : '열 수 있는 자료 ${formatNumber(sAfter.resources)}개 가운데 ${formatNumber(sAfter.high)}개가 민감 등급 높음입니다.';

    // 연 자료에 다른 계정의 비밀번호가 적혀 있으면 그 계정으로 넘어가 더 열리는 범위.
    final spread = computeSpread(data, account, revoked: revoked);
    final sSpread = summarizeSpread(data, spread);
    final wasSpreading = computeSpread(data, account);
    final bridge = _bridgeOf(data, spread);
    final takenNames = spread.takenOver.map((a) => a.name).join(', ');
    final String? spreadNote;
    if (spread.takenOver.isNotEmpty && bridge != null) {
      spreadNote =
          "'${bridge.name}'에 적힌 비밀번호로 $takenNames 계정까지 넘어가면 "
          '자료 ${formatNumber(sSpread.resources)}개, ${formatNumber(sSpread.records)}건으로 늘어납니다.';
    } else if (wasSpreading.takenOver.isNotEmpty) {
      final was = summarizeSpread(data, wasSpreading).records;
      spreadNote =
          '${wasSpreading.takenOver.map((a) => a.name).join(', ')} 계정으로 넘어가는 길이 끊겼습니다. '
          '${formatNumber(was)}건까지 번지던 범위가 ${formatNumber(sAfter.records)}건으로 줄었습니다.';
    } else {
      spreadNote = null;
    }

    // 민감 등급 높음 자료로 가는 길을 모두 끊는 가장 적은 권한 회수.
    final cut = minimumCut(data, account, {
      for (final r in data.resources)
        if (gradeFor(r.piiTypes) == Grade.high) r.id,
    }, revoked: revoked);

    StageCallout describe(String id) {
      final r = data.resource(id);
      final open = after.canOpen(id);
      final path = spread.paths[id];
      final String body;
      if (open && id == bridge?.id) {
        body = '$takenNames 계정의 비밀번호가 있습니다';
      } else if (open) {
        body = calloutBody(r);
      } else if (path != null) {
        body = '${path.last.account.name} 계정으로 넘어가면 열립니다';
      } else if (before.canOpen(id)) {
        body = '권한을 회수해 닫혔습니다';
      } else {
        body = '이 계정으로는 열리지 않습니다';
      }
      return StageCallout(
        id: id,
        title: r.name,
        body: body,
        color: open || path != null
            ? gradeFill(gradeFor(r.piiTypes))
            : inkFaint,
      );
    }

    // 지금 열려 있는 자료 가운데 가장 민감한 두 개에 말풍선을 붙여 둡니다.
    // 다른 계정으로 넘어가는 길이 있으면 그 길목이 되는 자료를 먼저 보여 줍니다.
    final sensitive = sortedResources(data, after.resourceIds);
    final pinned = [
      if (bridge != null && spread.takenOver.isNotEmpty) describe(bridge.id),
      for (final r
          in sensitive
              .where((r) => r.id != bridge?.id || spread.takenOver.isEmpty)
              .take(spread.takenOver.isEmpty ? 2 : 1))
        if (r.hasPii) describe(r.id),
    ];

    void openAccounts() => showSheet(
      context,
      (sheetContext) => AccountSheet(
        data: data,
        selectedId: account.id,
        revoked: revoked,
        onSelect: (id) {
          Navigator.pop(sheetContext);
          onSelect(id);
        },
      ),
    );

    final cleanup = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KText('정리 후보 ${formatNumber(candidates.length)}건', style: tsTitle),
        const SizedBox(height: 6),
        KText(
          candidates.isEmpty
              ? '이 계정에 닿는 권한 ${formatNumber(grants.length)}건에는 정리 후보가 없습니다.'
              : '스위치를 끄면 회수한 것으로 보고 다시 계산합니다.',
          style: tsSub,
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < candidates.length; i++) ...[
          if (i > 0) const Divider(),
          GrantRow(
            data: data,
            grant: candidates[i],
            revoked: revoked.contains(candidates[i].id),
            stillOpenVia: otherOpenPath(data, candidates[i], after, revoked),
            onChanged: (v) => onRevokedChanged(candidates[i].id, v),
          ),
        ],
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: TextLink(
            '권한 ${formatNumber(grants.length)}건 모두 보기',
            onTap: () => showSheet(
              context,
              (_) => GrantListSheet(
                data: data,
                account: account,
                revoked: revoked,
                onChanged: onRevokedChanged,
              ),
            ),
          ),
        ),
      ],
    );

    final blocked = opened.where((r) => !after.canOpen(r.id)).length;
    final resources = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KText(
          blocked == 0
              ? '열리는 자료 ${formatNumber(opened.length)}개'
              : '열리는 자료 ${formatNumber(opened.length)}개 중 ${formatNumber(blocked)}개 차단',
          style: tsTitle,
        ),
        const SizedBox(height: 6),
        KText(
          opened.length > _shown
              ? '가장 민감한 ${formatNumber(_shown)}개입니다. 누르면 분류 근거와 접근 경로가 나옵니다.'
              : '누르면 분류 근거와 접근 경로가 나옵니다.',
          style: tsSub,
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < opened.length && i < _shown; i++) ...[
          if (i > 0) const Divider(),
          ResourceRow(
            resource: opened[i],
            blocked: !after.canOpen(opened[i].id),
            onTap: () => openResource(context, data, opened[i], before, after),
          ),
        ],
        if (opened.length > _shown) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: TextLink(
              '자료 ${formatNumber(opened.length)}개 모두 보기',
              onTap: () => showSheet(
                context,
                (_) =>
                    ResourceListSheet(data: data, before: before, after: after),
              ),
            ),
          ),
        ],
      ],
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(gutter, barHeight + (24), gutter, 120),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: Column(
            children: [
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 14,
                runSpacing: 4,
                children: [
                  _AccountPill(
                    name: account.name,
                    style: title,
                    onTap: openAccounts,
                  ),
                  KText('계정이 탈취되면', style: title),
                ],
              ),
              TweenAnimationBuilder<double>(
                tween: Tween(end: sAfter.records.toDouble()),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 500),
                curve: Curves.easeOutCubic,
                builder: (context, v, _) => KText(
                  sAfter.records == 0
                      ? '개인정보가 든 자료는 열리지 않습니다'
                      : '개인정보 레코드 ${formatNumber(v.round())}건이 열립니다',
                  textAlign: TextAlign.center,
                  style: title.copyWith(fontFeatures: tabular),
                ),
              ),
              const SizedBox(height: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: KText(
                  '$change\n$scope',
                  textAlign: TextAlign.center,
                  style: tsBody.copyWith(color: inkSoft),
                ),
              ),
              if (spreadNote != null) ...[
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: KText(
                    spreadNote,
                    textAlign: TextAlign.center,
                    style: tsBody.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 10,
                children: [
                  if (pending.isNotEmpty)
                    PrimaryButton(
                      '정리 후보 ${formatNumber(pending.length)}건 모두 회수',
                      onPressed: () => onRevokeAll(pending),
                    )
                  else if (revoked.isNotEmpty)
                    PrimaryButton('리포트 보기', onPressed: onReport),
                  if (revoked.isNotEmpty)
                    QuietButton('처음으로 되돌리기', onPressed: onRestoreAll),
                  if (cut.possible && cut.grants.isNotEmpty)
                    QuietButton(
                      '민감 높음 자료 길 끊기, 권한 ${formatNumber(cut.grants.length)}건',
                      onPressed: () =>
                          onRevokeAll([for (final g in cut.grants) g.id]),
                    ),
                  QuietButton(
                    '계산 근거',
                    onPressed: () => showSheet(
                      context,
                      (_) => BreakdownSheet(
                        data: data,
                        before: before,
                        after: after,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 28),
              BlockStage(
                layout: layout,
                view: layout.kit != null
                    ? const Rect.fromLTRB(0, 0, 1, 1)
                    : stageView,
                radius: 40,
                // 바로 열리는 자료는 또렷하게, 다른 계정으로 넘어가야 열리는 자료는 옅게 켭니다.
                levels: {
                  for (final id in spread.resourceIds)
                    id: after.canOpen(id) ? 1.0 : 0.45,
                },
                colors: {
                  for (final r in data.resources)
                    r.id: gradeFill(gradeFor(r.piiTypes)),
                },
                pinned: pinned,
                describe: describe,
                onTap: (id) => openResource(
                  context,
                  data,
                  data.resource(id),
                  before,
                  after,
                ),
                semanticLabel:
                    '자료 ${formatNumber(data.resources.length)}개를 블록으로 세운 그림. '
                    '${account.name} 계정으로 열리는 ${formatNumber(sAfter.resources)}개에 색이 들어와 있습니다.'
                    '${spread.indirectIds.isEmpty ? '' : ' 다른 계정으로 넘어가면 열리는 ${formatNumber(spread.indirectIds.length)}개는 옅은 색입니다.'}',
              ),
              const SizedBox(height: 16),
              _Legend(
                spreading: spread.indirectIds.isNotEmpty,
                hiddenOnStage: layout.kit == null
                    ? 0
                    : data.resources.length - layout.tiles.length,
              ),
              SizedBox(height: 72),
              Propped(
                props: const [
                  SideProp('calendar', top: -24, width: 190),
                  SideProp('sheet', right: true, top: 150, width: 200),
                ],
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: cleanup),
                    const SizedBox(width: 72),
                    Expanded(child: resources),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 다른 계정으로 넘어가는 길목이 되는 자료. 처음 넘어간 계정의 비밀번호가 적힌 자료입니다.
Resource? _bridgeOf(OrgData data, Spread spread) {
  if (spread.takenOver.isEmpty) return null;
  final next = spread.takenOver.first.id;
  for (final id in spread.paths.keys) {
    final r = data.resource(id);
    if (r.unlocks.contains(next)) return r;
  }
  return null;
}

/// 제목 문장 안에 들어가는 계정 선택 버튼.
class _AccountPill extends StatelessWidget {
  const _AccountPill({
    required this.name,
    required this.style,
    required this.onTap,
  });

  final String name;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final size = style.fontSize!;
    return Semantics(
      button: true,
      label: '계정 바꾸기',
      child: Material(
        color: mist,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.fromLTRB(size * 0.42, 2, size * 0.38, 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                KText(name, style: style),
                SizedBox(width: size * 0.22),
                CustomPaint(
                  size: Size(size * 0.3, size * 0.18),
                  painter: ChevronPainter(ink, down: true, stroke: size * 0.07),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 블록 색과 높이가 뜻하는 것.
class _Legend extends StatelessWidget {
  const _Legend({this.hiddenOnStage = 0, this.spreading = false});

  /// 다른 계정으로 넘어가야 열리는 자료가 무대에 있는지.
  final bool spreading;

  /// 무대에 세우지 못한 자료 수.
  final int hiddenOnStage;

  @override
  Widget build(BuildContext context) {
    Widget dot(Color color, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        KText(label, style: tsCaption),
      ],
    );
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 18,
      runSpacing: 6,
      children: [
        for (final g in Grade.values) dot(gradeFill(g), gradeName(g)),
        dot(const Color(0xFFBDB8B0), '이 계정으로 열리지 않는 자료'),
        if (spreading)
          const KText('옅은 색은 다른 계정으로 넘어가야 열리는 자료', style: tsCaption),
        const KText('블록이 높을수록 레코드가 많습니다', style: tsCaption),
        if (hiddenOnStage > 0)
          KText(
            '자료가 많아 민감한 순서로 앞의 것만 세웠습니다. 나머지 ${formatNumber(hiddenOnStage)}개는 아래 목록에 있습니다',
            style: tsCaption,
          ),
      ],
    );
  }
}
