import 'package:flutter/material.dart';

import '../exposure.dart';
import '../labels.dart';
import '../models.dart';
import '../report.dart' show groupLabel;
import 'common.dart';
import 'theme.dart';

/// 이 계정에 닿는 권한을 정리 후보 먼저, 그다음 자료 이름 순서로 놓습니다.
List<Grant> sortedGrants(OrgData data, Account account) =>
    grantsFor(data, account)..sort((a, b) {
      if (a.isCleanupCandidate != b.isCleanupCandidate) {
        return a.isCleanupCandidate ? -1 : 1;
      }
      final n = data
          .resource(a.resource)
          .name
          .compareTo(data.resource(b.resource).name);
      if (n != 0) return n;
      // 같은 자료라면 그룹 권한을 먼저, 그다음 권한 번호 순서로 놓습니다.
      if (a.isGroup != b.isGroup) return a.isGroup ? -1 : 1;
      return a.id.compareTo(b.id);
    });

/// [g]를 회수했는데도 자료가 열려 있다면, 남아 있는 다른 경로의 이름.
String? otherOpenPath(
  OrgData data,
  Grant g,
  Exposure after,
  Set<String> revoked,
) {
  if (!revoked.contains(g.id)) return null;
  final others = after.paths[g.resource];
  if (others == null || others.isEmpty) return null;
  final o = others.first;
  return o.isGroup ? groupLabel(data, o.grantee) : '개인 권한';
}

/// 이 계정에 닿는 권한 전체. 창이 열려 있는 동안의 변경을 직접 들고 있다가 바깥에도 알립니다.
class GrantListSheet extends StatefulWidget {
  const GrantListSheet({
    super.key,
    required this.data,
    required this.account,
    required this.revoked,
    required this.onChanged,
  });

  final OrgData data;
  final Account account;
  final Set<String> revoked;
  final void Function(String grantId, bool revoked) onChanged;

  @override
  State<GrantListSheet> createState() => _GrantListSheetState();
}

class _GrantListSheetState extends State<GrantListSheet> {
  late final Set<String> _revoked = {...widget.revoked};

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final grants = sortedGrants(data, widget.account);
    final after = computeExposure(data, widget.account, revoked: _revoked);

    return Sheet(
      title: '${widget.account.name} 계정에 닿는 권한 ${formatNumber(grants.length)}건',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < grants.length; i++) ...[
            if (i > 0) const Divider(),
            GrantRow(
              data: data,
              grant: grants[i],
              revoked: _revoked.contains(grants[i].id),
              stillOpenVia: otherOpenPath(data, grants[i], after, _revoked),
              detailed: true,
              onChanged: (v) {
                setState(() {
                  v
                      ? _revoked.add(grants[i].id)
                      : _revoked.remove(grants[i].id);
                });
                widget.onChanged(grants[i].id, v);
              },
            ),
          ],
        ],
      ),
    );
  }
}

class GrantRow extends StatelessWidget {
  const GrantRow({
    super.key,
    required this.data,
    required this.grant,
    required this.revoked,
    required this.stillOpenVia,
    required this.onChanged,
    this.detailed = false,
  });

  final OrgData data;
  final Grant grant;
  final bool revoked;
  final String? stillOpenVia;

  /// true 면 회수, false 면 다시 열기.
  final ValueChanged<bool> onChanged;

  /// 권한 수준과 사유, 마지막 열람까지 적을지.
  final bool detailed;

  @override
  Widget build(BuildContext context) {
    final resource = data.resource(grant.resource);
    final via = grant.isGroup
        ? '${data.group(grant.grantee).name} 그룹 전체'
        : '이 계정에만 준 개인 권한';
    final level = grant.level == 'edit' ? '편집' : '보기';
    final last = grant.lastAccessDays == null
        ? ''
        : ', 마지막 열람 ${grant.lastAccessDays}일 전';

    final String note;
    var strong = false;
    if (stillOpenVia != null) {
      note = '이 권한을 회수해도 $stillOpenVia 경로가 남아 자료는 계속 열립니다.';
      strong = true;
    } else if (grant.isCleanupCandidate) {
      note = grant.cleanupReason!;
    } else {
      note = '$via, $level';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KText(
                  resource.name,
                  style: tsBody.copyWith(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                    color: revoked ? inkFaint : ink,
                    decoration: revoked ? TextDecoration.lineThrough : null,
                  ),
                ),
                const SizedBox(height: 2),
                KText(
                  note,
                  style: tsSub.copyWith(
                    fontSize: 13.5,
                    color: strong ? ink : inkSoft,
                    fontWeight: strong ? FontWeight.w500 : FontWeight.w400,
                  ),
                ),
                if (detailed) ...[
                  const SizedBox(height: 2),
                  KText(
                    grant.isCleanupCandidate || stillOpenVia != null
                        ? '$via, $level, 사유: ${grant.reason}$last'
                        : '사유: ${grant.reason}$last',
                    style: tsCaption,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Tooltip(
            message: revoked ? '다시 열기' : '회수하기',
            child: InkSwitch(
              value: !revoked,
              onChanged: (on) => onChanged(!on),
            ),
          ),
        ],
      ),
    );
  }
}
