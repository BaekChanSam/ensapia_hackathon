import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../classification_check.dart';
import '../labels.dart';
import '../models.dart';
import '../platform/open_url.dart';
import '../platform/print_doc.dart';
import '../report.dart';
import '../scan_import.dart' show ImportReport;
import 'app_shell.dart' show barHeight;
import 'classification_sheet.dart';
import 'common.dart';
import 'props.dart';
import 'theme.dart';

/// 계산 기준과 한계를 묻고 답하는 꼴로 모은 구간.
class BasisSection extends StatefulWidget {
  const BasisSection({super.key, required this.data});

  final OrgData data;

  @override
  State<BasisSection> createState() => _BasisSectionState();
}

class _BasisSectionState extends State<BasisSection> {
  /// 펼쳐 둔 질문.
  final _open = <int>{0};

  @override
  Widget build(BuildContext context) {
    final data = widget.data;

    final items = <(String, String, Widget?)>[
      (
        '이 숫자가 실제 피해 규모인가요?',
        '아닙니다. 선택한 계정에 직접 준 권한과 소속 그룹에 준 권한을 합쳐, 그 계정으로 열 수 있는 자료를 셉니다. '
            '권한 표에서 확인되는 범위만 보여 주며, 실제로 열람이나 반출이 있었다는 뜻이 아닙니다.',
        null,
      ),
      (
        '레코드 수는 사람 수와 같은가요?',
        '다릅니다. 자료에 담긴 행 수를 더한 값이라, 같은 사람이 여러 자료에 있으면 여러 번 세어집니다.',
        null,
      ),
      (
        '민감 등급은 어떻게 정하나요?',
        '높음은 주민등록번호·건강 정보·계정 비밀번호가 있거나, 이름에 주소·계좌·생년월일이 결합된 자료입니다. '
            '중간은 이름에 연락처·학번 등이 결합됐거나 얼굴 사진·영상인 자료, 낮음은 이름만 또는 학과만 있는 자료입니다. '
            '조직이 스스로 점검하기 위한 기준이며 법적 판단이 아닙니다.',
        null,
      ),
      (
        '개인정보 종류는 누가 분류했나요?',
        data.org.isSample
            ? '${data.org.classificationSource}. 앱은 저장된 분류 결과를 읽어 보여 주고, 실행 중에는 AI를 호출하지 않습니다. '
                  '분류 결과는 열 이름 키워드 규칙으로 한 번 더 확인하며, 지금 데이터에서는 '
                  '${formatNumber(data.resources.length)}개 중 ${formatNumber(matchedCount(data))}개가 일치합니다.'
            : '두 가지를 봅니다. 열 이름에 든 낱말(이름, 연락처, 주민번호 같은 것)과, 스캔이 시트 앞쪽 20행에서 세어 온 '
                  '값의 모양(주민등록번호, 전화번호, 이메일, 계좌번호)입니다. 열 이름이 "비고"여도 값이 주민등록번호면 잡습니다. '
                  '스캔 파일에는 셀 값이 없고 몇 행이 그 모양이었는지만 들어 있습니다. 시트가 아닌 파일은 파일 이름만 봅니다.',
        TextLink(
          '자료 ${formatNumber(data.resources.length)}개의 분류 보기',
          dark: true,
          onTap: () =>
              showSheet(context, (_) => ClassificationSheet(data: data)),
        ),
      ),
      (
        '먼저 회수할 권한은 어떻게 고르나요?',
        '권한 하나를 회수했을 때 자료가 닫히는 계정 수에 그 자료의 레코드 수를 곱해 큰 순서로 놓습니다. '
            '다른 경로가 남아 있어 닫히지 않는 계정은 세지 않습니다.',
        null,
      ),
      if (data.resources.any((r) => r.unlocks.isNotEmpty))
        (
          '다른 계정으로 번지는 것도 계산하나요?',
          '합니다. 연 자료에 다른 계정의 비밀번호가 적혀 있으면 그 계정으로 넘어가 여는 자료까지 따라갑니다. '
              '리허설의 큰 숫자는 바로 열리는 범위이고, 번지는 범위는 그 아래에 따로 적습니다. '
              '"민감 높음 자료 길 끊기"는 권한 표를 그래프로 보고, 그 자료로 가는 길을 모두 끊는 가장 적은 권한 회수를 '
              '최소 컷으로 구합니다. 건수가 같으면 오래 쓰지 않은 권한을 먼저 고릅니다.',
          null,
        ),
      (
        '훈련 메일은 실제로 발송되나요?',
        '발송되지 않습니다. 화면 안에서만 동작하는 체험이고, 어떤 선택도 밖으로 전송하지 않습니다. '
            '링크를 눌렀다는 것은 그 선택을 했다는 뜻일 뿐 계정이 탈취됐다는 뜻이 아닙니다.',
        null,
      ),
      (
        '계산이 맞는지 어떻게 확인했나요?',
        data.org.isSample
            ? '노출 범위와 정리 효과를 앱 코드와 별개인 스크립트(tool/build_data.py)로도 계산해, '
                  '자동 테스트에서 두 값을 대조합니다.'
            : '예시 조직 데이터로 노출 범위와 정리 효과를 앱 코드와 별개인 스크립트(tool/build_data.py)로도 계산해, '
                  '자동 테스트에서 두 값을 대조합니다. 올린 스캔 파일도 같은 계산 코드로 셉니다.',
        null,
      ),
      if (!data.org.isSample)
        (
          '정리 후보는 어떻게 찾나요?',
          '스캔 결과에서 규칙에 맞는 권한을 찾습니다. 링크만 있으면 누구나 여는 개인정보 자료, '
              '조직 밖 계정이 편집할 수 있는 개인정보 자료, 조직 전체에 열린 민감 등급 높음 자료, '
              '6개월 넘게 고치지 않았는데 조직 밖 권한이 남은 개인정보 자료, '
              '1년 넘게 고치지 않은 민감 자료의 편집 권한입니다. 소유자 권한은 후보로 올리지 않습니다.',
          null,
        ),
      (
        data.org.isSample ? '여기 나오는 조직은 실제인가요?' : '올린 스캔 파일은 어디로 가나요?',
        data.org.isSample
            ? '${data.org.name}은(는) 꾸며 낸 조직입니다. 계정 ${formatNumber(data.accounts.length)}개, '
                  '자료 ${formatNumber(data.resources.length)}개, 권한 ${formatNumber(data.grants.length)}건 모두 가상 데이터이며 실제 개인정보는 들어 있지 않습니다. '
                  '기준일은 ${data.org.today}, 행사 종료일은 ${data.org.eventEnded}입니다.'
            : '어디로도 가지 않습니다. 이 브라우저 안에서만 읽어 계산하고, 창을 닫으면 사라집니다. '
                  '스캔 기준일은 ${data.org.today}입니다.',
        null,
      ),
    ];

    return Padding(
      padding: EdgeInsets.fromLTRB(gutter, barHeight + (40), gutter, 96),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Propped(
            props: const [
              SideProp('calc', top: 120, width: 200, gap: 56),
              SideProp('lens', right: true, top: 340, width: 210, gap: 48),
            ],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                KText(
                  '계산 기준과 한계',
                  textAlign: TextAlign.center,
                  style: sectionTitle.copyWith(color: onNight),
                ),
                SizedBox(height: 48),
                const Divider(color: nightLine),
                for (var i = 0; i < items.length; i++) ...[
                  _Question(
                    question: items[i].$1,
                    answer: items[i].$2,
                    extra: items[i].$3,
                    open: _open.contains(i),
                    onToggle: () => setState(() {
                      _open.contains(i) ? _open.remove(i) : _open.add(i);
                    }),
                  ),
                  const Divider(color: nightLine),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 누르면 답이 펼쳐지는 질문 한 줄.
class _Question extends StatelessWidget {
  const _Question({
    required this.question,
    required this.answer,
    required this.extra,
    required this.open,
    required this.onToggle,
  });

  final String question;
  final String answer;

  /// 답 아래에 붙이는 링크.
  final Widget? extra;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Row(
                children: [
                  Expanded(
                    child: KText(
                      question,
                      style: tsHeadline.copyWith(fontSize: 19, color: onNight),
                    ),
                  ),
                  const SizedBox(width: 16),
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: duration,
                    child: CustomPaint(
                      size: const Size(14, 8),
                      painter: const ChevronPainter(
                        onNightSoft,
                        down: true,
                        stroke: 2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: duration,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: open
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 26, right: 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      KText(
                        answer,
                        style: tsBody.copyWith(
                          fontSize: 16,
                          color: onNightSoft,
                          fontFeatures: tabular,
                        ),
                      ),
                      if (extra != null) ...[
                        const SizedBox(height: 12),
                        extra!,
                      ],
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// 점검 결과를 정리한 흰 종이: 무엇이 열리는지, 왜 위험한지, 무엇을 하면 되는지.
/// 같은 내용을 PDF 로 저장하거나 글자로 복사할 수 있습니다.
class ReportSection extends StatelessWidget {
  const ReportSection({
    super.key,
    required this.data,
    required this.account,
    required this.revoked,
    required this.training,
    required this.onRevokeAll,
    this.scan,
  });

  final OrgData data;
  final Account account;
  final Set<String> revoked;
  final TrainingChoice? training;

  /// 드라이브 스캔을 올렸을 때의 읽기 결과. PDF 의 "읽는 법"에 적습니다.
  final ImportReport? scan;
  final void Function(Iterable<String> ids) onRevokeAll;

  @override
  Widget build(BuildContext context) {
    final r = buildReport(data, account, revoked: revoked, training: training);
    final g = buildGuide(r, scan: scan);

    Future<void> copy() async {
      await Clipboard.setData(ClipboardData(text: reportText(r, scan: scan)));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          width: 300,
          backgroundColor: nightCard,
          duration: Duration(seconds: 2),
          content: KText('리포트를 글자로 복사했습니다.', textAlign: TextAlign.center),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(gutter, barHeight + (24), gutter, 96),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Propped(
            props: const [
              SideProp('clipboard', right: true, top: 30, width: 168, gap: -52),
            ],
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(40),
              child: Padding(
                padding: EdgeInsets.fromLTRB(48, 48, 48, 44),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    KText(
                      g.title,
                      style: tsLargeTitle.copyWith(
                        fontSize: 34,
                        letterSpacing: -1.0,
                      ),
                    ),
                    const SizedBox(height: 16),
                    KText(
                      g.lead,
                      style: tsBody.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    const KText(ReportGuide.ways, style: tsSub),
                    const SizedBox(height: 22),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        PrimaryButton(
                          'PDF로 저장',
                          onPressed: () =>
                              printDocument(reportHtml(r, scan: scan)),
                        ),
                        QuietButton('글자로 복사', onPressed: copy),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _Heading(
                      g.groupsTitle,
                      g.groups.isEmpty
                          ? '이 계정으로 열리는 개인정보 자료가 없습니다.'
                          : ReportGuide.groupsIntro,
                    ),
                    for (final group in g.groups)
                      _Group(
                        title: group.title,
                        children: [
                          _Pairs([
                            ('왜 위험한가', group.kind.why),
                            ('이렇게 하세요', group.kind.advice),
                          ]),
                          for (final i in group.items)
                            _Line(
                              i.resource.name,
                              '위험도 ${gradeLabel(i.grade)}',
                              sub: insideText(i.resource),
                              note: i.cut ? '공유도 끊으세요' : null,
                            ),
                        ],
                      ),
                    if (g.plainText case final t?) ...[
                      const SizedBox(height: 18),
                      KText(t, style: tsCaption),
                    ],
                    if (g.cuts.isNotEmpty) ...[
                      _Heading(g.cutsTitle, g.cutIntro),
                      for (final (n, c) in g.cuts.indexed)
                        _Group(
                          title: '${n + 1}. ${c.resource.name}',
                          trailing: c.resource.hasPii
                              ? insideText(c.resource)
                              : null,
                          children: [
                            _Pairs([
                              for (final t in c.grants) ...[
                                ('열려 있는 대상', t.who),
                                if (t.why case final why?) ('끊어야 하는 이유', why),
                                ('끊는 방법', t.how),
                              ],
                            ], link: c.resource.link),
                          ],
                        ),
                    ],
                    const _Heading(
                      ReportGuide.accountTitle,
                      ReportGuide.accountIntro,
                    ),
                    const _Bullets(ReportGuide.accountTips),
                    const _Heading(ReportGuide.notesTitle, null),
                    _Bullets(g.notes),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 리포트의 큰 묶음 제목과 그 아래 한두 문장.
class _Heading extends StatelessWidget {
  const _Heading(this.title, this.intro);

  final String title;
  final String? intro;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 44),
        KText(title, style: tsTitle),
        if (intro != null) ...[
          const SizedBox(height: 6),
          KText(intro!, style: tsSub),
        ],
      ],
    );
  }
}

/// 리포트 안의 한 묶음. 제목 아래에 가는 선으로 나눈 줄들을 둡니다.
class _Group extends StatelessWidget {
  const _Group({required this.title, required this.children, this.trailing});

  final String title;
  final String? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 28),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(child: KText(title, style: tsHeadline)),
            if (trailing != null)
              KText(trailing!, style: tsSub.copyWith(fontFeatures: tabular)),
          ],
        ),
        const SizedBox(height: 10),
        const Divider(color: ink, thickness: 1.2, height: 1.2),
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const Divider(),
          children[i],
        ],
      ],
    );
  }
}

/// 왼쪽에 물음, 오른쪽에 답을 둔 줄들. [link] 가 있으면 맨 아래에 파일을 여는 글자를 둡니다.
class _Pairs extends StatelessWidget {
  const _Pairs(this.pairs, {this.link});

  final List<(String, String)> pairs;
  final String? link;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, (label, text)) in pairs.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 132,
                    child: KText(label, style: tsSub.copyWith(fontSize: 15.5)),
                  ),
                  Expanded(
                    child: KText(text, style: tsBody.copyWith(fontSize: 15.5)),
                  ),
                ],
              ),
            ),
          if (link != null)
            Padding(
              padding: const EdgeInsets.only(left: 130, top: 6),
              child: TextLink('드라이브에서 파일 열기', onTap: () => openUrl(link!)),
            ),
        ],
      ),
    );
  }
}

/// 자료 한 줄. 왼쪽에 이름과 들어 있는 것, 오른쪽에 위험도.
class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.sub, this.note});

  final String label;
  final String value;

  /// 이름 아래에 작게 적는 글.
  final String? sub;

  /// 값 왼쪽에 굵게 적는 할 일.
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KText(
                  label,
                  style: tsBody.copyWith(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (sub != null) KText(sub!, style: tsCaption),
              ],
            ),
          ),
          const SizedBox(width: 16),
          if (note != null) ...[
            KText(
              note!,
              style: tsSub.copyWith(color: ink, fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 14),
          ],
          SizedBox(
            width: 84,
            child: KText(value, textAlign: TextAlign.right, style: tsSub),
          ),
        ],
      ),
    );
  }
}

/// 점을 찍은 줄들.
class _Bullets extends StatelessWidget {
  const _Bullets(this.items);

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final t in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 10, right: 12),
                    child: Container(
                      width: 4,
                      height: 4,
                      decoration: const BoxDecoration(
                        color: inkSoft,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  Expanded(
                    child: KText(t, style: tsBody.copyWith(fontSize: 15.5)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 화면 맨 아래의 안내.
class PageFooter extends StatelessWidget {
  const PageFooter({super.key, required this.data});

  final OrgData data;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 56),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Divider(color: nightLine),
              const SizedBox(height: 32),
              const Align(
                alignment: Alignment.centerLeft,
                child: RiscopeLogo(size: 24, color: onNight),
              ),
              const SizedBox(height: 14),
              KText(
                data.org.isSample
                    ? '${data.org.name}은(는) 꾸며 낸 조직입니다. '
                          '화면에 나오는 계정, 자료, 권한은 모두 가상 데이터이며 실제 개인정보는 들어 있지 않습니다.'
                    : '${data.org.name}의 드라이브 스캔 결과입니다. 이 브라우저 안에서만 계산하고 어디에도 보내지 않습니다.',
                style: tsCaption.copyWith(color: onNightFaint),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
