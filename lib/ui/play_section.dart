import 'package:flutter/material.dart';

import '../exposure.dart';
import '../labels.dart';
import '../models.dart';
import '../report.dart' show groupLabel;
import '../play.dart';
import 'app_shell.dart' show barHeight;
import 'common.dart';
import 'props.dart';
import 'rehearsal_section.dart' show calloutBody, stageView;
import 'stage.dart';
import 'theme.dart';

/// 사고 종류마다 놓는 3D 소품.
const _propFor = {
  'phishing': 'mail',
  'vendor': 'card',
  'stale': 'key',
  'link': 'docs',
};

enum _Phase { pick, attack, defend, result }

/// 직접 해 보는 구간.
///
/// 사고를 하나 고르고, 공격자가 되어 블록을 눌러 자료를 열고, 비밀번호가 적힌 자료를 열면 그 계정으로
/// 넘어갑니다. 그다음 방어자가 되어 권한을 끊고 같은 공격을 다시 돌려 봅니다.
/// 규칙은 lib/play.dart 에 있고, 여기는 그 상태를 보여 주고 누른 것을 전달하기만 합니다.
class PlaySection extends StatefulWidget {
  const PlaySection({
    super.key,
    required this.data,
    required this.layout,
    required this.onDetail,
    this.initialScenario,
  });

  final OrgData data;
  final StageLayout layout;

  /// 이 계정의 자세한 계산(리허설 구간)으로 갑니다.
  final ValueChanged<String> onDetail;

  /// 처음부터 이 번호의 사고로 시작합니다. 시연용 주소에서 씁니다.
  final int? initialScenario;

  @override
  State<PlaySection> createState() => _PlaySectionState();
}

class _PlaySectionState extends State<PlaySection> {
  late final List<Scenario> _scenarios = scenariosFor(widget.data);

  var _phase = _Phase.pick;
  Scenario? _scenario;
  AttackRun? _run;

  /// 방금 연 자료.
  String? _last;

  DefenseGoal? _goal;
  final Set<String> _cut = {};
  DefenseResult? _result;

  /// 막기 전, 공격이 끝까지 갔을 때 열린 레코드 수.
  int _lootBefore = 0;

  OrgData get data => widget.data;

  @override
  void initState() {
    super.initState();
    final i = widget.initialScenario;
    if (i != null && i >= 0 && i < _scenarios.length) _start(_scenarios[i]);
  }

  void _start(Scenario s) {
    _scenario = s;
    _run = AttackRun(data, s.account);
    _last = null;
    _cut.clear();
    _result = null;
    _goal = null;
    _phase = _Phase.attack;
  }

  void _open(String id) {
    final run = _run!;
    if (run.open(id)) {
      setState(() => _last = id);
    } else if (run.isOpen(id)) {
      setState(() => _last = id);
    }
  }

  void _openRest() => setState(() {
    final run = _run!;
    final rest = run.unopened.toList();
    rest.forEach(run.open);
    if (rest.isNotEmpty) _last = _mostSensitive(rest);
  });

  void _login(Account a) => setState(() => _run!.login(a.id));

  void _toDefense() => setState(() {
    final run = _run!..playOut();
    _lootBefore = run.loot.records;
    _goal ??= defenseGoalFor(data, _scenario!.account);
    _cut.clear();
    _phase = _Phase.defend;
  });

  void _toggleCut(String id, bool cut) => setState(() {
    if (!cut) {
      _cut.remove(id);
    } else if (_cut.length < _goal!.budget) {
      _cut.add(id);
    }
  });

  void _replay() => setState(() {
    _result = replay(data, _scenario!.account, _goal!, {..._cut});
    _phase = _Phase.result;
  });

  void _showAnswer() => setState(() {
    _cut
      ..clear()
      ..addAll([for (final g in _goal!.best.grants) g.id]);
    _result = replay(data, _scenario!.account, _goal!, {..._cut});
  });

  String _mostSensitive(Iterable<String> ids) {
    final list = [for (final id in ids) data.resource(id)]
      ..sort((a, b) {
        final g = gradeFor(a.piiTypes).index
            .compareTo(gradeFor(b.piiTypes).index);
        return g != 0 ? g : b.records.compareTo(a.records);
      });
    return list.first.id;
  }

  Map<String, Color> get _colors => {
    for (final r in data.resources) r.id: gradeFill(gradeFor(r.piiTypes)),
  };

  Rect get _view =>
      widget.layout.kit != null ? const Rect.fromLTRB(0, 0, 1, 1) : stageView;

  @override
  Widget build(BuildContext context) {
    final body = switch (_phase) {
      _Phase.pick => _pick(context),
      _Phase.attack => _attack(context),
      _Phase.defend => _defend(context),
      _Phase.result => _resultView(context),
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(gutter, barHeight + 24, gutter, 110),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: body,
        ),
      ),
    );
  }

  /// 구간마다 같은 머리: 큰 두 줄, 설명, 버튼들.
  Widget _head(
    String first,
    Widget second,
    String note,
    List<Widget> actions, {
    String? strong,
  }) {
    return Column(
      children: [
        KText(first, textAlign: TextAlign.center, style: sectionTitle),
        second,
        const SizedBox(height: 14),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: KText(
            note,
            textAlign: TextAlign.center,
            style: tsBody.copyWith(color: inkSoft),
          ),
        ),
        if (strong != null) ...[
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: KText(
              strong,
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
          children: actions,
        ),
        const SizedBox(height: 28),
      ],
    );
  }

  // ---------------------------------------------------------------- 사고 고르기

  Widget _pick(BuildContext context) {
    return Column(
      children: [
        KText(
          '어떤 사고부터\n해 볼까요',
          textAlign: TextAlign.center,
          style: sectionTitle,
        ),
        const SizedBox(height: 14),
        KText(
          '공격자가 되어 자료를 직접 열어 보고, 그다음 직접 막아 봅니다.',
          textAlign: TextAlign.center,
          style: tsBody.copyWith(color: inkSoft),
        ),
        const SizedBox(height: 36),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final s in _scenarios)
              Expanded(
                child: _ScenarioChoice(
                  scenario: s,
                  onTap: () => setState(() => _start(s)),
                ),
              ),
          ],
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- 공격

  Widget _attack(BuildContext context) {
    final run = _run!;
    final loot = run.loot;
    final openable = run.openable;
    final pending = run.pendingLogins;
    final names = run.identities.map((a) => a.name).join(', ');
    final last = _last == null ? null : data.resource(_last!);
    // 공격이 끝나면 막아 볼 것이 있는지부터 봅니다. 소유자 계정이 털린 사고는 권한으로 막을 수 없습니다.
    final goal = run.finished
        ? (_goal ??= defenseGoalFor(data, _scenario!.account))
        : null;

    StageCallout describe(String id) {
      final r = data.resource(id);
      final String body;
      if (run.isOpen(id)) {
        body = r.unlocks.isEmpty
            ? calloutBody(r)
            : '${r.unlocks.map((a) => data.account(a).name).join(', ')} 계정의 비밀번호가 있습니다';
      } else if (run.canOpen(id)) {
        body = '눌러서 열어 보세요';
      } else {
        body = '지금 가진 계정으로는 열리지 않습니다';
      }
      return StageCallout(
        id: id,
        title: run.isOpen(id) || run.canOpen(id) ? r.name : '잠긴 자료',
        body: body,
        color: run.isOpen(id) || run.canOpen(id)
            ? gradeFill(gradeFor(r.piiTypes))
            : inkFaint,
      );
    }

    return Column(
      children: [
        _head(
          _scenario!.title,
          run.opened.isEmpty
              ? KText(
                  '옅게 켜진 블록을 눌러 열어 보세요',
                  textAlign: TextAlign.center,
                  style: sectionTitle,
                )
              : TweenAnimationBuilder<double>(
                  tween: Tween(end: loot.records.toDouble()),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 400),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, _) => KText(
                    '개인정보 레코드 ${formatNumber(v.round())}건을 열었습니다',
                    textAlign: TextAlign.center,
                    style: sectionTitle.copyWith(fontFeatures: tabular),
                  ),
                ),
          '손에 넣은 계정: $names. '
          '열 수 있는 자료 ${formatNumber(openable.length)}개 가운데 ${formatNumber(run.opened.length)}개를 열었습니다.',
          [
            for (final (r, a) in pending)
              PrimaryButton(
                "'${r.name}'의 비밀번호로 ${a.name} 계정에 로그인",
                onPressed: () => _login(a),
              ),
            if (run.finished && goal!.defensible)
              PrimaryButton('이제 막아 보기', onPressed: _toDefense)
            else if (run.finished)
              PrimaryButton(
                '다른 사고 해 보기',
                onPressed: () => setState(() => _phase = _Phase.pick),
              )
            else if (run.unopened.isNotEmpty)
              QuietButton(
                '남은 ${formatNumber(run.unopened.length)}개 모두 열기',
                onPressed: _openRest,
              ),
            // 막을 수 없는 사고로 끝났으면 위의 '다른 사고 해 보기'가 같은 일을 합니다.
            if (!run.finished || goal!.defensible)
              QuietButton(
                '다른 사고 고르기',
                onPressed: () => setState(() => _phase = _Phase.pick),
              ),
          ],
          strong: pending.isNotEmpty
              ? '비밀번호가 적힌 자료를 열었습니다. 이 비밀번호로 다른 계정에 들어갈 수 있습니다.'
              : goal == null || goal.defensible
              ? null
              : goal.locked > 0
              ? '이 계정이 소유한 자료라 권한을 끊어서는 막을 수 없는 사고입니다. 2단계 인증으로 계정 자체를 지켜야 합니다.'
              : '이 사고로 열리는 개인정보 자료가 없어 막을 것이 없습니다.',
        ),
        BlockStage(
          layout: widget.layout,
          view: _view,
          radius: 40,
          // 열 수 있는 자료는 옅게, 내가 연 자료는 또렷하게 켭니다.
          levels: {for (final id in openable) id: run.isOpen(id) ? 1.0 : 0.45},
          colors: _colors,
          pinned: [if (_last != null) describe(_last!)],
          describe: describe,
          onTap: _open,
          semanticLabel:
              '자료 ${formatNumber(data.resources.length)}개를 블록으로 세운 그림. '
              '열 수 있는 ${formatNumber(openable.length)}개 가운데 ${formatNumber(run.opened.length)}개를 열었습니다.',
        ),
        const SizedBox(height: 16),
        const KText(
          '옅은 색은 열 수 있는 자료, 진한 색은 내가 연 자료입니다. 색은 민감 등급, 높이는 레코드 수입니다.',
          style: tsCaption,
        ),
        const SizedBox(height: 40),
        if (last != null) _Opened(resource: last, data: data),
      ],
    );
  }

  // ---------------------------------------------------------------- 막기

  Widget _defend(BuildContext context) {
    final goal = _goal!;
    final run = _run!;
    final what = goal.highOnly ? '민감 등급 높음 자료' : '개인정보가 든 자료';
    final left = goal.budget - _cut.length;

    StageCallout describe(String id) {
      final r = data.resource(id);
      return StageCallout(
        id: id,
        title: r.name,
        body: goal.targets.contains(id)
            ? '지켜야 하는 자료입니다'
            : run.isOpen(id)
            ? calloutBody(r)
            : '공격자가 닿지 못한 자료입니다',
        color: run.isOpen(id) ? gradeFill(gradeFor(r.piiTypes)) : inkFaint,
      );
    }

    return Column(
      children: [
        _head(
          '이번에는 막아 보세요',
          KText(
            '$what ${formatNumber(goal.targets.length)}개를 지켜야 합니다',
            textAlign: TextAlign.center,
            style: sectionTitle,
          ),
          '방금 공격은 개인정보 레코드 ${formatNumber(_lootBefore)}건을 열었습니다. '
              '끊을 수 있는 권한은 ${formatNumber(goal.budget)}건입니다. 아래에서 고른 뒤 같은 공격을 다시 돌립니다.'
              '${goal.locked == 0 ? '' : ' 회수할 수 없는 권한으로 열리는 자료 ${formatNumber(goal.locked)}개는 목표에서 뺐습니다.'}',
          [
            PrimaryButton(
              '같은 공격 다시 돌리기',
              onPressed: _cut.isEmpty ? null : _replay,
            ),
            QuietButton(
              '공격부터 다시 하기',
              onPressed: () => setState(() => _start(_scenario!)),
            ),
          ],
        ),
        BlockStage(
          layout: widget.layout,
          view: _view,
          radius: 40,
          // 지켜야 하는 자료만 또렷하게, 공격자가 연 나머지는 옅게 둡니다.
          levels: {
            for (final id in run.opened)
              id: goal.targets.contains(id) ? 1.0 : 0.3,
          },
          colors: _colors,
          pinned: [for (final id in goal.targets.take(2)) describe(id)],
          describe: describe,
          semanticLabel:
              '지켜야 하는 자료 ${formatNumber(goal.targets.length)}개에 색이 들어와 있습니다.',
        ),
        const SizedBox(height: 40),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KText(
                left == 0
                    ? '${formatNumber(goal.budget)}건을 모두 골랐습니다'
                    : '끊을 권한을 고르세요. ${formatNumber(left)}건 남았습니다',
                style: tsTitle,
              ),
              const SizedBox(height: 6),
              const KText(
                '공격자가 거쳐 간 계정이 가진 권한 가운데, 지켜야 하는 자료나 다른 계정으로 넘어가는 길목을 여는 것들입니다.',
                style: tsSub,
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < goal.choices.length; i++) ...[
                if (i > 0) const Divider(),
                _CutRow(
                  data: data,
                  grant: goal.choices[i],
                  cut: _cut.contains(goal.choices[i].id),
                  locked: left == 0 && !_cut.contains(goal.choices[i].id),
                  onChanged: (v) => _toggleCut(goal.choices[i].id, v),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- 결과

  Widget _resultView(BuildContext context) {
    final goal = _goal!;
    final result = _result!;
    final after = result.run.loot.records;
    final best = goal.best.grants;
    final what = goal.highOnly ? '민감 등급 높음 자료' : '개인정보가 든 자료';
    final bestNames = best
        .map(
          (g) => "'${data.resource(g.resource).name}'의 ${_holder(data, g)} 권한",
        )
        .join(', ');
    final String compare;
    if (!goal.best.possible) {
      compare = '회수할 수 없는 권한으로 이어져 있어 완전히 끊을 수는 없는 사고입니다.';
    } else if (result.held && _cut.length <= best.length) {
      compare = '가장 적게 끊는 답과 같은 ${formatNumber(best.length)}건으로 막았습니다.';
    } else {
      compare = '가장 적게 끊는 답은 ${formatNumber(best.length)}건입니다: $bestNames.';
    }

    StageCallout describe(String id) {
      final r = data.resource(id);
      final open = result.run.isOpen(id);
      return StageCallout(
        id: id,
        title: r.name,
        body: open
            ? (goal.targets.contains(id) ? '막지 못했습니다' : calloutBody(r))
            : _run!.isOpen(id)
            ? '이번에는 열리지 않았습니다'
            : '공격자가 닿지 못한 자료입니다',
        color: open ? gradeFill(gradeFor(r.piiTypes)) : inkFaint,
      );
    }

    return Column(
      children: [
        _head(
          result.held
              ? '막았습니다'
              : '아직 ${formatNumber(result.leaked.length)}개가 열립니다',
          KText(
            '$what ${formatNumber(goal.targets.length)}개 중 ${formatNumber(goal.targets.length - result.leaked.length)}개를 지켰습니다',
            textAlign: TextAlign.center,
            style: sectionTitle,
          ),
          '권한 ${formatNumber(_cut.length)}건을 끊고 같은 공격을 다시 돌렸습니다. '
          '열리는 개인정보 레코드가 ${formatNumber(_lootBefore)}건에서 ${formatNumber(after)}건이 됐습니다.',
          [
            if (result.held)
              PrimaryButton(
                '다른 사고 해 보기',
                onPressed: () => setState(() => _phase = _Phase.pick),
              )
            else
              PrimaryButton(
                '다시 막아 보기',
                onPressed: () => setState(() {
                  _cut.clear();
                  _phase = _Phase.defend;
                }),
              ),
            if (goal.best.possible &&
                !(result.held && _cut.length <= best.length))
              QuietButton('가장 적게 끊는 답 보기', onPressed: _showAnswer),
            QuietButton(
              '이 계정 자세히 보기',
              onPressed: () => widget.onDetail(_scenario!.account.id),
            ),
          ],
          strong: compare,
        ),
        BlockStage(
          layout: widget.layout,
          view: _view,
          radius: 40,
          levels: {for (final id in result.run.opened) id: 1.0},
          colors: _colors,
          pinned: [for (final id in result.leaked.take(2)) describe(id)],
          describe: describe,
          semanticLabel:
              '다시 돌린 공격에서 열린 자료 ${formatNumber(result.run.opened.length)}개에 색이 들어와 있습니다.',
        ),
        const SizedBox(height: 16),
        const KText('색이 들어온 블록은 권한을 끊은 뒤에도 열리는 자료입니다.', style: tsCaption),
      ],
    );
  }
}

/// 권한을 가진 쪽의 이름: 그룹이면 그룹, 아니면 계정.
String _holder(OrgData data, Grant g) =>
    g.isGroup ? groupLabel(data, g.grantee) : data.account(g.grantee).name;

/// 고를 수 있는 사고 하나. 소품 그림과 제목, 한 줄 설명입니다.
class _ScenarioChoice extends StatefulWidget {
  const _ScenarioChoice({required this.scenario, required this.onTap});

  final Scenario scenario;
  final VoidCallback onTap;

  @override
  State<_ScenarioChoice> createState() => _ScenarioChoiceState();
}

class _ScenarioChoiceState extends State<_ScenarioChoice> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.scenario;
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      label: s.title,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(
              children: [
                // 마우스를 올리면 소품이 살짝 떠오릅니다.
                AnimatedSlide(
                  offset: Offset(0, _hover && !still ? -0.05 : 0),
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  child: SizedBox(
                    height: 170,
                    child: Center(
                      child: PropImage(_propFor[s.kind] ?? 'folder', 190),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                KText(
                  s.title,
                  textAlign: TextAlign.center,
                  style: tsHeadline.copyWith(
                    decoration: _hover ? TextDecoration.underline : null,
                  ),
                ),
                const SizedBox(height: 6),
                KText(s.detail, textAlign: TextAlign.center, style: tsSub),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 방금 연 자료에 무엇이 들어 있었는지.
class _Opened extends StatelessWidget {
  const _Opened({required this.resource, required this.data});

  final Resource resource;
  final OrgData data;

  @override
  Widget build(BuildContext context) {
    final r = resource;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: KText('방금 연 자료: ${r.name}', style: tsTitle)),
              GradeMark(gradeFor(r.piiTypes)),
            ],
          ),
          const SizedBox(height: 8),
          if (r.hasPii) ...[
            PiiLine(r.piiTypes, size: 15),
            const SizedBox(height: 6),
          ],
          KText(
            '${r.hasPii ? '${formatNumber(r.records)}건. ' : ''}${r.rationale}',
            style: tsBody.copyWith(fontSize: 15, color: inkSoft),
          ),
        ],
      ),
    );
  }
}

/// 막기 단계에서 끊을지 고르는 권한 한 줄.
class _CutRow extends StatelessWidget {
  const _CutRow({
    required this.data,
    required this.grant,
    required this.cut,
    required this.locked,
    required this.onChanged,
  });

  final OrgData data;
  final Grant grant;
  final bool cut;

  /// 고를 수 있는 건수를 다 써서 더 끊을 수 없는지.
  final bool locked;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final r = data.resource(grant.resource);
    final level = grant.level == 'edit' ? '편집' : '보기';
    final last = grant.lastAccessDays == null
        ? ''
        : ', 마지막 열람 ${grant.lastAccessDays}일 전';
    return Opacity(
      opacity: locked ? 0.45 : 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  KText(
                    r.name,
                    style: tsBody.copyWith(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w500,
                      color: cut ? inkFaint : ink,
                      decoration: cut ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  KText(
                    '${_holder(data, grant)}${grant.isGroup ? '에' : '에게'} 준 $level 권한. ${grant.reason}$last',
                    style: tsSub.copyWith(fontSize: 13.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Tooltip(
              message: cut ? '다시 열기' : '끊기',
              child: InkSwitch(value: !cut, onChanged: (on) => onChanged(!on)),
            ),
          ],
        ),
      ),
    );
  }
}
