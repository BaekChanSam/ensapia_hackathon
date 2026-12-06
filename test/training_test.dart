// 훈련 메일이 지금 보고 있는 데이터의 자료 이름을 쓰는지.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riscope/exposure.dart';
import 'package:riscope/models.dart';
import 'package:riscope/scan_import.dart';
import 'package:riscope/ui/training_section.dart';

void main() {
  test('예시 조직에서는 정해 둔 자료 이름을 쓴다', () {
    final data = OrgData.fromJson(
      jsonDecode(File('assets/data/org.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    final lure = trainingLure(data, computeExposure(data, data.accounts.first));
    expect(lure, '2026 봄축제 정산 자료');
  });

  test('올린 스캔에서는 그 계정이 열 수 있는 자료 가운데 개인정보가 가장 많은 것을 쓴다', () {
    final scan = jsonDecode(
      File('assets/data/scan_example.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final data = importScan(scan).data;
    for (final account in data.accounts) {
      final exposure = computeExposure(data, account);
      final lure = trainingLure(data, exposure);
      final open = data.resources.where((r) => exposure.canOpen(r.id)).toList();
      if (open.isEmpty) continue;
      final top = open.map((r) => r.records).reduce((a, b) => a > b ? a : b);
      expect(
        open.where((r) => r.records == top).map((r) => r.name),
        contains(lure),
        reason: account.name,
      );
      expect(lure, isNot('2026 봄축제 정산 자료'));
    }
  });

  test('받침에 따라 을/를을 고른다', () {
    expect(objectParticle('원생 명단'), '을');
    expect(objectParticle('정산 자료'), '를');
    expect(objectParticle('명단.csv'), '을(를)');
    expect(objectParticle('신청 (응답)'), '을(를)');
  });
}
