import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../classification_check.dart';
import '../labels.dart';
import '../models.dart';
import '../report.dart';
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
        '노출 범위와 정리 효과를 앱 코드와 별개인 스크립트(tool/build_data.py)로도 계산해, '
            '자동 테스트에서 두 값을 대조합니다.',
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

/// 리허설 결과를 한 장으로 정리한 흰 종이. 같은 내용을 글자로 복사할 수 있습니다.
class ReportSection extends StatelessWidget {
  const ReportSection({
    super.key,
    required this.data,
    required this.account,
    required this.revoked,
    required this.training,
    required this.onRevokeAll,
  });

  final OrgData data;
  final Account account;
  final Set<String> revoked;
  final TrainingChoice? training;
  final void Function(Iterable<String> ids) onRevokeAll;

  static const _shown = 4;

  @override
  Widget build(BuildContext context) {
    final r = buildReport(data, account, revoked: revoked, training: training);

    String change(int b, int a, String unit) => b == a
        ? '${formatNumber(a)}$unit'
        : '${formatNumber(b)} → ${formatNumber(a)}$unit';

    Future<void> copy() async {
      await Clipboard.setData(ClipboardData(text: reportText(r)));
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
                      '${account.name} 계정 리허설 리포트',
                      style: tsLargeTitle.copyWith(
                        fontSize: 34,
                        letterSpacing: -1.0,
                      ),
                    ),
                    const SizedBox(height: 10),
                    KText(
                      '${data.org.name}, ${account.role}\n'
                      '기준일 ${data.org.today}. 훈련 메일 체험: ${trainingLabel(training)}.',
                      style: tsSub,
                    ),
                    const SizedBox(height: 22),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        PrimaryButton('글자로 복사', onPressed: copy),
                        if (r.remainingCandidates.isNotEmpty)
                          QuietButton(
                            '남은 정리 후보 ${formatNumber(r.remainingCandidates.length)}건 회수',
                            onPressed: () => onRevokeAll([
                              for (final g in r.remainingCandidates) g.id,
                            ]),
                          ),
                      ],
                    ),
                    _Group(
                      title: '노출 범위',
                      trailing: r.revokedGrants.isEmpty
                          ? '권한 정리 전'
                          : '권한 정리 전 → 후',
                      children: [
                        _Line(
                          '개인정보 레코드',
                          change(r.before.records, r.after.records, '건'),
                          note: reductionText(
                            r.before.records,
                            r.after.records,
                          ),
                        ),
                        _Line(
                          '열 수 있는 자료',
                          change(r.before.resources, r.after.resources, '개'),
                        ),
                        _Line(
                          '민감 등급 높음 자료',
                          change(r.before.high, r.after.high, '개'),
                        ),
                      ],
                    ),
                    _Group(
                      title:
                          '회수했다고 가정한 권한 ${formatNumber(r.revokedGrants.length)}건',
                      children: [
                        if (r.revokedGrants.isEmpty)
                          const _Empty('아직 회수한 권한이 없습니다.'),
                        for (final g in r.revokedGrants.take(_shown))
                          _Line(
                            data.resource(g.resource).name,
                            granteeText(data, g),
                          ),
                        if (r.revokedGrants.length > _shown)
                          _Empty(
                            '그 밖에 ${formatNumber(r.revokedGrants.length - _shown)}건은 복사한 글에 들어 있습니다.',
                          ),
                      ],
                    ),
                    _Group(
                      title:
                          '정리 뒤에도 열리는 민감 등급 높음 자료 ${formatNumber(r.remainingHigh.length)}개',
                      children: [
                        if (r.remainingHigh.isEmpty)
                          const _Empty('남아 있는 민감 등급 높음 자료가 없습니다.'),
                        for (final x in r.remainingHigh.take(_shown))
                          _Line(x.name, '${formatNumber(x.records)}건'),
                        if (r.remainingHigh.length > _shown)
                          _Empty(
                            '그 밖에 ${formatNumber(r.remainingHigh.length - _shown)}개는 복사한 글에 들어 있습니다.',
                          ),
                      ],
                    ),
                    _Group(
                      title: '조직 전체',
                      trailing: '계정 ${formatNumber(data.accounts.length)}개 기준',
                      children: [
                        _Line(
                          '계정 하나가 탈취될 때 열리는 레코드 평균',
                          change(
                            r.orgBefore.averageRecords,
                            r.orgAfter.averageRecords,
                            '건',
                          ),
                          note: reductionText(
                            r.orgBefore.averageRecords,
                            r.orgAfter.averageRecords,
                          ),
                        ),
                        _Line(
                          '민감 등급 높음 자료에 닿는 계정',
                          change(
                            r.orgBefore.accountsReachingHigh,
                            r.orgAfter.accountsReachingHigh,
                            '개',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 28),
                    const KText(
                      '권한 표에서 확인되는 범위만 계산했습니다. 실제 열람이나 반출이 있었다는 뜻이 아닙니다. '
                      '레코드 수는 자료의 행 수 합계이며 사람 수와 다릅니다. '
                      '민감 등급은 자체 점검 기준이며 법적 판단이 아닙니다.',
                      style: tsCaption,
                    ),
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
        const SizedBox(height: 36),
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

/// 왼쪽에 이름, 오른쪽에 값을 둔 한 줄.
class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.note});

  final String label;
  final String value;

  /// 값 옆에 붙이는 줄어든 비율.
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          Expanded(child: KText(label, style: tsBody.copyWith(fontSize: 15.5))),
          const SizedBox(width: 16),
          if (note != null) ...[
            KText(note!, style: tsSub.copyWith(fontFeatures: tabular)),
            const SizedBox(width: 10),
          ],
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 240),
            child: KText(
              value,
              textAlign: TextAlign.right,
              style: tsBody.copyWith(
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
                fontFeatures: tabular,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: KText(text, style: tsSub),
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
