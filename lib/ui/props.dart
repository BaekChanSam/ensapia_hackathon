import 'package:flutter/material.dart';

/// Blender 로 만든 3D 소품 그림 하나. assets/objects 에서 이름으로 찾습니다.
class PropImage extends StatelessWidget {
  const PropImage(this.name, this.width, {super.key});

  final String name;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/objects/$name.png',
      width: width,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => const SizedBox(),
    );
  }
}

/// 본문 옆 여백에 놓는 소품 하나.
class SideProp {
  const SideProp(
    this.name, {
    this.right = false,
    required this.top,
    this.width = 190,
    this.gap = 28,
    this.depth = 0.07,
  });

  final String name;

  /// 오른쪽 여백에 놓을지. 기본은 왼쪽입니다.
  final bool right;

  /// 본문 위쪽 끝에서 내려온 거리(px).
  final double top;

  /// 그림 폭(px).
  final double width;

  /// 본문과 소품 사이 간격(px). 음수면 그만큼 본문 위에 걸칩니다.
  final double gap;

  /// 화면을 내릴 때 본문보다 더 움직이는 정도.
  final double depth;
}

/// [child] 양옆 여백에 소품을 띄웁니다.
///
/// 소품은 본문 밖에 그리고 누르기를 받지 않습니다. 여백이 좁아 절반도 보이지 않는
/// 소품은 그리지 않습니다.
class Propped extends StatelessWidget {
  const Propped({super.key, required this.props, required this.child});

  final List<SideProp> props;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context).width;
    return LayoutBuilder(
      builder: (context, constraints) {
        final margin = (screen - constraints.maxWidth) / 2;
        final shown = [
          for (final p in props)
            if (margin >= p.gap + p.width * 0.5) p,
        ];
        if (shown.isEmpty) return child;
        return Stack(
          clipBehavior: Clip.none,
          fit: StackFit.passthrough,
          children: [
            child,
            for (final p in shown)
              Positioned(
                left: p.right ? null : -(p.gap + p.width),
                right: p.right ? -(p.gap + p.width) : null,
                top: p.top,
                width: p.width,
                child: IgnorePointer(
                  child: _Drift(
                    depth: p.depth,
                    child: PropImage(p.name, p.width),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// 화면을 내릴 때 [child] 를 본문보다 조금 더 움직여 앞에 떠 있는 것처럼 보이게 합니다.
class _Drift extends StatelessWidget {
  const _Drift({required this.depth, required this.child});

  final double depth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final position = Scrollable.maybeOf(context)?.position;
    if (position == null) return child;
    final screen = MediaQuery.sizeOf(context).height;
    return AnimatedBuilder(
      animation: position,
      builder: (context, child) {
        // 소품이 화면 가운데에 올 때 제자리에 놓입니다.
        var shift = 0.0;
        final box = context.findRenderObject();
        if (box is RenderBox && box.hasSize && box.attached) {
          final y = box.localToGlobal(Offset.zero).dy + box.size.height / 2;
          shift = ((y - screen / 2) * depth).clamp(-60.0, 60.0);
        }
        return Transform.translate(offset: Offset(0, shift), child: child);
      },
      child: child,
    );
  }
}
