import 'package:flutter/material.dart';

import '../exposure.dart';
import '../labels.dart';
import '../scan_import.dart';
import 'common.dart';
import 'theme.dart';

/// 'YYYY-MM-DD' 를 '11월 29일' 로.
String monthDay(String date) {
  final p = date.split('-');
  return '${int.parse(p[1])}월 ${int.parse(p[2])}일';
}

/// 지난 스캔 이후 새로 생긴 공유 목록. 위험한 것부터 보여 줍니다.
class ChangesSheet extends StatelessWidget {
  const ChangesSheet({super.key, required this.changes});

  final ScanChanges changes;

  @override
  Widget build(BuildContext context) {
    final c = changes;
    final more = c.openedTotal - c.opened.length;
    return Sheet(
      title: '${monthDay(c.previous)} 스캔 이후 달라진 공유',
      maxWidth: 600,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KText(
            '${c.openedTotal == 0
                ? '새로 생긴 공유는 없습니다.'
                : c.risky == 0
                ? '새로 생긴 공유 ${formatNumber(c.openedTotal)}건에는 개인정보가 조직 밖으로 열린 것이 없습니다.'
                : '새로 생긴 공유 ${formatNumber(c.openedTotal)}건 가운데 ${formatNumber(c.risky)}건은 개인정보가 든 자료가 조직 밖이나 링크로 열린 것입니다.'}'
            ' 없어진 공유는 ${formatNumber(c.closedTotal)}건입니다.',
            style: tsSub,
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < c.opened.length; i++) ...[
            if (i > 0) const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        KText(
                          c.opened[i].resource,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tsBody.copyWith(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        KText(
                          '${c.opened[i].who}, ${c.opened[i].detail}',
                          style: tsSub.copyWith(
                            fontSize: 13.5,
                            // 조직 밖으로 열린 개인정보는 검정으로 또렷하게 씁니다.
                            color: c.opened[i].risky ? ink : inkSoft,
                            fontWeight: c.opened[i].risky
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (c.opened[i].grade != Grade.none) ...[
                    const SizedBox(width: 14),
                    GradeMark(c.opened[i].grade),
                  ],
                ],
              ),
            ),
          ],
          if (more > 0) ...[
            const SizedBox(height: 8),
            KText('그 밖에 ${formatNumber(more)}건이 더 있습니다.', style: tsCaption),
          ],
        ],
      ),
    );
  }
}
