import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riscope/exposure.dart';
import 'package:riscope/scan_import.dart';
import 'package:riscope/ui/dataset.dart';
import 'package:riscope/ui/stage.dart';

Map<String, dynamic> _json(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

void main() {
  final kit = StageKit.fromJson(_json('assets/stage/kit.json'));

  test('블록 묶음에는 높이 단계마다 필요한 그림이 모두 있다', () {
    expect(kit.heights.length, 9);
    for (final sprites in [kit.day, kit.night]) {
      for (var level = 0; level < kit.heights.length; level++) {
        expect(sprites, contains('base_$level'));
        // 개인정보 없음(3)은 납작한 0번, 나머지 등급은 1번부터
        for (final g in level == 0 ? [3] : [0, 1, 2]) {
          expect(sprites, contains('g${g}_$level'));
        }
      }
    }
    expect(kit.day, contains('shadow_4'));
  });

  test('자료마다 블록 하나를 0~1 안에 세우고, 누르면 그 블록이 잡힌다', () {
    final ids = [for (var i = 0; i < 23; i++) 'r$i'];
    final layout = StageLayout.fromKit(
      kit,
      ids,
      (id) => id == 'r0' ? 8 : 2,
      (_) => 1,
    );
    expect(layout.kit, isNotNull);
    expect(layout.tiles.length, 23);
    expect(layout.aspect, 2.0);
    for (final t in layout.tiles) {
      for (final p in [...t.poly, t.top, t.anchor]) {
        expect(p.dx, inInclusiveRange(0, 1));
        expect(p.dy, inInclusiveRange(0, 1));
      }
    }
    // 앞줄 블록의 윗면 가운데를 누르면 그 블록이 잡힌다
    expect(layout.hit(layout.tile('r0')!.top)?.id, 'r0');
    // 뒷줄일수록 화면 위쪽에 놓인다
    expect(layout.tiles.last.anchor.dy, lessThan(layout.tiles.first.anchor.dy));
  });

  test('자료가 없어도 무대를 만든다', () {
    expect(
      StageLayout.fromKit(kit, const [], (_) => 0, (_) => 3).tiles,
      isEmpty,
    );
  });

  test('예시 스캔: 민감한 자료를 앞줄에, 개인정보 없는 자료를 납작하게 세운다', () {
    final scan = importScan(_json('assets/data/scan_example.json'));
    final set = Dataset.fromScan(scan, kit);
    expect(set.isScan, isTrue);
    expect(set.layout.tiles.length, set.data.resources.length);
    final grades = [for (final t in set.layout.tiles) t.grade];
    expect(grades, [...grades]..sort());
    expect(grades.first, Grade.high.index);
    for (final t in set.layout.tiles) {
      expect(t.level == 0, !set.data.resource(t.id).hasPii, reason: t.id);
    }
  });

  test('자료가 상한보다 많으면 민감한 순서로 상한까지만 세운다', () {
    final j = _json('assets/data/scan_example.json');
    final one = (j['files'] as List).last as Map<String, dynamic>;
    for (var i = 0; i < 120; i++) {
      (j['files'] as List).add({...one, 'id': 'x$i', 'name': '메모 $i'});
    }
    final set = Dataset.fromScan(importScan(j), kit);
    expect(set.layout.tiles.length, stageCapacity);
    expect(set.data.resources.length, greaterThan(stageCapacity));
  });
}
