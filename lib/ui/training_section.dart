import 'package:flutter/material.dart';

import '../exposure.dart';
import '../labels.dart';
import '../models.dart';
import '../report.dart';
import 'app_shell.dart' show barHeight;
import 'common.dart';
import 'theme.dart';

const _senderAddress = 'no-reply@drive-share-notice.example';
const _sampleDocName = '2026 봄축제 정산 자료';

/// 훈련 메일이 미끼로 삼는 자료 이름.
///
/// 예시 조직에서는 정해 둔 이름을 씁니다. 올린 스캔에서는 그 계정이 실제로 열 수 있는 자료 가운데
/// 개인정보가 가장 많은 것을 고릅니다. 받는 사람이 아는 자료 이름이어야 속기 쉬운 메일이 되기 때문입니다.
String trainingLure(OrgData data, Exposure exposure) {
  if (data.org.isSample) return _sampleDocName;
  final open =
      [
        for (final r in data.resources)
          if (exposure.canOpen(r.id)) r,
      ]..sort(
        (a, b) => b.records != a.records
            ? b.records.compareTo(a.records)
            : a.name.compareTo(b.name),
      );
  if (open.isNotEmpty) return open.first.name;
  return data.resources.isEmpty ? '공유 문서' : data.resources.first.name;
}

/// 받침에 따라 '을' 또는 '를'을 고릅니다. 한글로 끝나지 않으면 '을(를)'.
String objectParticle(String word) {
  if (word.isEmpty) return '을(를)';
  final c = word.runes.last;
  if (c < 0xAC00 || c > 0xD7A3) return '을(를)';
  return (c - 0xAC00) % 28 == 0 ? '를' : '을';
}

/// 훈련 메일 체험.
///
/// 화면 안에서만 동작합니다. 실제 메일을 보내지 않고 선택을 밖으로 전송하지 않습니다.
/// 메일에서 고른 행동을 [onChoice]로 알려 줍니다.
class TrainingSection extends StatefulWidget {
  const TrainingSection({
    super.key,
    required this.data,
    required this.account,
    required this.exposure,
    required this.choice,
    required this.onChoice,
    required this.onShowExposure,
  });

  final OrgData data;
  final Account account;

  /// 지금 권한 상태에서 이 계정의 노출 범위.
  final Exposure exposure;

  /// 이미 고른 행동. 없으면 메일부터 보여 줍니다.
  final TrainingChoice? choice;
  final ValueChanged<TrainingChoice> onChoice;
  final VoidCallback onShowExposure;

  @override
  State<TrainingSection> createState() => _TrainingSectionState();
}

class _TrainingSectionState extends State<TrainingSection> {
  /// 결과를 보여 주는 중인지. 아니면 메일을 보여 줍니다.
  late bool _answered = widget.choice != null;

  @override
  void didUpdateWidget(TrainingSection old) {
    super.didUpdateWidget(old);
    // 계정을 바꾸면 그 계정의 받은편지함으로 다시 시작합니다.
    if (old.account.id != widget.account.id) _answered = false;
  }

  void _choose(TrainingChoice c) {
    widget.onChoice(c);
    setState(() => _answered = true);
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final choice = widget.choice;

    final intro = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KText('${account.name} 님에게\n이런 메일이 온다면', style: sectionTitle),
        const SizedBox(height: 16),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: KText(
            '계정을 빼앗는 흔한 방법은 로그인을 다시 하라는 메일입니다. '
            '오른쪽 메일에서 어떻게 할지 골라 보세요. '
            '실제 메일이 아니고, 어떤 버튼을 눌러도 밖으로 전송되는 것은 없습니다.',
            style: tsBody.copyWith(color: inkSoft),
          ),
        ),
      ],
    );

    final card = Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(32),
      child: Padding(
        padding: EdgeInsets.all(36),
        child: AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _answered && choice != null
              ? _Result(
                  data: widget.data,
                  account: account,
                  exposure: widget.exposure,
                  choice: choice,
                  onShowExposure: widget.onShowExposure,
                  onAgain: () => setState(() => _answered = false),
                )
              : _Mail(
                  account: account,
                  docName: trainingLure(widget.data, widget.exposure),
                  onChoose: _choose,
                ),
        ),
      ),
    );

    final envelope = Image.asset(
      'assets/objects/mail.png',
      width: 300,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => const SizedBox(),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(20, barHeight + 12, 20, 100),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Container(
            decoration: BoxDecoration(
              color: mist,
              borderRadius: BorderRadius.circular(44),
            ),
            padding: const EdgeInsets.all(64),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 5,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12, right: 40),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [intro, const SizedBox(height: 36), envelope],
                    ),
                  ),
                ),
                Expanded(flex: 6, child: card),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Mail extends StatelessWidget {
  const _Mail({
    required this.account,
    required this.docName,
    required this.onChoose,
  });

  final Account account;
  final String docName;
  final ValueChanged<TrainingChoice> onChoose;

  @override
  Widget build(BuildContext context) {
    Widget meta(String k, String v) => Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 64, child: KText(k, style: tsCaption)),
          Expanded(
            child: KText(v, style: tsCaption.copyWith(color: ink)),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        KText(
          "[긴급] '$docName' 접근 권한이 오늘 만료됩니다",
          style: tsTitle.copyWith(fontSize: 22),
        ),
        const SizedBox(height: 14),
        meta('보낸 사람', '드라이브 공유 알림 <$_senderAddress>'),
        meta('받는 사람', '${account.name} (${account.role})'),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Divider(),
        ),
        KText(
          '안녕하세요, ${account.name}님.\n\n'
          "공유 드라이브 보안 정책이 바뀌어 오늘 18시 이후에는 기존 로그인으로 '$docName'${objectParticle(docName)} 열 수 없습니다. "
          '아래에서 계정을 다시 확인해 주세요.\n\n'
          '확인하지 않으면 공유받은 자료 전체의 접근이 정지됩니다.',
          style: tsBody.copyWith(fontSize: 15.5),
        ),
        const SizedBox(height: 22),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            PrimaryButton(
              '계정 다시 확인하기',
              onPressed: () => onChoose(TrainingChoice.clicked),
            ),
            QuietButton(
              '의심 메일로 신고',
              onPressed: () => onChoose(TrainingChoice.reported),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const KText('이 메일은 발신 전용입니다.', style: tsCaption),
      ],
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({
    required this.data,
    required this.account,
    required this.exposure,
    required this.choice,
    required this.onShowExposure,
    required this.onAgain,
  });

  final OrgData data;
  final Account account;
  final Exposure exposure;
  final TrainingChoice choice;
  final VoidCallback onShowExposure;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) {
    final s = summarize(data, exposure);
    final clicked = choice == TrainingChoice.clicked;

    Widget clue(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 10, right: 10),
            child: Container(
              width: 5,
              height: 5,
              decoration: const BoxDecoration(
                color: ink,
                shape: BoxShape.circle,
              ),
            ),
          ),
          Expanded(child: KText(text, style: tsBody.copyWith(fontSize: 15.5))),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        KText(
          clicked ? '훈련 메일이었습니다' : '신고했습니다. 훈련 메일이 맞습니다',
          style: tsTitle.copyWith(fontSize: 26, letterSpacing: -0.7),
        ),
        const SizedBox(height: 8),
        KText(
          clicked
              ? '계정이 실제로 탈취된 것은 아닙니다. 지금 확인된 것은 이 메일의 버튼을 눌렀다는 선택 하나입니다.'
              : '의심 메일로 신고하는 쪽을 골랐습니다. 다만 훈련을 잘 마쳐도 ${account.name} 계정에 붙은 권한은 그대로 남아 있습니다.',
          style: tsBody.copyWith(fontSize: 15.5, color: inkSoft),
        ),
        SheetLabel('같은 메일로 ${account.name} 계정이 실제로 탈취된다면'),
        KText(
          s.records == 0
              ? '자료 ${formatNumber(s.resources)}개가 열리지만 개인정보가 든 자료는 없습니다.'
              : '개인정보 레코드 ${formatNumber(s.records)}건이 든 자료 ${formatNumber(s.resources)}개가 열립니다. '
                    '${s.high == 0 ? '민감 등급 높음 자료는 없습니다.' : '그중 ${formatNumber(s.high)}개는 민감 등급 높음입니다.'}',
          style: tsBody.copyWith(fontSize: 15.5, fontFeatures: tabular),
        ),
        const SheetLabel('이 메일에서 볼 수 있었던 단서'),
        clue(
          '보낸 주소 drive-share-notice.example 은 '
          '${data.org.isSample ? '운영위원회가' : '구글이'} 쓰는 주소가 아닙니다.',
        ),
        clue('"오늘 만료", "전체 정지"처럼 서두르게 만드는 말이 있습니다.'),
        clue('문서를 여는 링크가 아니라 계정 확인(로그인)을 요구합니다.'),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            PrimaryButton('노출 범위 보기', onPressed: onShowExposure),
            QuietButton('메일 다시 보기', onPressed: onAgain),
          ],
        ),
      ],
    );
  }
}
