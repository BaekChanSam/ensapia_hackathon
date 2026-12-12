import 'package:flutter/material.dart';

import '../exposure.dart';

// 글자, 버튼, 바탕은 흑백만 씁니다. 색은 3D 물건과 민감 등급 표시에만 있습니다.
const ink = Color(0xFF000000);
const inkSoft = Color(0xFF6E6E73);
const inkFaint = Color(0xFF8E8E93);
const hairline = Color(0x1F000000);
const fill = Color(0x0F000000);

/// 밝은 구간 사이에 끼우는 옅은 회색 면.
const mist = Color(0xFFF5F5F7);

// 검은 구간에서 쓰는 색.
const night = Color(0xFF000000);
const onNight = Color(0xFFFFFFFF);
const onNightSoft = Color(0xB3FFFFFF);
const onNightFaint = Color(0x80FFFFFF);
const nightLine = Color(0x2EFFFFFF);
const nightFill = Color(0x1FFFFFFF);
const nightCard = Color(0xFF1C1C1E);

/// 숫자 폭을 맞춰 값이 바뀔 때 글자가 흔들리지 않게 합니다.
const tabular = [FontFeature.tabularFigures()];

// 글꼴은 Pretendard. 크기와 자간은 애플 시스템 글꼴의 큰 제목 규격에 맞췄습니다.
const tsLargeTitle = TextStyle(
  fontSize: 56,
  fontWeight: FontWeight.w700,
  letterSpacing: -1.7,
  height: 1.22,
  color: ink,
);
const tsTitle = TextStyle(
  fontSize: 24,
  fontWeight: FontWeight.w600,
  letterSpacing: -0.5,
  height: 1.3,
  color: ink,
);
const tsHeadline = TextStyle(
  fontSize: 18,
  fontWeight: FontWeight.w600,
  letterSpacing: -0.3,
  height: 1.35,
  color: ink,
);
const tsBody = TextStyle(
  fontSize: 17,
  fontWeight: FontWeight.w400,
  letterSpacing: -0.2,
  height: 1.6,
  color: ink,
);
const tsSub = TextStyle(
  fontSize: 15,
  fontWeight: FontWeight.w400,
  letterSpacing: -0.15,
  height: 1.5,
  color: inkSoft,
);
const tsCaption = TextStyle(
  fontSize: 13,
  fontWeight: FontWeight.w400,
  letterSpacing: -0.1,
  height: 1.45,
  color: inkSoft,
);

/// 첫 화면의 큰 제목. 둘째 줄이 한 줄에 들어가도록 창 폭에 맞춰 크기를 정합니다.
TextStyle displayStyle(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;
  if (w < 1200) return tsLargeTitle;
  final size = (w * 0.045).clamp(54.0, 68.0);
  return tsLargeTitle.copyWith(
    fontSize: size,
    letterSpacing: -size * 0.032,
    height: 1.18,
  );
}

/// 구간마다 쓰는 제목. 첫 화면의 큰 제목보다 한 단계 작습니다.
final sectionTitle = tsLargeTitle.copyWith(fontSize: 48, letterSpacing: -1.5);

/// 구간의 좌우 여백.
const gutter = 32.0;

/// 데스크톱 화면 전용입니다. 창이 이보다 좁으면 줄이지 않고 가로로 밀어 봅니다.
const minPageWidth = 1024.0;

ThemeData buildTheme() {
  return ThemeData(
    useMaterial3: true,
    colorScheme: const ColorScheme.light(
      primary: ink,
      onPrimary: Colors.white,
      surface: Colors.white,
      onSurface: ink,
    ),
    fontFamily: 'Pretendard',
    scaffoldBackgroundColor: Colors.white,
    splashFactory: NoSplash.splashFactory,
    highlightColor: const Color(0x0A000000),
    hoverColor: const Color(0x08000000),
    dividerTheme: const DividerThemeData(
      color: hairline,
      thickness: 0.6,
      space: 0.6,
    ),
    textTheme: const TextTheme(bodyMedium: tsBody, bodySmall: tsCaption),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: const TextStyle(
        fontFamily: 'Pretendard',
        fontSize: 12.5,
        color: Colors.white,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      waitDuration: const Duration(milliseconds: 150),
    ),
  );
}

/// 민감 등급 색. 3D 블록의 색과 같습니다.
Color gradeFill(Grade g) => switch (g) {
  Grade.high => const Color(0xFFF03A2E),
  Grade.medium => const Color(0xFFFF8A1F),
  Grade.low => const Color(0xFFF7BE16),
  Grade.none => const Color(0xFF2F74FF),
};
