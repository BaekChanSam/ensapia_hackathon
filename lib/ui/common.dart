import 'dart:ui' show FontVariation, ImageFilter;

import 'package:flutter/material.dart';

import '../exposure.dart';
import '../labels.dart';
import 'theme.dart';

/// 한글 낱말 중간에서 줄이 바뀌지 않게, 글자 사이에 보이지 않는 이음표(U+2060)를 넣습니다.
/// 줄은 띄어쓴 자리에서만 바뀝니다.
String keepAll(String s) {
  bool hangul(int c) => c >= 0xAC00 && c <= 0xD7A3;
  bool space(int c) => c == 0x20 || c == 0x0A;
  final out = StringBuffer();
  final runes = s.runes.toList();
  for (var i = 0; i < runes.length; i++) {
    out.writeCharCode(runes[i]);
    if (i + 1 == runes.length) break;
    final a = runes[i], b = runes[i + 1];
    if ((hangul(a) || hangul(b)) && !space(a) && !space(b)) {
      out.writeCharCode(0x2060);
    }
  }
  return out.toString();
}

InlineSpan _keepAllSpan(InlineSpan span) => span is TextSpan
    ? TextSpan(
        text: span.text == null ? null : keepAll(span.text!),
        style: span.style,
        children: span.children?.map(_keepAllSpan).toList(),
      )
    : span;

/// [Text]와 같지만 한글 낱말을 쪼개지 않고 줄을 바꿉니다.
class KText extends StatelessWidget {
  const KText(
    String this.data, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  }) : span = null;

  const KText.rich(
    InlineSpan this.span, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  }) : data = null;

  final String? data;
  final InlineSpan? span;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    return data != null
        ? Text(
            keepAll(data!),
            style: style,
            maxLines: maxLines,
            overflow: overflow,
            textAlign: textAlign,
          )
        : Text.rich(
            _keepAllSpan(span!),
            style: style,
            maxLines: maxLines,
            overflow: overflow,
            textAlign: textAlign,
          );
  }
}

/// 유리 재질 면. 뒤를 흐리게 하고 반투명 면과 테두리를 얹습니다.
/// 뒤에 비칠 것이 있는 곳(3D 그림 위 말풍선)에만 씁니다.
/// 고대비 설정에서는 흐림 없이 불투명한 면으로 바꿉니다.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(24),
    this.radius = 24,
    this.thick = false,
    this.shadow = true,
    this.dark = false,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  /// 글이 잘 읽히게 더 불투명한 면을 씁니다.
  final bool thick;
  final bool shadow;

  /// 어두운 그림 위에 놓는 어두운 유리.
  final bool dark;

  /// 테두리 색. 없으면 밝은 가는 선.
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final opaque = MediaQuery.highContrastOf(context);
    final r = BorderRadius.circular(radius);
    final tint = dark ? const Color(0xFF1C1C1E) : Colors.white;
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        color: opaque ? tint : tint.withValues(alpha: thick ? 0.82 : 0.6),
        borderRadius: r,
        border: Border.all(
          width: borderColor == null ? 1 : 1.5,
          color:
              borderColor ??
              (opaque ? hairline : Colors.white.withValues(alpha: 0.75)),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(padding: padding, child: child),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: shadow
            ? const [
                BoxShadow(
                  color: Color(0x1F000000),
                  blurRadius: 24,
                  offset: Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: r,
        child: opaque
            ? surface
            : BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                child: surface,
              ),
      ),
    );
  }
}

/// 화면 위에 붙는 유리 띠. 내용이 그 밑으로 흐르며 비칩니다.
class GlassBar extends StatelessWidget {
  const GlassBar({super.key, required this.child, this.dark = false});

  final Widget child;

  /// 검은 구간 위를 지날 때 쓰는 어두운 띠.
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final opaque = MediaQuery.highContrastOf(context);
    final tint = dark ? Colors.black : Colors.white;
    final surface = AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
      decoration: BoxDecoration(
        color: opaque ? tint : tint.withValues(alpha: dark ? 0.62 : 0.72),
        border: Border(
          bottom: BorderSide(color: dark ? nightLine : hairline, width: 0.6),
        ),
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
    return ClipRect(
      child: opaque
          ? surface
          : BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: surface,
            ),
    );
  }
}

/// 창 안에서 내용을 나누는 소제목.
class SheetLabel extends StatelessWidget {
  const SheetLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 6),
      child: KText(
        text,
        style: tsSub.copyWith(fontWeight: FontWeight.w600, color: ink),
      ),
    );
  }
}

String gradeName(Grade g) =>
    g == Grade.none ? '개인정보 없음' : '민감 ${gradeLabel(g)}';

/// 민감 등급 표시: 등급 색 점과 글자.
class GradeMark extends StatelessWidget {
  const GradeMark(this.grade, {super.key});

  final Grade grade;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: gradeFill(grade),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: KText(
            gradeName(grade),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tsCaption.copyWith(
              fontWeight: grade == Grade.high
                  ? FontWeight.w700
                  : FontWeight.w500,
              color: grade == Grade.high ? ink : inkSoft,
            ),
          ),
        ),
      ],
    );
  }
}

/// 개인정보 종류를 쉼표로 이어 쓴 한 줄. 특히 위험한 종류는 굵은 검정으로 씁니다.
class PiiLine extends StatelessWidget {
  const PiiLine(this.codes, {super.key, this.size = 13.5, this.maxLines});

  final List<String> codes;
  final double size;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    return KText.rich(
      TextSpan(
        children: [
          for (var i = 0; i < codes.length; i++) ...[
            if (i > 0) const TextSpan(text: ', '),
            TextSpan(
              text: piiLabel(codes[i]),
              style: criticalPii.contains(codes[i])
                  ? const TextStyle(color: ink, fontWeight: FontWeight.w600)
                  : null,
            ),
          ],
        ],
      ),
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: tsSub.copyWith(fontSize: size),
    );
  }
}

/// 값이 바뀌면 숫자가 굴러가듯 바뀌는 글자.
class AnimatedCount extends StatelessWidget {
  const AnimatedCount(this.value, {super.key, required this.style});

  final int value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.toDouble()),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 500),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => KText(
        formatNumber(v.round()),
        style: style.copyWith(fontFeatures: tabular),
      ),
    );
  }
}

/// 알약 모양의 주요 버튼. 밝은 구간에서는 검정, 검은 구간에서는 흰색입니다.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.dark = false,
    this.small = false,
  });

  final String label;
  final VoidCallback? onPressed;

  /// 검은 구간 위에 놓이는지.
  final bool dark;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final bg = dark ? onNight : ink;
    final fg = dark ? night : Colors.white;
    return Material(
      color: enabled ? bg : (dark ? nightFill : fill),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onPressed,
        child: Padding(
          padding: small
              ? const EdgeInsets.symmetric(horizontal: 16, vertical: 8)
              : const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          child: KText(
            label,
            textAlign: TextAlign.center,
            style: tsBody.copyWith(
              fontSize: small ? 14 : 16,
              height: 1.25,
              fontWeight: FontWeight.w600,
              color: enabled ? fg : (dark ? onNightFaint : inkFaint),
            ),
          ),
        ),
      ),
    );
  }
}

/// 알약 모양의 보조 버튼.
class QuietButton extends StatelessWidget {
  const QuietButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.dark = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: dark ? nightFill : fill,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          child: KText(
            label,
            textAlign: TextAlign.center,
            style: tsBody.copyWith(
              fontSize: 16,
              height: 1.25,
              fontWeight: FontWeight.w600,
              color: dark ? onNight : ink,
            ),
          ),
        ),
      ),
    );
  }
}

/// 글자만 있는 이동 링크. 끝에 꺾쇠를 붙입니다.
class TextLink extends StatelessWidget {
  const TextLink(
    this.text, {
    super.key,
    required this.onTap,
    this.chevron = true,
    this.dark = false,
  });

  final String text;
  final VoidCallback onTap;
  final bool chevron;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            KText(
              text,
              style: tsSub.copyWith(
                color: dark ? onNight : ink,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (chevron) ...[
              const SizedBox(width: 4),
              CustomPaint(
                size: const Size(6, 10),
                painter: ChevronPainter(dark ? onNight : ink),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ChevronPainter extends CustomPainter {
  const ChevronPainter(this.color, {this.down = false, this.stroke = 1.8});

  final Color color;

  /// 아래를 가리키는 꺾쇠로 그릴지. 기본은 오른쪽.
  final bool down;

  /// 선 굵기.
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final p = down
        ? (Path()
            ..moveTo(0.8, 0.8)
            ..lineTo(size.width / 2, size.height - 0.8)
            ..lineTo(size.width - 0.8, 0.8))
        : (Path()
            ..moveTo(0.8, 0.8)
            ..lineTo(size.width - 0.8, size.height / 2)
            ..lineTo(0.8, size.height - 0.8));
    canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(ChevronPainter old) =>
      old.color != color || old.down != down || old.stroke != stroke;
}

/// 검정 스위치. 켜짐은 검정, 꺼짐은 옅은 회색 길 위에 흰 손잡이가 움직입니다.
class InkSwitch extends StatelessWidget {
  const InkSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.dark = false,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    return Semantics(
      toggled: value,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: Padding(
          // 누르는 영역을 44pt 높이로 넓힙니다.
          padding: const EdgeInsets.symmetric(vertical: 6.5),
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeOut,
            width: 51,
            height: 31,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: value
                  ? (dark ? onNight : ink)
                  : (dark ? nightFill : const Color(0x29000000)),
              borderRadius: BorderRadius.circular(16),
            ),
            child: AnimatedAlign(
              duration: duration,
              curve: Curves.easeOut,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 27,
                height: 27,
                decoration: BoxDecoration(
                  color: dark && value ? night : Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 4,
                      offset: Offset(0, 2),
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

/// 몇 가지 중 하나를 고르는 구획 선택기.
class Segmented<T> extends StatelessWidget {
  const Segmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (value, label) in options)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(value),
                child: Semantics(
                  button: true,
                  selected: value == selected,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: value == selected
                          ? Colors.white
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: value == selected
                          ? const [
                              BoxShadow(
                                color: Color(0x1F000000),
                                blurRadius: 6,
                                offset: Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: KText(
                      label,
                      style: tsSub.copyWith(
                        fontSize: 13.5,
                        color: ink,
                        fontWeight: value == selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        fontFeatures: tabular,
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
}

/// 가운데에 뜨는 흰 창. 오른쪽 위 "완료"로 닫습니다.
class Sheet extends StatelessWidget {
  const Sheet({
    super.key,
    required this.title,
    required this.child,
    this.maxWidth = 560,
    this.closeLabel = '완료',
  });

  final String title;
  final Widget child;
  final double maxWidth;
  final String closeLabel;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(32),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 20, 14, 6),
                child: Row(
                  children: [
                    Expanded(child: KText(title, style: tsHeadline)),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      style: TextButton.styleFrom(foregroundColor: ink),
                      child: KText(
                        closeLabel,
                        style: tsBody.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(28, 6, 28, 30),
                  child: child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showSheet(BuildContext context, WidgetBuilder builder) =>
    showDialog<void>(
      context: context,
      barrierColor: const Color(0x66000000),
      builder: builder,
    );

/// Riscope 표식. 한쪽이 움푹 파인 둥근 덩어리 하나입니다.
class RiscopeMark extends StatelessWidget {
  const RiscopeMark({super.key, this.size = 22, this.color = ink});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size.square(size), painter: _MarkPainter(color));
  }
}

/// 표식과 글자를 나란히 놓은 로고. 글자는 DynaPuff 를 굵기 560 으로 씁니다.
class RiscopeLogo extends StatelessWidget {
  const RiscopeLogo({super.key, this.size = 20, this.color = ink});

  /// 표식 한 변의 길이. 글자는 이 값의 0.86배 크기입니다.
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        RiscopeMark(size: size, color: color),
        SizedBox(width: size * 0.28),
        Text(
          'Riscope',
          style: TextStyle(
            fontFamily: 'DynaPuff',
            fontVariations: const [FontVariation('wght', 560)],
            fontSize: size * 0.86,
            height: 1.15,
            letterSpacing: 0,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.color);

  final Color color;

  // 100x100 칸에 그린 덩어리의 곡선 점. 여섯 개씩 한 곡선입니다.
  static const _start = Offset(47, 4);
  static const _curves = <double>[
    58, 4, 65, 10, 65, 19, //
    65, 30, 53, 33, 50, 42,
    48, 50, 53, 57, 62, 56,
    71, 55, 75, 45, 85, 45,
    92, 45, 96, 50, 96, 55,
    94, 79, 75, 96, 50, 96,
    25, 96, 4, 76, 4, 50,
    4, 25, 22, 4, 47, 4,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 100;
    final path = Path()..moveTo(_start.dx * k, _start.dy * k);
    for (var i = 0; i < _curves.length; i += 6) {
      path.cubicTo(
        _curves[i] * k,
        _curves[i + 1] * k,
        _curves[i + 2] * k,
        _curves[i + 3] * k,
        _curves[i + 4] * k,
        _curves[i + 5] * k,
      );
    }
    canvas.drawPath(path..close(), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color;
}
