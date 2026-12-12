import 'package:flutter/material.dart';

import '../exposure.dart';
import '../labels.dart';
import '../models.dart';
import 'common.dart';
import 'theme.dart';

enum _Metric { records, resources, high }

/// 화면의 숫자가 어떤 자료에서 나왔는지 한 줄씩 보여 주는 창.
class BreakdownSheet extends StatefulWidget {
  const BreakdownSheet({
    super.key,
    required this.data,
    required this.before,
    required this.after,
  });

  final OrgData data;
  final Exposure before;
  final Exposure after;

  @override
  State<BreakdownSheet> createState() => _BreakdownSheetState();
}

class _BreakdownSheetState extends State<BreakdownSheet> {
  _Metric _metric = _Metric.records;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final after = widget.after;
    final rows =
        [
          for (final id in widget.before.resourceIds)
            if (switch (_metric) {
              _Metric.resources => true,
              _Metric.records => data.resource(id).hasPii,
              _Metric.high =>
                gradeFor(data.resource(id).piiTypes) == Grade.high,
            })
              data.resource(id),
        ]..sort((a, b) {
          final r = b.records.compareTo(a.records);
          return r != 0 ? r : a.name.compareTo(b.name);
        });
    final open = [
      for (final r in rows)
        if (after.canOpen(r.id)) r,
    ];
    final blocked = rows.length - open.length;

    final rule = switch (_metric) {
      _Metric.records =>
        '열 수 있는 자료 가운데 개인정보가 든 자료의 행 수를 더합니다. '
            '같은 사람이 여러 자료에 있을 수 있어 사람 수와는 다릅니다.',
      _Metric.resources =>
        '이 계정에 직접 준 권한과 소속 그룹에 준 권한이 닿는 자료를 하나씩 셉니다. '
            '길이 여러 개여도 자료는 한 번만 셉니다.',
      _Metric.high => '주민등록번호·건강 정보·계정 비밀번호가 있거나, 이름에 주소·계좌·생년월일이 결합된 자료를 셉니다.',
    };

    final String formula;
    if (_metric == _Metric.records) {
      final sum = open.fold(0, (s, r) => s + r.records);
      formula = open.isEmpty
          ? '열려 있는 자료가 없어 0건입니다.'
          : '${open.map((r) => formatNumber(r.records)).join(' + ')}'
                ' = ${formatNumber(sum)}건';
    } else {
      formula = blocked == 0
          ? '아래 ${formatNumber(rows.length)}개를 세어 ${formatNumber(open.length)}개입니다.'
          : '아래 ${formatNumber(rows.length)}개 중 차단된 ${formatNumber(blocked)}개를 빼 ${formatNumber(open.length)}개입니다.';
    }

    return Sheet(
      title: '계산 근거',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Segmented<_Metric>(
            options: const [
              (_Metric.records, '개인정보 레코드'),
              (_Metric.resources, '열 수 있는 자료'),
              (_Metric.high, '민감 등급 높음'),
            ],
            selected: _metric,
            onChanged: (m) => setState(() => _metric = m),
          ),
          const SizedBox(height: 16),
          KText(rule, style: tsSub),
          const SizedBox(height: 14),
          KText(
            formula,
            style: tsHeadline.copyWith(fontFeatures: tabular, height: 1.45),
          ),
          const SizedBox(height: 12),
          const Divider(),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: KText('해당하는 자료가 없습니다.', style: tsSub),
            ),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  Expanded(
                    child: KText(
                      r.name,
                      style: tsBody.copyWith(
                        fontSize: 15,
                        color: after.canOpen(r.id) ? ink : inkFaint,
                        decoration: after.canOpen(r.id)
                            ? null
                            : TextDecoration.lineThrough,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (_metric == _Metric.records)
                    KText(
                      '${formatNumber(r.records)}건',
                      style: tsSub.copyWith(
                        fontWeight: FontWeight.w600,
                        color: after.canOpen(r.id) ? ink : inkFaint,
                        fontFeatures: tabular,
                      ),
                    )
                  else if (after.canOpen(r.id))
                    GradeMark(gradeFor(r.piiTypes))
                  else
                    const KText('차단', style: tsCaption),
                ],
              ),
            ),
          const SizedBox(height: 12),
          // 별도 스크립트로 대조한 것은 예시 조직의 숫자뿐입니다. 올린 스캔 파일의 숫자까지 대조했다고 쓰지 않습니다.
          KText(
            data.org.isSample
                ? '같은 값을 별도 스크립트(tool/build_data.py)로 계산해 테스트에서 대조합니다.'
                : '같은 계산 코드를 예시 조직 데이터에서 별도 스크립트(tool/build_data.py)와 대조해 확인했습니다.',
            style: tsCaption,
          ),
        ],
      ),
    );
  }
}
