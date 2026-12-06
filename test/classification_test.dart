// 사전 분류 결과와 키워드 규칙의 교차 확인.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riscope/classification_check.dart';
import 'package:riscope/labels.dart';
import 'package:riscope/models.dart';

void main() {
  late OrgData data;

  setUpAll(() {
    final text = File('assets/data/org.json').readAsStringSync();
    data = OrgData.fromJson(jsonDecode(text) as Map<String, dynamic>);
  });

  test('모든 자료에서 사전 분류와 키워드 규칙이 일치한다', () {
    for (final r in data.resources) {
      final c = checkClassification(r);
      expect(
        c.matches,
        isTrue,
        reason: '${r.id} ${r.name}: 규칙만 ${c.missing}, 사전 분류만 ${c.extra}',
      );
    }
    expect(matchedCount(data), 40);
  });

  test('규칙이 찾는 낱말', () {
    expect(expectedPiiFromColumns(['이름', '연락처', '배송 주소']), {
      'name',
      'phone',
      'address',
    });
    expect(expectedPiiFromColumns(['계정 ID', '비밀번호']), {'credential'});
    // 사업자등록번호는 법인 정보라 주민등록번호로 잡지 않는다.
    expect(expectedPiiFromColumns(['담당자 이름', '서명', '사업자등록번호']), {
      'name',
      'signature',
    });
    expect(expectedPiiFromColumns(['항목', '예산', '집행액']), isEmpty);
  });

  test('사전 분류가 빠뜨리거나 더 찾은 종류를 구분해 알려 준다', () {
    const r = Resource(
      id: 'x',
      name: '시험용',
      kind: 'sheet',
      columns: ['이름', '연락처'],
      records: 1,
      piiTypes: ['name', 'health'],
      rationale: '',
    );
    final c = checkClassification(r);
    expect(c.matches, isFalse);
    expect(c.missing, {'phone'});
    expect(c.extra, {'health'});
  });

  test('모든 개인정보 종류와 자료 종류에 한국어 이름이 있다', () {
    for (final r in data.resources) {
      expect(kindLabels.containsKey(r.kind), isTrue, reason: r.kind);
      for (final p in r.piiTypes) {
        expect(piiLabels.containsKey(p), isTrue, reason: p);
      }
      expect(r.rationale, isNotEmpty);
    }
    for (final code in keywordRules.values) {
      expect(piiLabels.containsKey(code), isTrue, reason: code);
    }
  });
}
