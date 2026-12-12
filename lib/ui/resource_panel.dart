import 'package:flutter/material.dart';

import '../exposure.dart';
import '../labels.dart';
import '../models.dart';
import '../report.dart' show groupLabel;
import '../platform/open_url.dart';
import 'common.dart';
import 'theme.dart';

/// 민감한 자료 먼저, 그다음 레코드가 많은 순서.
List<Resource> sortedResources(OrgData data, Iterable<String> ids) =>
    [for (final id in ids) data.resource(id)]..sort((a, b) {
      final g = gradeFor(a.piiTypes).index
          .compareTo(gradeFor(b.piiTypes).index);
      if (g != 0) return g;
      final r = b.records.compareTo(a.records);
      return r != 0 ? r : a.name.compareTo(b.name);
    });

void openResource(
  BuildContext context,
  OrgData data,
  Resource r,
  Exposure before,
  Exposure after,
) => showSheet(
  context,
  (_) => ResourceSheet(
    data: data,
    resource: r,
    account: before.account,
    paths: before.paths[r.id] ?? const [],
    openPaths: after.paths[r.id] ?? const [],
  ),
);

enum _Filter { all, pii, high }

/// 열리는 자료 전체 목록.
class ResourceListSheet extends StatefulWidget {
  const ResourceListSheet({
    super.key,
    required this.data,
    required this.before,
    required this.after,
  });

  final OrgData data;
  final Exposure before;
  final Exposure after;

  @override
  State<ResourceListSheet> createState() => _ResourceListSheetState();
}

class _ResourceListSheetState extends State<ResourceListSheet> {
  _Filter _filter = _Filter.all;

  bool _passes(_Filter f, Resource r) => switch (f) {
    _Filter.all => true,
    _Filter.pii => r.hasPii,
    _Filter.high => gradeFor(r.piiTypes) == Grade.high,
  };

  @override
  Widget build(BuildContext context) {
    final all = sortedResources(widget.data, widget.before.resourceIds);
    final shown = [
      for (final r in all)
        if (_passes(_filter, r)) r,
    ];
    int count(_Filter f) => all.where((r) => _passes(f, r)).length;

    return Sheet(
      title: '${widget.before.account.name} 계정으로 열리는 자료',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Segmented<_Filter>(
            options: [
              (_Filter.all, '전체 ${count(_Filter.all)}'),
              (_Filter.pii, '개인정보 포함 ${count(_Filter.pii)}'),
              (_Filter.high, '민감 높음 ${count(_Filter.high)}'),
            ],
            selected: _filter,
            onChanged: (f) => setState(() => _filter = f),
          ),
          const SizedBox(height: 8),
          if (shown.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: KText('해당하는 자료가 없습니다.', style: tsSub),
            ),
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) const Divider(),
            ResourceRow(
              resource: shown[i],
              blocked: !widget.after.canOpen(shown[i].id),
              onTap: () => openResource(
                context,
                widget.data,
                shown[i],
                widget.before,
                widget.after,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class ResourceRow extends StatelessWidget {
  const ResourceRow({
    super.key,
    required this.resource,
    required this.blocked,
    required this.onTap,
  });

  final Resource resource;
  final bool blocked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final grade = gradeFor(resource.piiTypes);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Expanded(
              child: Opacity(
                opacity: blocked ? 0.45 : 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    KText(
                      resource.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tsBody.copyWith(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w500,
                        decoration: blocked ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    if (resource.hasPii)
                      PiiLine(resource.piiTypes, maxLines: 1)
                    else
                      KText(
                        kindLabel(resource.kind),
                        style: tsSub.copyWith(fontSize: 13.5),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (blocked)
                  KText(
                    '차단됨',
                    style: tsCaption.copyWith(
                      color: ink,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                else
                  GradeMark(grade),
                if (resource.hasPii) ...[
                  const SizedBox(height: 3),
                  KText(
                    '${formatNumber(resource.records)}건',
                    style: tsCaption.copyWith(fontFeatures: tabular),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 자료 한 건의 분류 근거와, 이 계정이 그 자료에 닿는 경로.
class ResourceSheet extends StatelessWidget {
  const ResourceSheet({
    super.key,
    required this.data,
    required this.resource,
    required this.account,
    required this.paths,
    required this.openPaths,
  });

  final OrgData data;
  final Resource resource;
  final Account account;

  /// 회수 전 기준으로 이 계정이 이 자료에 닿는 권한.
  final List<Grant> paths;

  /// 그중 아직 회수되지 않은 권한.
  final List<Grant> openPaths;

  @override
  Widget build(BuildContext context) {
    final openIds = {for (final g in openPaths) g.id};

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
            const SizedBox(height: 6),
            KText('담긴 항목: ${resource.columns.join(', ')}', style: tsCaption),
          ],
          if (resource.link case final link?) ...[
            const SizedBox(height: 10),
            // 권한을 실제로 고치는 곳은 드라이브의 공유 창입니다.
            TextLink('드라이브에서 열어 공유 고치기', onTap: () => openUrl(link)),
          ],
          SheetLabel('${account.name} 계정이 이 자료에 닿는 경로'),
          if (paths.isEmpty)
            KText(
              '이 계정에는 이 자료로 가는 권한이 없습니다.',
              style: tsBody.copyWith(fontSize: 15, color: inkSoft),
            ),
          for (final g in paths)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: KText.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text:
                          '${g.isGroup ? groupLabel(data, g.grantee) : '개인 권한'}, '
                          '${g.level == 'edit' ? '편집' : '보기'}, ${g.reason}',
                      style: TextStyle(
                        color: openIds.contains(g.id) ? ink : inkFaint,
                        decoration: openIds.contains(g.id)
                            ? null
                            : TextDecoration.lineThrough,
                      ),
                    ),
                    if (!openIds.contains(g.id))
                      const TextSpan(
                        text: '  회수함',
                        style: TextStyle(fontWeight: FontWeight.w600),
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
