import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../config.dart';
import '../labels.dart';
import '../models.dart';
import '../scan_import.dart' show ImportReport;
import 'app_shell.dart' show barHeight;
import 'changes_sheet.dart';
import 'common.dart';
import 'drive_check_sheet.dart';
import 'props.dart';
import 'theme.dart';

/// 첫 화면에 놓는 3D 소품 하나.
class _Prop {
  const _Prop(this.name, this.x, this.y, this.width, this.depth);

  /// assets/objects 의 그림 이름.
  final String name;

  /// 소품 가운데의 자리. 구간 폭과 높이에 대한 0~1 값입니다.
  final double x;
  final double y;

  /// 그림 폭(px).
  final double width;

  /// 화면을 내릴 때 따라 올라가는 정도. 클수록 가까이 있는 것처럼 빨리 움직입니다.
  final double depth;
}

// 가장자리에 걸쳐 놓아 화면 밖으로 이어지는 것처럼 보이게 합니다.
const _props = [
  _Prop('folder', 0.075, 0.33, 350, 0.10),
  _Prop('docs', 0.175, 0.80, 250, 0.22),
  _Prop('key', 0.845, 0.25, 290, 0.16),
  _Prop('lock', 0.955, 0.63, 330, 0.08),
  _Prop('card', 0.755, 0.86, 250, 0.26),
];

/// 첫 화면. 질문 하나와 리허설로 내려가는 버튼만 둡니다.
///
/// 가상 조직이면 가상 데이터라고 밝히고, 드라이브 스캔이면 읽은 범위와 빠진 것을 밝힙니다.
class HeroSection extends StatelessWidget {
  const HeroSection({
    super.key,
    required this.data,
    required this.scroll,
    required this.onStart,
    required this.onBasis,
    this.report,
    this.onPickScan,
    this.onUseSample,
    this.onExampleScan,
    this.scanUrl = scanWebAppUrl,
  });

  /// 내 드라이브 점검 프로그램의 주소. 비어 있으면 결과 파일을 고르는 창만 엽니다.
  final String scanUrl;

  final VoidCallback? onExampleScan;

  final ImportReport? report;
  final VoidCallback? onPickScan;
  final VoidCallback? onUseSample;

  final OrgData data;
  final ScrollController scroll;
  final VoidCallback onStart;
  final VoidCallback onBasis;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final height = screen.height.clamp(640.0, 920.0);
    // 기준 폭(1440)보다 창이 좁으면 소품을 줄입니다.
    final scale = (screen.width / 1440).clamp(0.62, 1.15);
    final still = MediaQuery.disableAnimationsOf(context);

    return SizedBox(
      height: height,
      child: ClipRect(
        child: Stack(
          children: [
            for (final p in _props)
              Positioned(
                left: screen.width * p.x - p.width * scale / 2,
                top: height * p.y - p.width * scale * 0.42,
                width: p.width * scale,
                child: still
                    ? PropImage(p.name, p.width * scale)
                    : AnimatedBuilder(
                        animation: scroll,
                        builder: (context, child) => Transform.translate(
                          offset: Offset(
                            0,
                            -(scroll.hasClients ? scroll.offset : 0.0) *
                                p.depth,
                          ),
                          child: child,
                        ),
                        child: PropImage(p.name, p.width * scale),
                      ),
              ),
            Positioned.fill(
              top: barHeight,
              child: Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: gutter),
                  child: ConstrainedBox(
                    // 제목의 둘째 줄이 길어 글보다 넓게 잡습니다.
                    constraints: BoxConstraints(
                      maxWidth: math.min(900, screen.width * 0.63),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        KText(
                          '지금 내 계정이 해킹되면\n개인정보 몇 건이 유출될까요?',
                          textAlign: TextAlign.center,
                          style: displayStyle(context),
                        ),
                        SizedBox(height: 22),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: math.min(760, screen.width * 0.56),
                          ),
                          child: KText(
                            _lead(),
                            textAlign: TextAlign.center,
                            style: tsBody.copyWith(
                              color: inkSoft,
                              fontSize: 18,
                            ),
                          ),
                        ),
                        SizedBox(height: 34),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            PrimaryButton('직접 해 보기', onPressed: onStart),
                            if (onPickScan != null)
                              QuietButton(
                                report == null
                                    ? '내 드라이브로 해 보기'
                                    : '다른 스캔 파일 올리기',
                                onPressed: () => _pickOrCheck(context),
                              ),
                            if (onUseSample != null)
                              QuietButton(
                                '예시 조직으로 돌아가기',
                                onPressed: onUseSample!,
                              )
                            else
                              QuietButton('계산 기준 보기', onPressed: onBasis),
                          ],
                        ),
                        if (report?.since case final since?) ...[
                          const SizedBox(height: 22),
                          TextLink(
                            '${monthDay(since.previous)} 스캔 이후 새로 생긴 공유 ${formatNumber(since.openedTotal)}건, '
                            '없어진 공유 ${formatNumber(since.closedTotal)}건',
                            onTap: () => showSheet(
                              context,
                              (_) => ChangesSheet(changes: since),
                            ),
                          ),
                        ],
                        if (onExampleScan != null) ...[
                          const SizedBox(height: 22),
                          TextLink(
                            '구글 계정 없이 예시 스캔 파일로 보기',
                            onTap: onExampleScan!,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 처음에는 드라이브를 점검하는 창을 열고, 이미 스캔을 보고 있으면 다른 파일을 바로 고릅니다.
  void _pickOrCheck(BuildContext context) {
    if (report != null || scanUrl.isEmpty) return onPickScan!();
    showSheet(
      context,
      (_) => DriveCheckSheet(url: scanUrl, onUpload: onPickScan!),
    );
  }

  String _lead() {
    final count =
        '계정 ${formatNumber(data.accounts.length)}개, 자료 ${formatNumber(data.resources.length)}개, 권한 ${formatNumber(data.grants.length)}건';
    final r = report;
    if (r == null) {
      return '${data.org.name}의 권한 표로 미리 해 보는 유출 리허설입니다.\n$count은 모두 가상 데이터입니다.';
    }
    final gaps = [
      if (r.foundByValue > 0)
        '열 이름에 없는 개인정보를 값의 모양으로 찾은 자료 ${formatNumber(r.foundByValue)}개',
      if (r.classifier != null) '어떤 개인정보가 들었는지는 AI 가 열 이름을 읽어 판단했습니다',
      if (r.hiddenSharing > 0)
        '공유 현황을 볼 수 없던 자료 ${formatNumber(r.hiddenSharing)}개는 소유자만 셉니다',
      if (r.unknownRecords > 0)
        '행 수를 모르는 개인정보 자료 ${formatNumber(r.unknownRecords)}개는 0건으로 셉니다',
      if (!r.complete)
        r.notes.isEmpty
            ? '스캔이 끝까지 돌지 않아 일부만 읽었습니다'
            : '일부만 읽었습니다: ${r.notes.map((n) => n.replaceFirst(RegExp(r'\.$'), '')).join('. ')}',
      if (r.resources == 0) '읽을 자료가 없습니다. 드라이브가 비어 있거나 폴더와 사진만 있습니다',
    ];
    return '${data.org.name}에서 읽은 $count으로 계산합니다.'
        '${gaps.isEmpty ? '' : '\n${gaps.join('.\n')}.'}';
  }
}
