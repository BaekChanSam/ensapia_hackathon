import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../exposure.dart';
import '../models.dart';
import '../report.dart';
import '../scan_import.dart' show ImportReport;
import 'basis_section.dart';
import 'common.dart';
import 'hero_section.dart';
import 'org_section.dart';
import 'play_section.dart';
import 'rehearsal_section.dart';
import 'stage.dart';
import 'theme.dart';
import 'training_section.dart';

/// 한 장으로 이어지는 화면의 구간.
enum PageSection { top, play, rehearsal, training, org, basis, report }

const _anchors = <(PageSection, String)>[
  (PageSection.play, '체험'),
  (PageSection.rehearsal, '리허설'),
  (PageSection.training, '훈련 메일'),
  (PageSection.org, '조직 전체'),
  (PageSection.basis, '계산 기준'),
];

/// 위쪽 메뉴 띠의 높이.
const barHeight = 56.0;

/// 앱을 어떤 상태로 열지 정하는 값. 시연용 주소에서 읽습니다.
///
/// 예: `?account=a11&cleanup=1&section=report`
class LaunchOptions {
  const LaunchOptions({
    this.accountId,
    this.cleanup = false,
    this.section = PageSection.top,
    this.training,
    this.scenario,
  });

  /// 직접 해 보기에서 처음부터 시작할 사고 번호(0부터).
  final int? scenario;

  /// 처음 선택할 계정 id. 없으면 노출이 가장 큰 계정.
  final String? accountId;

  /// 정리 후보를 모두 회수한 상태로 시작할지.
  final bool cleanup;

  /// 처음에 보여 줄 구간.
  final PageSection section;

  /// 훈련 메일에서 이미 고른 것으로 볼 행동.
  final TrainingChoice? training;

  factory LaunchOptions.fromUri(Uri uri) {
    final q = uri.queryParameters;
    final section = switch (q['section'] ?? q['tab']) {
      'play' => PageSection.play,
      'rehearsal' => PageSection.rehearsal,
      'training' => PageSection.training,
      'org' || 'overview' => PageSection.org,
      'basis' || 'review' => PageSection.basis,
      'report' => PageSection.report,
      _ when q['training'] == '1' || q['mail'] != null => PageSection.training,
      _ when q['scenario'] != null => PageSection.play,
      _ when q['account'] != null || q['cleanup'] == '1' =>
        PageSection.rehearsal,
      _ => PageSection.top,
    };
    return LaunchOptions(
      accountId: q['account'],
      cleanup: q['cleanup'] == '1',
      section: section,
      scenario: int.tryParse(q['scenario'] ?? ''),
      training: switch (q['mail']) {
        'clicked' => TrainingChoice.clicked,
        'reported' => TrainingChoice.reported,
        _ => null,
      },
    );
  }
}

/// 화면 전체의 틀. 선택한 계정, 회수한 권한, 훈련 메일 결과를 여기서 들고 있습니다.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.data,
    required this.layout,
    this.options = const LaunchOptions(),
    this.report,
    this.onPickScan,
    this.onUseSample,
    this.onExampleScan,
  });

  /// 예시 스캔 파일을 엽니다.
  final VoidCallback? onExampleScan;

  /// 드라이브 스캔을 읽은 결과. 가상 조직이면 null.
  final ImportReport? report;

  /// 드라이브 스캔 파일을 고르게 합니다.
  final VoidCallback? onPickScan;

  /// 스캔 데이터를 보고 있을 때, 가상 조직으로 돌아갑니다.
  final VoidCallback? onUseSample;

  final OrgData data;

  /// 3D 무대 그림에서 자료마다의 블록 자리.
  final StageLayout layout;
  final LaunchOptions options;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final _scroll = ScrollController();
  final _keys = {for (final s in PageSection.values) s: GlobalKey()};

  late String _selectedId = _initialAccountId();

  /// 회수한 것으로 가정한 권한 id.
  final Set<String> _revoked = {};
  late TrainingChoice? _training = widget.options.training;

  /// 메뉴 띠가 검은 구간 위에 있는지.
  bool _onDark = false;

  /// 사용자가 화면을 직접 움직였는지.
  bool _touched = false;
  List<Timer> _pins = const [];

  OrgData get data => widget.data;

  @override
  void initState() {
    super.initState();
    if (widget.options.cleanup) _revoked.addAll(cleanupCandidateIds(data));
    _scroll.addListener(_watchBar);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _pinStart();
      _watchBar();
    });
    // 그림이 늦게 뜨거나 창 크기가 바뀌어 자리가 밀려도, 손대기 전까지는 처음 구간에 맞춰 둡니다.
    if (widget.options.section != PageSection.top) {
      _pins = [
        for (final ms in const [120, 400, 1000])
          Timer(Duration(milliseconds: ms), _pinStart),
      ];
    }
  }

  /// 처음 보여 줄 구간으로 옮깁니다. 사용자가 이미 화면을 움직였으면 그대로 둡니다.
  void _pinStart() {
    if (!mounted || _touched || widget.options.section == PageSection.top) {
      return;
    }
    _goTo(widget.options.section, animate: false);
  }

  @override
  void dispose() {
    for (final t in _pins) {
      t.cancel();
    }
    _scroll.dispose();
    super.dispose();
  }

  String _initialAccountId() {
    final id = widget.options.accountId;
    if (id != null && data.accounts.any((a) => a.id == id)) return id;
    return summarizeOrg(data).maxAccount.id;
  }

  void _watchBar() {
    final box =
        _keys[PageSection.org]!.currentContext?.findRenderObject()
            as RenderBox?;
    if (box == null || !box.attached) return;
    final dark = box.localToGlobal(Offset.zero).dy <= barHeight / 2;
    if (dark != _onDark) setState(() => _onDark = dark);
  }

  /// [section]의 맨 위가 화면 위에 오도록 옮깁니다.
  void _goTo(PageSection section, {bool animate = true}) {
    if (animate) _touched = true;
    final box = _keys[section]!.currentContext?.findRenderObject();
    if (box == null || !_scroll.hasClients) return;
    final target = section == PageSection.top
        ? 0.0
        : RenderAbstractViewport.of(box)
              .getOffsetToReveal(box, 0)
              .offset
              .clamp(0.0, _scroll.position.maxScrollExtent);
    if (!animate || MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(target);
    } else {
      _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  void _select(String id) => setState(() => _selectedId = id);

  void _selectAndShow(String id) {
    setState(() => _selectedId = id);
    _goTo(PageSection.rehearsal);
  }

  void _setRevoked(String grantId, bool revoked) => setState(() {
    revoked ? _revoked.add(grantId) : _revoked.remove(grantId);
  });

  void _revokeAll(Iterable<String> ids) => setState(() => _revoked.addAll(ids));

  void _restoreAll() => setState(_revoked.clear);

  @override
  Widget build(BuildContext context) {
    final account = data.account(_selectedId);

    final page = Stack(
      children: [
        Positioned.fill(
          child: NotificationListener<UserScrollNotification>(
            onNotification: (_) {
              _touched = true;
              return false;
            },
            child: SingleChildScrollView(
              controller: _scroll,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  HeroSection(
                    key: _keys[PageSection.top],
                    data: data,
                    scroll: _scroll,
                    onStart: () => _goTo(PageSection.play),
                    onBasis: () => _goTo(PageSection.basis),
                    report: widget.report,
                    onPickScan: widget.onPickScan,
                    onUseSample: widget.onUseSample,
                    onExampleScan: widget.onExampleScan,
                  ),
                  PlaySection(
                    key: _keys[PageSection.play],
                    data: data,
                    layout: widget.layout,
                    initialScenario: widget.options.scenario,
                    onDetail: _selectAndShow,
                  ),
                  RehearsalSection(
                    key: _keys[PageSection.rehearsal],
                    data: data,
                    layout: widget.layout,
                    account: account,
                    revoked: _revoked,
                    onSelect: _select,
                    onRevokedChanged: _setRevoked,
                    onRevokeAll: _revokeAll,
                    onRestoreAll: _restoreAll,
                    onReport: () => _goTo(PageSection.report),
                  ),
                  TrainingSection(
                    key: _keys[PageSection.training],
                    data: data,
                    account: account,
                    exposure: computeExposure(data, account, revoked: _revoked),
                    choice: _training,
                    onChoice: (c) => setState(() => _training = c),
                    onShowExposure: () => _goTo(PageSection.rehearsal),
                  ),
                  // 여기부터는 검은 구간. 위쪽 모서리를 둥글려 흰 구간 위에 얹힌 판처럼 보이게 합니다.
                  Container(
                    decoration: const BoxDecoration(
                      color: night,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(48),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        OrgSection(
                          key: _keys[PageSection.org],
                          data: data,
                          layout: widget.layout,
                          revoked: _revoked,
                          onSelectAccount: _selectAndShow,
                          onRevokedChanged: _setRevoked,
                          onRevokeAll: _revokeAll,
                          onRestoreAll: _restoreAll,
                        ),
                        BasisSection(key: _keys[PageSection.basis], data: data),
                        ReportSection(
                          key: _keys[PageSection.report],
                          data: data,
                          account: account,
                          revoked: _revoked,
                          training: _training,
                          onRevokeAll: _revokeAll,
                          scan: widget.report,
                        ),
                        PageFooter(data: data),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: _TopBar(dark: _onDark, onGo: _goTo),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: Colors.white,
      body: LayoutBuilder(
        builder: (context, c) {
          if (c.maxWidth >= minPageWidth) return page;
          // 데스크톱 전용 화면입니다. 창이 좁으면 배치를 바꾸지 않고 가로로 밀어 봅니다.
          final media = MediaQuery.of(context);
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: MediaQuery(
              data: media.copyWith(size: Size(minPageWidth, c.maxHeight)),
              child: SizedBox(
                width: minPageWidth,
                height: c.maxHeight,
                child: page,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 화면 폭 전체에 붙어 있는 유리 메뉴. 내용이 그 밑으로 지나가며 비칩니다.
class _TopBar extends StatelessWidget {
  const _TopBar({required this.dark, required this.onGo});

  final bool dark;
  final void Function(PageSection) onGo;

  @override
  Widget build(BuildContext context) {
    final color = dark ? onNight : ink;

    return GlassBar(
      dark: dark,
      child: SizedBox(
        height: barHeight,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1264),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: gutter - 8),
              child: Row(
                children: [
                  Semantics(
                    button: true,
                    label: '맨 위로',
                    excludeSemantics: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => onGo(PageSection.top),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 11,
                        ),
                        child: RiscopeLogo(size: 24, color: color),
                      ),
                    ),
                  ),
                  const Spacer(),
                  for (final (section, label) in _anchors)
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => onGo(section),
                      child: Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        alignment: Alignment.center,
                        child: KText(
                          label,
                          style: tsSub.copyWith(
                            color: color,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(width: 10),
                  PrimaryButton(
                    '리포트',
                    small: true,
                    dark: dark,
                    onPressed: () => onGo(PageSection.report),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
