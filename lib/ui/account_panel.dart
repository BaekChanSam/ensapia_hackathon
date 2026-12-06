import 'package:flutter/material.dart';

import '../exposure.dart';
import '../labels.dart';
import '../models.dart';
import 'common.dart';
import 'theme.dart';

/// 탈취됐다고 가정할 계정을 고르는 창.
/// 열리는 개인정보 레코드가 많은 순서로 놓고, 그 크기를 가는 막대로 보여 줍니다.
class AccountSheet extends StatelessWidget {
  const AccountSheet({
    super.key,
    required this.data,
    required this.selectedId,
    required this.revoked,
    required this.onSelect,
  });

  final OrgData data;
  final String selectedId;
  final Set<String> revoked;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final rows = accountRows(data, revoked);
    final max = rows.first.before.clamp(1, 1 << 31);

    return Sheet(
      title: '계정 바꾸기',
      closeLabel: '취소',
      maxWidth: 480,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final r in rows)
            AccountRow(
              account: r.account,
              before: r.before,
              after: r.after,
              max: max,
              selected: r.account.id == selectedId,
              onTap: () => onSelect(r.account.id),
            ),
        ],
      ),
    );
  }
}

typedef AccountRecords = ({Account account, int before, int after});

/// 계정마다 탈취 시 열리는 개인정보 레코드 수(회수 전, 후). 회수 전 값이 큰 순서.
List<AccountRecords> accountRows(OrgData data, Set<String> revoked) => [
  for (final a in data.accounts)
    (
      account: a,
      before: summarize(data, computeExposure(data, a)).records,
      after: summarize(
        data,
        computeExposure(data, a, revoked: revoked),
      ).records,
    ),
]..sort((x, y) => y.before.compareTo(x.before));

class AccountRow extends StatelessWidget {
  const AccountRow({
    super.key,
    required this.account,
    required this.before,
    required this.after,
    required this.max,
    required this.selected,
    required this.onTap,
    this.dark = false,
  });

  final Account account;
  final int before;
  final int after;
  final int max;
  final bool selected;
  final VoidCallback onTap;

  /// 검은 구간 위에 놓이는지.
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final strong = dark ? onNight : ink;
    return Material(
      color: selected ? (dark ? nightFill : fill) : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: KText.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: account.name,
                            style: TextStyle(
                              color: strong,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                          TextSpan(
                            text:
                                '  ${account.role}${account.external ? ', 외부' : ''}',
                            style: tsSub.copyWith(
                              fontSize: 13,
                              color: dark ? onNightSoft : inkSoft,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tsBody.copyWith(fontSize: 15),
                    ),
                  ),
                  const SizedBox(width: 10),
                  KText(
                    '${formatNumber(after)}건',
                    style: tsSub.copyWith(
                      color: strong,
                      fontWeight: FontWeight.w600,
                      fontFeatures: tabular,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              RecordBar(before: before / max, after: after / max, dark: dark),
            ],
          ),
        ),
      ),
    );
  }
}

/// 회수 전(옅은 색)과 회수 후(진한 색)를 겹쳐 그린 가는 막대.
class RecordBar extends StatelessWidget {
  const RecordBar({
    super.key,
    required this.before,
    required this.after,
    this.dark = false,
  });

  final double before;
  final double after;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        Widget bar(double f, Color color) => AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          width: w * f.clamp(0.0, 1.0),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        );
        return SizedBox(
          height: 4,
          child: Stack(
            children: [
              bar(1, dark ? const Color(0x1FFFFFFF) : const Color(0x0D000000)),
              bar(
                before,
                dark ? const Color(0x52FFFFFF) : const Color(0x2E000000),
              ),
              bar(after, dark ? onNight : ink),
            ],
          ),
        );
      },
    );
  }
}
