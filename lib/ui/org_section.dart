import 'package:flutter/material.dart';

import '../exposure.dart';
import '../labels.dart';
import '../models.dart';
import '../report.dart' show granteeText;
import 'account_panel.dart';
import 'app_shell.dart' show barHeight;
import 'common.dart';
import 'props.dart';
import 'rehearsal_section.dart' show stageView;
import 'stage.dart';
import 'theme.dart';

/// 조직 전체 구간: 계정 하나가 탈취될 때의 평균, 먼저 회수할 권한, 계정별 크기.
class OrgSection extends StatelessWidget {
  const OrgSection({
    super.key,
    required this.data,
    required this.layout,
    required this.revoked,
    required this.onSelectAccount,
    required this.onRevokedChanged,
    required this.onRevokeAll,
    required this.onRestoreAll,
  });

  final OrgData data;
  final StageLayout layout;
  final Set<String> revoked;
  final ValueChanged<String> onSelectAccount;
  final void Function(String grantId, bool revoked) onRevokedChanged;
  final void Function(Iterable<String> ids) onRevokeAll;
  final VoidCallback onRestoreAll;

  static const _shown = 5;

  @override
  Widget build(BuildContext context) {
    final before = summarizeOrg(data);
    final after = summarizeOrg(data, revoked: revoked);
    final title = sectionTitle.copyWith(color: onNight);
    final total = data.accounts.length;

    final change = before.averageRecords == after.averageRecords
        ? ''
        : '권한 ${formatNumber(revoked.length)}건을 회수해 평균 ${formatNumber(before.averageRecords)}건에서 '
              '${reductionText(before.averageRecords, after.averageRecords)!.substring(1)} 줄었습니다. ';

    // 자료마다 그 자료를 열 수 있는 계정.
    final reach = <String, List<Account>>{};
    for (final a in data.accounts) {
      for (final id in computeExposure(data, a, revoked: revoked).resourceIds) {
        reach.putIfAbsent(id, () => []).add(a);
      }
    }

    StageCallout describe(String id) {
      final r = data.resource(id);
      final n = reach[id]?.length ?? 0;
      return StageCallout(
        id: id,
        title: r.name,
        body: n == 0
            ? '열 수 있는 계정이 없습니다'
            : '계정 ${formatNumber(total)}개 중 ${formatNumber(n)}개가 열 수 있습니다',
        color: gradeFill(gradeFor(r.piiTypes)),
      );
    }

    // 순서는 아무것도 회수하지 않았을 때의 효과로 고정해, 스위치를 눌러도 줄이 움직이지 않게 합니다.
    final ranked = rankCleanup(data);
    final pending = [
      for (final i in ranked)
        if (!revoked.contains(i.grant.id)) i.grant.id,
    ];

    final priority = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KText('먼저 회수할 권한', style: tsTitle.copyWith(color: onNight)),
        const SizedBox(height: 6),
        KText(
          '자료가 닫히는 계정 수에 레코드 수를 곱해 큰 순서입니다. '
          '정리 후보 ${formatNumber(ranked.length)}건 중 ${formatNumber(ranked.length - pending.length)}건을 회수했습니다.',
          style: tsSub.copyWith(color: onNightSoft, fontFeatures: tabular),
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < ranked.length && i < _shown; i++) ...[
          if (i > 0) const Divider(color: nightLine),
          ImpactRow(
            data: data,
            grant: ranked[i].grant,
            revoked: revoked,
            dark: true,
            onChanged: (v) => onRevokedChanged(ranked[i].grant.id, v),
          ),
        ],
        const SizedBox(height: 18),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            PrimaryButton(
              pending.isEmpty
                  ? '정리 후보를 모두 회수함'
                  : '남은 정리 후보 ${formatNumber(pending.length)}건 모두 회수',
              dark: true,
              onPressed: pending.isEmpty ? null : () => onRevokeAll(pending),
            ),
            if (revoked.isNotEmpty)
              QuietButton('처음으로 되돌리기', dark: true, onPressed: onRestoreAll),
          ],
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: TextLink(
            '정리 후보 ${formatNumber(ranked.length)}건 모두 보기',
            dark: true,
            onTap: () => showSheet(
              context,
              (_) => _PrioritySheet(
                data: data,
                revoked: revoked,
                onChanged: onRevokedChanged,
              ),
            ),
          ),
        ),
      ],
    );

    final rows = accountRows(data, revoked);
    final max = rows.first.before.clamp(1, 1 << 31);
    final accounts = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KText('계정별 노출', style: tsTitle.copyWith(color: onNight)),
        const SizedBox(height: 6),
        KText(
          revoked.isEmpty
              ? '탈취되면 열리는 개인정보 레코드입니다. 계정을 누르면 그 계정의 리허설로 갑니다.'
              : '옅은 막대는 권한 정리로 줄어든 만큼입니다. 계정을 누르면 그 계정의 리허설로 갑니다.',
          style: tsSub.copyWith(color: onNightSoft),
        ),
        const SizedBox(height: 6),
        Transform.translate(
          offset: const Offset(-12, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final r in rows)
                AccountRow(
                  account: r.account,
                  before: r.before,
                  after: r.after,
                  max: max,
                  selected: false,
                  dark: true,
                  onTap: () => onSelectAccount(r.account.id),
                ),
            ],
          ),
        ),
      ],
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(gutter, barHeight + (64), gutter, 110),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: Column(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(end: after.averageRecords.toDouble()),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 500),
                curve: Curves.easeOutCubic,
                builder: (context, v, _) => KText(
                  '계정 하나가 탈취되면\n평균 ${formatNumber(v.round())}건이 열립니다',
                  textAlign: TextAlign.center,
                  style: title.copyWith(fontFeatures: tabular),
                ),
              ),
              const SizedBox(height: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: KText(
                  '${data.org.name}의 계정 ${formatNumber(total)}개를 하나씩 탈취됐다고 보고 계산한 값입니다.\n'
                  '$change민감 등급 높음 자료에 닿는 계정은 ${formatNumber(total)}개 중 ${formatNumber(after.accountsReachingHigh)}개입니다.',
                  textAlign: TextAlign.center,
                  style: tsBody.copyWith(color: onNightSoft),
                ),
              ),
              SizedBox(height: 20),
              BlockStage(
                layout: layout,
                view: layout.kit != null
                    ? const Rect.fromLTRB(0, 0, 1, 1)
                    : stageView,
                night: true,
                // 한 계정만 여는 자료도 보이도록 바닥 밝기를 둡니다.
                levels: {
                  for (final e in reach.entries)
                    e.key: 0.22 + 0.78 * e.value.length / total,
                },
                colors: {
                  for (final r in data.resources)
                    r.id: gradeFill(gradeFor(r.piiTypes)),
                },
                describe: describe,
                onTap: (id) => showSheet(
                  context,
                  (_) => _ReachSheet(
                    data: data,
                    resource: data.resource(id),
                    accounts: reach[id] ?? const [],
                  ),
                ),
                semanticLabel:
                    '자료 ${formatNumber(data.resources.length)}개를 유리 블록으로 세운 그림. '
                    '더 많은 계정이 열 수 있는 자료일수록 밝습니다.',
              ),
              KText(
                '밝을수록 더 많은 계정이 열 수 있는 자료입니다. 색은 민감 등급, 높이는 레코드 수입니다.',
                textAlign: TextAlign.center,
                style: tsCaption.copyWith(color: onNightFaint),
              ),
              SizedBox(height: 80),
              Propped(
                props: const [
                  SideProp('toggle', top: 4, width: 180),
                  SideProp('card', right: true, top: 200, width: 190),
                ],
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: priority),
                    const SizedBox(width: 72),
                    Expanded(child: accounts),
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

/// 자료 하나를 열 수 있는 계정 목록.
class _ReachSheet extends StatelessWidget {
  const _ReachSheet({
    required this.data,
    required this.resource,
    required this.accounts,
  });

  final OrgData data;
  final Resource resource;
  final List<Account> accounts;

  @override
  Widget build(BuildContext context) {
    return Sheet(
      title: resource.name,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              GradeMark(gradeFor(resource.piiTypes)),
              KText(
                resource.hasPii
                    ? '${kindLabel(resource.kind)}, ${formatNumber(resource.records)}건'
                    : kindLabel(resource.kind),
                style: tsCaption,
              ),
            ],
          ),
          if (resource.hasPii) ...[
            const SheetLabel('개인정보 종류'),
            PiiLine(resource.piiTypes, size: 15),
          ],
          SheetLabel(
            '이 자료를 열 수 있는 계정 ${formatNumber(data.accounts.length)}개 중 ${formatNumber(accounts.length)}개',
          ),
          if (accounts.isEmpty)
            KText(
              '지금 권한 상태에서는 어느 계정으로도 열리지 않습니다.',
              style: tsBody.copyWith(fontSize: 15, color: inkSoft),
            ),
          for (final a in accounts)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: KText.rich(
                TextSpan(
                  children: [
                    TextSpan(text: a.name),
                    TextSpan(
                      text: '  ${a.role}${a.external ? ', 외부' : ''}',
                      style: tsSub.copyWith(fontSize: 13),
                    ),
                  ],
                ),
                style: tsBody.copyWith(fontSize: 15),
              ),
            ),
        ],
      ),
    );
  }
}

class _PrioritySheet extends StatefulWidget {
  const _PrioritySheet({
    required this.data,
    required this.revoked,
    required this.onChanged,
  });

  final OrgData data;
  final Set<String> revoked;
  final void Function(String grantId, bool revoked) onChanged;

  @override
  State<_PrioritySheet> createState() => _PrioritySheetState();
}

class _PrioritySheetState extends State<_PrioritySheet> {
  late final Set<String> _revoked = {...widget.revoked};

  @override
  Widget build(BuildContext context) {
    final ranked = rankCleanup(widget.data);
    return Sheet(
      title: '정리 후보 ${formatNumber(ranked.length)}건',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < ranked.length; i++) ...[
            if (i > 0) const Divider(),
            ImpactRow(
              data: widget.data,
              grant: ranked[i].grant,
              revoked: _revoked,
              detailed: true,
              onChanged: (v) {
                final id = ranked[i].grant.id;
                setState(() => v ? _revoked.add(id) : _revoked.remove(id));
                widget.onChanged(id, v);
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// 정리 후보 한 건과, 회수했을 때 조직 전체에서 생기는 변화.
class ImpactRow extends StatelessWidget {
  const ImpactRow({
    super.key,
    required this.data,
    required this.grant,
    required this.revoked,
    required this.onChanged,
    this.detailed = false,
    this.dark = false,
  });

  final OrgData data;
  final Grant grant;
  final Set<String> revoked;

  /// true 면 회수, false 면 다시 열기.
  final ValueChanged<bool> onChanged;
  final bool detailed;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final isRevoked = revoked.contains(grant.id);
    // 이 권한 하나의 효과는 "다른 회수는 그대로 두고 이것만 바꿀 때"로 계산합니다.
    final impact = impactOf(
      data,
      grant,
      revoked: {...revoked}..remove(grant.id),
    );
    final closed = impact.closedFor.length;
    final verb = isRevoked ? '닫혔습니다' : '닫힙니다';
    final String effect;
    if (closed == 0) {
      effect = '다른 경로가 남아 이 권한만으로는 닫히지 않습니다.';
    } else if (impact.records == 0) {
      effect = '계정 ${formatNumber(closed)}개에서 개인정보 없는 자료가 $verb.';
    } else {
      effect =
          '계정 ${formatNumber(closed)}개에서 ${formatNumber(impact.records)}건이 $verb.';
    }
    final strong = dark ? onNight : ink;
    final soft = dark ? onNightSoft : inkSoft;
    final faint = dark ? onNightFaint : inkFaint;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KText(
                  data.resource(grant.resource).name,
                  style: tsBody.copyWith(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                    color: isRevoked ? faint : strong,
                    decoration: isRevoked ? TextDecoration.lineThrough : null,
                    decorationColor: faint,
                  ),
                ),
                const SizedBox(height: 2),
                KText(
                  '${granteeText(data, grant)}. $effect',
                  style: tsSub.copyWith(
                    fontSize: 13.5,
                    color: soft,
                    fontFeatures: tabular,
                  ),
                ),
                if (detailed) ...[
                  const SizedBox(height: 2),
                  KText(
                    grant.cleanupReason ?? '',
                    style: tsCaption.copyWith(color: soft),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Tooltip(
            message: isRevoked ? '다시 열기' : '회수하기',
            child: InkSwitch(
              value: !isRevoked,
              dark: dark,
              onChanged: (on) => onChanged(!on),
            ),
          ),
        ],
      ),
    );
  }
}
