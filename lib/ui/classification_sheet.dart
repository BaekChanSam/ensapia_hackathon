import 'package:flutter/material.dart';

import '../classification_check.dart';
import '../exposure.dart';
import '../labels.dart';
import '../models.dart';
import 'common.dart';
import 'resource_panel.dart' show ResourceRow, sortedResources;
import 'theme.dart';

/// 자료 전체의 사전 분류 결과와, 그것을 규칙으로 다시 확인한 결과.
class ClassificationSheet extends StatefulWidget {
  const ClassificationSheet({super.key, required this.data});

  final OrgData data;

  @override
  State<ClassificationSheet> createState() => _ClassificationSheetState();
}

class _ClassificationSheetState extends State<ClassificationSheet> {
  /// null 이면 전체.
  Grade? _grade;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final all = sortedResources(data, [for (final r in data.resources) r.id]);
    final matched = matchedCount(data);
    final shown = [
      for (final r in all)
        if (_grade == null || gradeFor(r.piiTypes) == _grade) r,
    ];
    int count(Grade g) => all.where((r) => gradeFor(r.piiTypes) == g).length;

    return Sheet(
      title: '자료 ${formatNumber(all.length)}개의 개인정보 분류',
      maxWidth: 640,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KText(
            !data.org.isSample
                ? '열 이름과 값의 모양으로 분류한 결과입니다. 누르면 분류 근거가 나옵니다.'
                : matched == all.length
                ? '${formatNumber(matched)}개 모두 열 이름 키워드 규칙 검사와 일치합니다. 누르면 분류 근거가 나옵니다.'
                : '${formatNumber(all.length)}개 중 ${formatNumber(matched)}개가 열 이름 키워드 규칙 검사와 일치합니다. '
                      '어긋난 자료에는 "검토 필요"를 붙였습니다.',
            style: tsSub,
          ),
          const SizedBox(height: 14),
          Segmented<Grade?>(
            options: [
              (null, '전체 ${all.length}'),
              for (final g in Grade.values) (g, '${gradeLabel(g)} ${count(g)}'),
            ],
            selected: _grade,
            onChanged: (g) => setState(() => _grade = g),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) const Divider(),
            _Row(
              resource: shown[i],
              // 규칙 검사는 미리 분류해 둔 가상 조직에서만 뜻이 있습니다.
              check: data.org.isSample ? checkClassification(shown[i]) : null,
              onTap: () => showSheet(
                context,
                (_) => _DetailSheet(
                  resource: shown[i],
                  crossCheck: data.org.isSample,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.resource,
    required this.check,
    required this.onTap,
  });

  final Resource resource;
  final ClassificationCheck? check;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final row = ResourceRow(resource: resource, blocked: false, onTap: onTap);
    if (check?.matches ?? true) return row;
    // 규칙 검사와 어긋난 자료만 따로 표시합니다. 일치하는 줄에는 아무것도 붙이지 않습니다.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        row,
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: KText(
            '검토 필요',
            style: tsCaption.copyWith(color: ink, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _DetailSheet extends StatelessWidget {
  const _DetailSheet({required this.resource, required this.crossCheck});

  final Resource resource;

  /// 열 이름 키워드 규칙으로 다시 확인한 결과를 보여 줄지.
  final bool crossCheck;

  @override
  Widget build(BuildContext context) {
    final check = checkClassification(resource);
    String names(Set<String> codes) => codes.map(piiLabel).join(', ');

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
          const SheetLabel('분류 근거'),
          KText(resource.rationale, style: tsBody.copyWith(fontSize: 15)),
          if (resource.columns.isNotEmpty) ...[
            const SheetLabel('담긴 항목'),
            KText(
              resource.columns.join(', '),
              style: tsBody.copyWith(fontSize: 15, color: inkSoft),
            ),
          ],
          if (crossCheck) ...[
            const SheetLabel('규칙 검사'),
            KText(
              check.matches
                  ? '열 이름 키워드 규칙으로 찾은 종류와 일치합니다.'
                  : [
                      if (check.missing.isNotEmpty)
                        '규칙은 찾았지만 분류에 없는 종류: ${names(check.missing)}.',
                      if (check.extra.isNotEmpty)
                        '분류에는 있지만 규칙이 찾지 못한 종류: ${names(check.extra)}.',
                    ].join('\n'),
              style: tsBody.copyWith(fontSize: 15),
            ),
          ],
        ],
      ),
    );
  }
}
