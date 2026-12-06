// 직접 해 보는 구간의 흐름: 사고 고르기 -> 블록을 눌러 열기 -> 로그인해서 넘어가기 -> 막기 -> 다시 돌리기.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riscope/models.dart';
import 'package:riscope/play.dart';
import 'package:riscope/ui/app_shell.dart';
import 'package:riscope/ui/common.dart';
import 'package:riscope/ui/play_section.dart';
import 'package:riscope/ui/rehearsal_section.dart';
import 'package:riscope/ui/stage.dart';
import 'package:riscope/ui/theme.dart';

void main() {
  late OrgData data;
  late StageLayout layout;

  setUpAll(() {
    data = OrgData.fromJson(
      jsonDecode(File('assets/data/org.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    layout = StageLayout.fromJson(
      jsonDecode(File('assets/stage/tiles.json').readAsStringSync())
          as Map<String, dynamic>,
    );
  });

  Future<void> pumpApp(WidgetTester tester, {int? scenario}) async {
    tester.view.physicalSize = const Size(1440, 12000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: AppShell(
          data: data,
          layout: layout,
          options: LaunchOptions(scenario: scenario),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // 화면의 글에는 한글 낱말이 쪼개지지 않게 하는 이음표(U+2060)가 들어 있어, 빼고 비교합니다.
  String plain(Widget w) => w is Text
      ? (w.data ?? w.textSpan?.toPlainText() ?? '').replaceAll('⁠', '')
      : '\u0000';
  Finder inPlay(bool Function(String) test) => find.descendant(
    of: find.byType(PlaySection),
    matching: find.byWidgetPredicate((w) => test(plain(w))),
  );
  Finder text(String s) => inPlay((t) => t == s);
  Finder has(String s) => inPlay((t) => t.contains(s));

  /// 무대에서 자료 [id] 의 블록 윗면을 누릅니다.
  Future<void> tapBlock(WidgetTester tester, String id) async {
    final stage = find.descendant(
      of: find.byType(PlaySection),
      matching: find.byType(BlockStage),
    );
    final box = tester.getRect(stage);
    final top = layout.tile(id)!.top;
    await tester.tapAt(
      box.topLeft +
          Offset(
            (top.dx - stageView.left) / stageView.width * box.width,
            (top.dy - stageView.top) / stageView.height * box.height,
          ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('사고를 고르면 그 계정으로 공격이 시작된다', (tester) async {
    await pumpApp(tester);
    expect(text('어떤 사고부터\n해 볼까요'), findsOneWidget);
    expect(text('송태민 계정이 아직 살아 있다'), findsOneWidget);
    expect(text('최민서 님이 피싱 메일에 속았다'), findsOneWidget);
    expect(text('스튜디오 온 계정이 해킹당했다'), findsOneWidget);

    await tap(tester, '스튜디오 온 계정이 해킹당했다');
    expect(text('옅게 켜진 블록을 눌러 열어 보세요'), findsOneWidget);
    expect(has('열 수 있는 자료 4개 가운데 0개를 열었습니다'), findsOneWidget);
  });

  testWidgets('블록을 누르면 자료가 열리고, 잠긴 블록은 열리지 않는다', (tester) async {
    await pumpApp(tester, scenario: 0); // 전년도 위원장
    await tapBlock(tester, 'r05'); // 위원장만 여는 보험 명단: 아직 잠겨 있다
    expect(text('옅게 켜진 블록을 눌러 열어 보세요'), findsOneWidget);

    await tapBlock(tester, 'r38'); // 인수인계 문서
    expect(text('개인정보 레코드 8건을 열었습니다'), findsOneWidget);
    expect(text('방금 연 자료: 인수인계 문서'), findsOneWidget);
    expect(text("'인수인계 문서'의 비밀번호로 김하늘 계정에 로그인"), findsOneWidget);
  });

  testWidgets('로그인해서 넘어가면 잠겨 있던 자료가 열린다', (tester) async {
    await pumpApp(tester, scenario: 0);
    await tapBlock(tester, 'r38');
    await tap(tester, "'인수인계 문서'의 비밀번호로 김하늘 계정에 로그인");
    expect(has('손에 넣은 계정: 송태민, 김하늘.'), findsOneWidget);
    expect(has('열 수 있는 자료 22개 가운데 1개를 열었습니다'), findsOneWidget);

    await tapBlock(tester, 'r05');
    expect(text('방금 연 자료: 행사 보험 가입 명단'), findsOneWidget);
    expect(text('개인정보 레코드 140건을 열었습니다'), findsOneWidget);
  });

  /// 공격을 끝까지 하고 막기 단계까지 갑니다.
  Future<void> attackToEnd(WidgetTester tester) async {
    await tap(tester, '남은 15개 모두 열기');
    expect(text('개인정보 레코드 2,429건을 열었습니다'), findsOneWidget);
    await tap(tester, "'인수인계 문서'의 비밀번호로 김하늘 계정에 로그인");
    await tap(tester, '남은 7개 모두 열기');
    expect(text('개인정보 레코드 3,980건을 열었습니다'), findsOneWidget);
    await tap(tester, '이제 막아 보기');
    expect(text('민감 등급 높음 자료 4개를 지켜야 합니다'), findsOneWidget);
    expect(text('끊을 권한을 고르세요. 2건 남았습니다'), findsOneWidget);
  }

  Future<void> cut(WidgetTester tester, String grantId) async {
    final goal = defenseGoalFor(data, data.account('a12'));
    final i = goal.choices.indexWhere((g) => g.id == grantId);
    await tester.tap(
      find
          .descendant(
            of: find.byType(PlaySection),
            matching: find.byType(InkSwitch),
          )
          .at(i),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('정답 권한을 끊고 다시 돌리면 막힌다', (tester) async {
    await pumpApp(tester, scenario: 0);
    await attackToEnd(tester);
    await cut(tester, 'p53');
    expect(text('끊을 권한을 고르세요. 1건 남았습니다'), findsOneWidget);
    await tap(tester, '같은 공격 다시 돌리기');
    expect(text('막았습니다'), findsOneWidget);
    expect(text('민감 등급 높음 자료 4개 중 4개를 지켰습니다'), findsOneWidget);
    expect(has('3,980건에서 2,421건이 됐습니다'), findsOneWidget);
    expect(text('가장 적게 끊는 답과 같은 1건으로 막았습니다.'), findsOneWidget);
  });

  testWidgets('엉뚱한 권한을 끊으면 뚫리고, 정답을 볼 수 있다', (tester) async {
    await pumpApp(tester, scenario: 0);
    await attackToEnd(tester);
    final goal = defenseGoalFor(data, data.account('a12'));
    final wrong = goal.choices.where((g) => g.id != 'p53').take(2).toList();
    await cut(tester, wrong[0].id);
    await cut(tester, wrong[1].id);
    expect(text('2건을 모두 골랐습니다'), findsOneWidget);
    // 건수를 다 쓰면 더 끊을 수 없다
    await cut(tester, 'p53');
    expect(text('2건을 모두 골랐습니다'), findsOneWidget);

    await tap(tester, '같은 공격 다시 돌리기');
    expect(has('개가 열립니다'), findsOneWidget);
    expect(has('가장 적게 끊는 답은 1건입니다'), findsOneWidget);

    await tap(tester, '가장 적게 끊는 답 보기');
    expect(text('막았습니다'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('결과에서 그 계정의 리허설로 넘어간다', (tester) async {
    await pumpApp(tester, scenario: 0);
    await attackToEnd(tester);
    await cut(tester, 'p53');
    await tap(tester, '같은 공격 다시 돌리기');
    await tap(tester, '이 계정 자세히 보기');
    // 리허설 구간이 그 계정으로 바뀌어 있다
    expect(
      find.descendant(
        of: find.byType(RehearsalSection),
        matching: find.byWidgetPredicate((w) => plain(w) == '송태민'),
      ),
      findsOneWidget,
    );
  });
}
