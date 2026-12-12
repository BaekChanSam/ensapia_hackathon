// "내 드라이브로 해 보기"가 점검 창을 열고, 두 버튼이 각자 할 일을 하는지 확인합니다.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riscope/models.dart';
import 'package:riscope/ui/drive_check_sheet.dart';
import 'package:riscope/ui/hero_section.dart';
import 'package:riscope/ui/theme.dart';

void main() {
  const url = 'https://script.google.com/macros/s/TEST/exec';
  late OrgData data;

  setUpAll(() {
    data = OrgData.fromJson(
      jsonDecode(File('assets/data/org.json').readAsStringSync())
          as Map<String, dynamic>,
    );
  });

  String plain(Widget w) => w is Text
      ? (w.data ?? w.textSpan?.toPlainText() ?? '').replaceAll('⁠', '')
      : '\u0000';
  Finder text(String s) => find.byWidgetPredicate((w) => plain(w) == s);

  Future<void> pumpHero(
    WidgetTester tester, {
    required String scanUrl,
    required VoidCallback onPick,
  }) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            controller: scroll,
            child: HeroSection(
              data: data,
              scroll: scroll,
              onStart: () {},
              onBasis: () {},
              onPickScan: onPick,
              scanUrl: scanUrl,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('점검 주소가 있으면 점검 창을 먼저 연다. 결과 파일 올리기는 창을 닫고 파일 고르기를 부른다', (tester) async {
    var picked = 0;
    await pumpHero(tester, scanUrl: url, onPick: () => picked++);
    await tester.tap(text('내 드라이브로 해 보기'));
    await tester.pumpAndSettle();
    expect(find.byType(DriveCheckSheet), findsOneWidget);
    expect(picked, 0);

    await tester.tap(text('받은 결과 파일 올리기'));
    await tester.pumpAndSettle();
    expect(find.byType(DriveCheckSheet), findsNothing);
    expect(picked, 1);
  });

  testWidgets('점검 주소가 없으면 파일 고르기를 바로 부른다', (tester) async {
    var picked = 0;
    await pumpHero(tester, scanUrl: '', onPick: () => picked++);
    await tester.tap(text('내 드라이브로 해 보기'));
    await tester.pumpAndSettle();
    expect(find.byType(DriveCheckSheet), findsNothing);
    expect(picked, 1);
  });

  testWidgets('드라이브 점검 시작은 점검 주소를 열고 창은 그대로 둔다', (tester) async {
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: DriveCheckSheet(url: url, onUpload: () {}, open: opened.add),
        ),
      ),
    );
    await tester.tap(text('드라이브 점검 시작'));
    await tester.pumpAndSettle();
    expect(opened, [url]);
    expect(find.byType(DriveCheckSheet), findsOneWidget);
  });
}
