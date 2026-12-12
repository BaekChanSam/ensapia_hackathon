// 한 장으로 이어지는 화면에서 계정을 고르고, 권한을 회수하고, 다른 구간으로 옮겨 가는 흐름을 확인합니다.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riscope/exposure.dart';
import 'package:riscope/models.dart';
import 'package:riscope/report.dart';
import 'package:riscope/scan_import.dart';
import 'package:riscope/ui/app_shell.dart';
import 'package:riscope/ui/common.dart';
import 'package:riscope/ui/dataset.dart';
import 'package:riscope/ui/org_section.dart';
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

  // 기본 크기는 모든 구간이 한 화면에 들어오는 긴 창입니다. 스크롤 없이 어디든 누를 수 있습니다.
  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(1440, 12000),
    LaunchOptions options = const LaunchOptions(),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: AppShell(data: data, layout: layout, options: options),
      ),
    );
    await tester.pumpAndSettle();
  }

  // 화면의 글에는 한글 낱말이 쪼개지지 않게 하는 이음표(U+2060)가 들어 있어, 빼고 비교합니다.
  String plain(Widget w) => w is Text
      ? (w.data ?? w.textSpan?.toPlainText() ?? '').replaceAll('⁠', '')
      : '\u0000';

  /// 글 전체가 [s]인 것.
  Finder text(String s) => find.byWidgetPredicate((w) => plain(w) == s);

  /// 리허설 구간 안에서만 찾습니다. 계정 이름과 문장 일부가 리포트 구간에도 나오기 때문입니다.
  Finder inRehearsal(Finder f) =>
      find.descendant(of: find.byType(RehearsalSection), matching: f);

  /// 글에 [s]가 들어 있는 것. 여러 조각으로 이뤄진 글도 찾습니다.
  Finder rich(String s) => find.byWidgetPredicate((w) => plain(w).contains(s));

  testWidgets('첫 화면은 질문 하나와 리허설로 가는 버튼을 보여 준다', (tester) async {
    await pumpApp(tester, size: const Size(1440, 900));
    expect(text('지금 내 계정이 해킹되면\n개인정보 몇 건이 유출될까요?'), findsOneWidget);
    expect(rich('계정 12개, 자료 40개, 권한 69건은 모두 가상 데이터입니다.'), findsOneWidget);

    await tester.tap(text('직접 해 보기'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(PlaySection)).dy, closeTo(0, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('처음에는 노출이 가장 큰 계정을 보여 준다', (tester) async {
    await pumpApp(tester);
    expect(inRehearsal(text('최민서')), findsOneWidget);
    expect(text('계정이 탈취되면'), findsOneWidget);
    expect(text('개인정보 레코드 4,997건이 열립니다'), findsOneWidget);
    expect(text('정리 후보 3건 모두 회수'), findsOneWidget);
    expect(text('차단됨'), findsNothing);
  });

  testWidgets('계정을 바꾸고 정리 후보를 회수하면 전후가 함께 보인다', (tester) async {
    await pumpApp(tester);

    // 제목 문장 안의 계정 이름을 누르면 계정을 고르는 창이 열린다.
    await tester.tap(inRehearsal(text('최민서')));
    await tester.pumpAndSettle();
    expect(text('계정 바꾸기'), findsOneWidget);
    await tester.tap(rich('스튜디오 온').last);
    await tester.pumpAndSettle();
    expect(inRehearsal(text('스튜디오 온')), findsOneWidget);
    expect(text('개인정보 레코드 2,090건이 열립니다'), findsOneWidget);
    expect(rich('조직 외부 계정'), findsOneWidget);

    await tester.tap(text('정리 후보 3건 모두 회수'));
    await tester.pumpAndSettle();
    // 자료 4개 중 3개가 차단되고, 레코드는 2,090건에서 15건으로 줄어든다.
    expect(text('차단됨'), findsNWidgets(3));
    expect(text('열리는 자료 4개 중 3개 차단'), findsOneWidget);
    expect(text('개인정보 레코드 15건이 열립니다'), findsOneWidget);
    expect(rich('권한 3건을 회수해 2,090건에서 99% 줄었습니다.'), findsOneWidget);
    expect(text('정리 후보 3건 모두 회수'), findsNothing);

    await tester.tap(text('처음으로 되돌리기').first);
    await tester.pumpAndSettle();
    expect(text('차단됨'), findsNothing);
    expect(text('개인정보 레코드 2,090건이 열립니다'), findsOneWidget);
  });

  testWidgets('회수해도 다른 경로가 남으면 그 사실을 알려 준다', (tester) async {
    await pumpApp(tester, options: const LaunchOptions(accountId: 'a05'));
    // 정리 후보 세 건 가운데 세 번째가 홍보팀장의 참가 신청자 명단 개인 권한이다.
    // 같은 자료가 전체 운영위원 그룹 권한으로도 열려 있어 이것만 꺼서는 닫히지 않는다.
    await tester.tap(find.byType(InkSwitch).at(2));
    await tester.pumpAndSettle();
    expect(text('이 권한을 회수해도 전체 운영위원 그룹 경로가 남아 자료는 계속 열립니다.'), findsOneWidget);
    expect(rich('권한 1건을 회수했지만 열리는 개인정보 레코드는 그대로입니다.'), findsOneWidget);
    expect(text('차단됨'), findsNothing);
  });

  testWidgets('권한 전체 목록에서 회수해도 바깥 화면에 반영된다', (tester) async {
    await pumpApp(tester, options: const LaunchOptions(accountId: 'a11'));
    final outside = find.byType(InkSwitch).evaluate().length;
    await tester.tap(text('권한 4건 모두 보기'));
    await tester.pumpAndSettle();
    expect(text('스튜디오 온 계정에 닿는 권한 4건'), findsOneWidget);
    // 창 안의 스위치는 바깥 화면의 스위치들 다음에 놓인다. 창의 첫 줄은 바깥 첫 줄과 같은 권한이다.
    await tester.tap(find.byType(InkSwitch).at(outside));
    await tester.pumpAndSettle();
    await tester.tap(text('완료'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<InkSwitch>(find.byType(InkSwitch).first).value,
      isFalse,
    );
    // 리허설 구간과 조직 전체 구간 양쪽에 회수한 건수가 적힌다.
    expect(rich('권한 1건을 회수'), findsNWidgets(2));
  });

  testWidgets('계산 근거를 열면 더한 식이 나온다', (tester) async {
    await pumpApp(tester, options: const LaunchOptions(accountId: 'a11'));
    await tester.tap(text('계산 근거'));
    await tester.pumpAndSettle();
    expect(text('1,240 + 820 + 15 + 15 = 2,090건'), findsOneWidget);
    // 같은 이름이 리포트에도 있어, 창 안의 선택기(뒤쪽)를 누른다.
    await tester.tap(text('열 수 있는 자료').last);
    await tester.pumpAndSettle();
    expect(text('아래 4개를 세어 4개입니다.'), findsOneWidget);
  });

  testWidgets('자료를 누르면 분류 근거와 접근 경로가 나온다', (tester) async {
    await pumpApp(tester, options: const LaunchOptions(accountId: 'a04'));
    final e = computeExposure(data, data.account('a04'));
    final s = summarize(data, e);
    await tester.tap(text('자료 ${s.resources}개 모두 보기'));
    await tester.pumpAndSettle();
    expect(text('최민서 계정으로 열리는 자료'), findsOneWidget);
    await tester.tap(text('민감 높음 ${s.high}'));
    await tester.pumpAndSettle();
    // 민감한 순서로 놓으므로 맨 위 자료는 바깥 목록과 창 양쪽에 있다. 창 쪽을 누른다.
    final top = data.resource(
      e.resourceIds.firstWhere(
        (id) => gradeFor(data.resource(id).piiTypes) == Grade.high,
      ),
    );
    await tester.tap(text(top.name).last);
    await tester.pumpAndSettle();
    expect(text('최민서 계정이 이 자료에 닿는 경로'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('무대의 블록을 누르면 그 자료의 창이 열린다', (tester) async {
    await pumpApp(tester, options: const LaunchOptions(accountId: 'a04'));
    final stage = find.byType(BlockStage).first;
    final box = tester.getRect(stage);

    // 앞줄 맨 왼쪽 블록의 윗면 가운데. 그림에서 잘라 보여 주는 범위만큼 옮겨 계산한다.
    Offset onScreen(StageTile t) => Offset(
      box.left + (t.top.dx - stageView.left) / stageView.width * box.width,
      box.top + (t.top.dy - stageView.top) / stageView.height * box.height,
    );
    final front = layout.tiles.first;
    await tester.tapAt(onScreen(front));
    await tester.pumpAndSettle();
    expect(text('최민서 계정이 이 자료에 닿는 경로'), findsOneWidget);
    expect(text(data.resource(front.id).name), findsWidgets);
    await tester.tap(text('완료'));
    await tester.pumpAndSettle();

    // 이 계정으로 열리지 않는 자료를 눌러도 창은 열리고, 권한이 없다고 알려 준다.
    final e = computeExposure(data, data.account('a04'));
    final closed = layout.tiles.firstWhere((t) => !e.canOpen(t.id));
    await tester.tapAt(onScreen(closed));
    await tester.pumpAndSettle();
    expect(text('이 계정에는 이 자료로 가는 권한이 없습니다.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('훈련 메일에서 링크를 누르면 훈련이었다고 알려 준다', (tester) async {
    await pumpApp(
      tester,
      options: const LaunchOptions(
        accountId: 'a11',
        section: PageSection.training,
      ),
    );
    expect(text('스튜디오 온 님에게\n이런 메일이 온다면'), findsOneWidget);
    expect(rich('접근 권한이 오늘 만료됩니다'), findsOneWidget);

    await tester.tap(text('계정 다시 확인하기'));
    await tester.pumpAndSettle();
    expect(text('훈련 메일이었습니다'), findsOneWidget);
    expect(text('같은 메일로 스튜디오 온 계정이 실제로 탈취된다면'), findsOneWidget);
    expect(rich('개인정보 레코드 2,090건이 든 자료 4개가 열립니다.'), findsOneWidget);

    await tester.tap(text('메일 다시 보기'));
    await tester.pumpAndSettle();
    expect(rich('접근 권한이 오늘 만료됩니다'), findsOneWidget);
    await tester.tap(text('의심 메일로 신고'));
    await tester.pumpAndSettle();
    expect(text('신고했습니다. 훈련 메일이 맞습니다'), findsOneWidget);
    // 리포트에는 훈련 메일에서 고른 행동을 적지 않는다.
    expect(rich('훈련 메일 체험'), findsNothing);
  });

  testWidgets('조직 전체 구간에서 모두 회수하면 평균이 줄어든다', (tester) async {
    await pumpApp(tester);
    expect(text('계정 하나가 탈취되면\n평균 3,610건이 열립니다'), findsOneWidget);
    expect(rich('정리 후보 16건 중 0건을 회수했습니다.'), findsOneWidget);
    expect(rich('12개 중 11개입니다.'), findsOneWidget);

    await tester.tap(text('남은 정리 후보 16건 모두 회수'));
    await tester.pumpAndSettle();
    expect(text('계정 하나가 탈취되면\n평균 1,231건이 열립니다'), findsOneWidget);
    expect(rich('권한 16건을 회수해 평균 3,610건에서 66% 줄었습니다.'), findsOneWidget);
    expect(rich('12개 중 10개입니다.'), findsOneWidget);
    expect(rich('정리 후보 16건 중 16건을 회수했습니다.'), findsOneWidget);
    expect(text('정리 후보를 모두 회수함'), findsOneWidget);

    await tester.tap(text('정리 후보 16건 모두 보기'));
    await tester.pumpAndSettle();
    expect(text('정리 후보 16건'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('조직 전체 무대의 블록을 누르면 열 수 있는 계정이 나온다', (tester) async {
    await pumpApp(tester);
    final box = tester.getRect(
      find.descendant(
        of: find.byType(OrgSection),
        matching: find.byType(BlockStage),
      ),
    );
    final front = layout.tiles.first;
    await tester.tapAt(
      Offset(
        box.left +
            (front.top.dx - stageView.left) / stageView.width * box.width,
        box.top +
            (front.top.dy - stageView.top) / stageView.height * box.height,
      ),
    );
    await tester.pumpAndSettle();
    final n = data.accounts
        .where((a) => computeExposure(data, a).canOpen(front.id))
        .length;
    expect(text('이 자료를 열 수 있는 계정 12개 중 $n개'), findsOneWidget);
  });

  testWidgets('조직 전체 구간에서 계정을 누르면 그 계정의 리허설로 간다', (tester) async {
    await pumpApp(tester);
    // 같은 이름이 직접 해 보기 구간에도 나오므로 조직 전체 구간 안에서 찾습니다.
    await tester.tap(
      find.descendant(of: find.byType(OrgSection), matching: rich('송태민')).first,
    );
    await tester.pumpAndSettle();
    expect(inRehearsal(text('송태민')), findsOneWidget);
    expect(text('송태민 계정 점검 결과'), findsOneWidget);
  });

  testWidgets('계산 기준에서 자료 40개의 분류를 열어 볼 수 있다', (tester) async {
    await pumpApp(tester);
    expect(text('계산 기준과 한계'), findsOneWidget);
    // 첫 질문만 펼쳐져 있고, 나머지는 눌러야 답이 나온다.
    expect(rich('실제로 열람이나 반출이 있었다는 뜻이 아닙니다.'), findsOneWidget);
    expect(rich('40개 중 40개가 일치합니다.'), findsNothing);

    await tester.tap(text('개인정보 종류는 누가 분류했나요?'));
    await tester.pumpAndSettle();
    expect(rich('40개 중 40개가 일치합니다.'), findsOneWidget);

    await tester.tap(text('자료 40개의 분류 보기'));
    await tester.pumpAndSettle();
    expect(text('자료 40개의 개인정보 분류'), findsOneWidget);
    expect(rich('40개 모두 열 이름 키워드 규칙 검사와 일치합니다.'), findsOneWidget);
    expect(text('검토 필요'), findsNothing);
    expect(text('전체 40'), findsOneWidget);

    await tester.tap(text(data.resources.first.name).last);
    await tester.pumpAndSettle();
    expect(text('열 이름 키워드 규칙으로 찾은 종류와 일치합니다.'), findsOneWidget);
  });

  testWidgets('다른 계정으로 번지는 범위를 알리고, 권한 한 건으로 그 길을 끊는다', (tester) async {
    await pumpApp(tester, options: const LaunchOptions(accountId: 'a12'));
    // 큰 숫자는 바로 열리는 범위 그대로다
    expect(text('개인정보 레코드 2,429건이 열립니다'), findsOneWidget);
    expect(
      text(
        "'인수인계 문서'에 적힌 비밀번호로 김하늘 계정까지 넘어가면 "
        '자료 22개, 3,980건으로 늘어납니다.',
      ),
      findsOneWidget,
    );
    expect(text('옅은 색은 다른 계정으로 넘어가야 열리는 자료'), findsOneWidget);

    await tester.tap(text('민감 높음 자료 길 끊기, 권한 1건'));
    await tester.pumpAndSettle();
    expect(
      text(
        '김하늘 계정으로 넘어가는 길이 끊겼습니다. '
        '3,980건까지 번지던 범위가 2,421건으로 줄었습니다.',
      ),
      findsOneWidget,
    );
    expect(text('옅은 색은 다른 계정으로 넘어가야 열리는 자료'), findsNothing);
    expect(
      find.byWidgetPredicate((w) => plain(w).contains('2,429건에서 8건 줄었습니다')),
      findsOneWidget,
    );
    // 높음 자료에 닿는 길이 없으니 버튼도 사라진다
    expect(
      find.byWidgetPredicate((w) => plain(w).contains('민감 높음 자료 길 끊기')),
      findsNothing,
    );
  });

  testWidgets('번지는 길이 없는 계정에는 번지는 범위 문장이 없다', (tester) async {
    await pumpApp(tester, options: const LaunchOptions(accountId: 'a11'));
    expect(
      inRehearsal(find.byWidgetPredicate((w) => plain(w).contains('넘어가면'))),
      findsNothing,
    );
    expect(
      find.byWidgetPredicate((w) => plain(w).contains('민감 높음 자료 길 끊기')),
      findsNothing,
    );
  });

  testWidgets('리포트는 선택한 계정으로 열리는 자료와 할 일을 보여 준다', (tester) async {
    await pumpApp(
      tester,
      options: const LaunchOptions(
        accountId: 'a12',
        cleanup: true,
        section: PageSection.report,
        training: TrainingChoice.reported,
      ),
    );
    expect(text('송태민 계정 점검 결과'), findsOneWidget);
    expect(rich('개인정보 2,429건을 볼 수 있습니다.'), findsOneWidget);
    expect(rich('26건으로 줄어듭니다.'), findsOneWidget);
    expect(text('PDF로 저장'), findsOneWidget);
    expect(text('글자로 복사'), findsOneWidget);
    expect(text('계정 자체를 지키세요'), findsOneWidget);
    // 훈련 메일에서 고른 행동은 리포트에 적지 않는다.
    expect(rich('훈련 메일 체험'), findsNothing);
  });

  testWidgets('위쪽 메뉴를 누르면 그 구간이 화면 맨 위로 온다', (tester) async {
    await pumpApp(tester, size: const Size(1440, 900));
    // 같은 글이 리포트 안에도 있다. 메뉴는 화면 맨 위에 얹혀 있어 뒤쪽에 잡힌다.
    await tester.tap(text('조직 전체').last);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(OrgSection)).dy, closeTo(0, 1));

    await tester.tap(text('리허설'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(RehearsalSection)).dy, closeTo(0, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('주소로 구간을 지정하면 그 구간에서 시작한다', (tester) async {
    await pumpApp(
      tester,
      size: const Size(1440, 900),
      options: const LaunchOptions(section: PageSection.org),
    );
    expect(tester.getTopLeft(find.byType(OrgSection)).dy, closeTo(0, 1));
    // 처음 자리를 다시 맞추는 타이머가 끝난 뒤에도 그대로다.
    await tester.pump(const Duration(seconds: 2));
    expect(tester.getTopLeft(find.byType(OrgSection)).dy, closeTo(0, 1));
  });

  testWidgets('창이 좁아도 배치를 바꾸지 않고 최소 폭으로 그린다', (tester) async {
    await pumpApp(tester, size: const Size(800, 9000));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(RehearsalSection)).width, minPageWidth);
    // 메뉴도 그대로 다 보인다.
    expect(text('훈련 메일'), findsOneWidget);
  });

  testWidgets('움직임 줄이기 설정에서는 바로 바뀐다', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpApp(tester, size: const Size(1440, 900));
    await tester.tap(text('리허설'));
    await tester.pump();
    expect(tester.getTopLeft(find.byType(RehearsalSection)).dy, closeTo(0, 1));
    await tester.tap(text('정리 후보 3건 모두 회수'));
    await tester.pump();
    expect(text('개인정보 레코드 2,342건이 열립니다'), findsOneWidget);
  });

  // 올린 스캔 파일로 화면을 세웁니다. 실제 앱(main.dart)이 하는 것과 같은 순서입니다.
  Future<void> pumpScan(WidgetTester tester, Map<String, dynamic> scan) async {
    final kit = StageKit.fromJson(
      jsonDecode(File('assets/stage/kit.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    final shown = Dataset.fromScan(readScanText(jsonEncode(scan)), kit);
    tester.view.physicalSize = const Size(1440, 12000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: AppShell(
          data: shown.data,
          layout: shown.layout,
          report: shown.report,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Map<String, dynamic> scanOf(List<Map<String, dynamic>> files) => {
    'format': 'riscope-scan',
    'version': 2,
    'scannedAt': '2026-12-06T06:00:00.000Z',
    'scanner': {'email': 'me@gmail.com', 'name': '시험 계정', 'domain': null},
    'complete': true,
    'notes': <String>[],
    'files': files,
    'since': null,
  };

  testWidgets('빈 드라이브를 올리면 자료가 없다고 알려 준다', (tester) async {
    await pumpScan(tester, scanOf([]));
    expect(tester.takeException(), isNull);
    expect(rich('읽을 자료가 없습니다'), findsOneWidget);
    // 블록을 세우는 자리마다 빈 까닭을 적습니다.
    expect(rich('세울 자료가 없습니다'), findsWidgets);
    // 그룹이 없는 계정에 "그룹 소속" 이라고 적지 않습니다.
    expect(rich('그룹 소속'), findsNothing);
    expect(rich('스캔한 계정입니다.'), findsOneWidget);
  });

  testWidgets('링크 공유를 그룹 소속으로 적지 않는다', (tester) async {
    await pumpScan(
      tester,
      scanOf([
        {
          'id': 's1',
          'name': '명단',
          'kind': 'sheet',
          'owner': 'me@gmail.com',
          'created': '2024-03-01T09:00:00Z',
          'modified': null,
          'parent': null,
          'sharingVisible': true,
          'permissions': [
            {
              'id': 'u-me',
              'type': 'user',
              'role': 'owner',
              'email': 'me@gmail.com',
            },
            {'id': 'anyoneWithLink', 'type': 'anyone', 'role': 'reader'},
          ],
          'tables': [
            {
              'title': 't',
              'columns': ['이름', '연락처'],
              'records': 30,
              'patterns': <Map<String, dynamic>>[],
            },
          ],
        },
      ]),
    );
    expect(tester.takeException(), isNull);
    expect(rich('그룹 소속'), findsNothing);
    expect(rich('세울 자료가 없습니다'), findsNothing);
  });

  test('블록이 겹치는 자리에서는 앞줄 블록이 잡힌다', () {
    expect(layout.tiles, hasLength(data.resources.length));
    // 앞줄 블록의 윗면은 아무것도 가리지 않는다.
    for (final t in layout.tiles.take(StageLayout.columns)) {
      expect(layout.hit(t.top)?.id, t.id, reason: '${t.id} 윗면 가운데');
    }
    // 뒷줄에서는 앞의 높은 블록이 윗면을 가릴 수 있다. 그때는 가린 블록이 잡혀야 한다.
    for (var i = 0; i < layout.tiles.length; i++) {
      final t = layout.tiles[i];
      final cover = layout.tiles.take(i).where((f) => f.contains(t.top));
      expect(
        layout.hit(t.top)?.id,
        cover.isEmpty ? t.id : cover.first.id,
        reason: '${t.id} 윗면 가운데',
      );
    }
    expect(layout.hit(const Offset(0.01, 0.01)), isNull);
  });

  test('시연용 주소 옵션을 읽는다', () {
    LaunchOptions read(String q) =>
        LaunchOptions.fromUri(Uri.parse('https://example.com/$q'));

    final o = read('?account=a11&cleanup=1&section=report&mail=clicked');
    expect(o.accountId, 'a11');
    expect(o.cleanup, isTrue);
    expect(o.section, PageSection.report);
    expect(o.training, TrainingChoice.clicked);

    expect(read('').section, PageSection.top);
    expect(read('?account=a05').section, PageSection.rehearsal);
    expect(read('?training=1').section, PageSection.training);
    // 예전 주소(tab=)도 같은 구간으로 이어 준다.
    expect(read('?tab=overview').section, PageSection.org);
    expect(read('?tab=review').section, PageSection.basis);
    expect(read('?tab=report').section, PageSection.report);
  });
}
