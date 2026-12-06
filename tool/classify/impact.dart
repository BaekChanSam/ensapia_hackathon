/// LLM 판단이 계산 결과를 얼마나 바꾸는지 견줍니다.
///
/// 같은 스캔 파일을 낱말 규칙만으로 한 번, LLM 판단을 넣어 한 번 읽고,
/// 계정마다 "이 계정이 털리면 열리는 개인정보 건수, 민감 높음 자료 수, 그 길을 끊는 최소 권한 수"를 셉니다.
library;

import 'package:riscope/attack_path.dart';
import 'package:riscope/exposure.dart';
import 'package:riscope/labels.dart';
import 'package:riscope/llm_columns.dart';
import 'package:riscope/models.dart';
import 'package:riscope/scan_import.dart';

import 'api.dart';

/// 스캔 파일의 표마다 LLM 판단(llm)을 적어 넣고, 물어본 표의 수를 돌려줍니다.
Future<int> annotateScan(
  Map<String, dynamic> scan,
  Send send, {
  required DateTime now,
  List<Map<String, dynamic>>? log,
}) async {
  final pairs = tablesToClassify(scan);
  final verdicts = await classifyTables(
    [for (final p in pairs) p.$1],
    send,
    log: log,
  );
  for (final (ref, table) in pairs) {
    final v = verdicts[ref.id];
    if (v != null) table['llm'] = [for (final c in v) c.toJson()];
  }
  scan['classifier'] = {
    'model': classifierModel,
    'prompt': classifierPromptVersion,
    'at': now.toUtc().toIso8601String(),
  };
  return pairs.length;
}

class AccountNumbers {
  const AccountNumbers(this.records, this.high, this.cut);
  final int records;
  final int high;

  /// 민감 높음 자료로 가는 길을 끊는 최소 권한 수. 끊을 수 없으면 null.
  final int? cut;

  @override
  bool operator ==(Object other) =>
      other is AccountNumbers &&
      other.records == records &&
      other.high == high &&
      other.cut == cut;

  @override
  int get hashCode => Object.hash(records, high, cut);
}

/// 계정 id 마다의 숫자. 이름은 겹칠 수 있어(kim@gmail.com, kim@naver.com) id 로 견줍니다.
Map<String, AccountNumbers> _numbers(OrgData data) => {
  for (final a in data.accounts)
    a.id: () {
      final s = summarize(data, computeExposure(data, a));
      final plan = minimumCut(data, a, {
        for (final r in data.resources)
          if (gradeFor(r.piiTypes) == Grade.high) r.id,
      });
      return AccountNumbers(
        s.records,
        s.high,
        plan.possible ? plan.grants.length : null,
      );
    }(),
};

class Impact {
  const Impact({required this.regraded, required this.rows});

  /// 등급이 달라진 자료: (이름, 규칙만의 등급, LLM 을 더한 등급).
  final List<(String, Grade, Grade)> regraded;

  /// 숫자가 달라진 계정: (이름, 규칙만, LLM 을 더함).
  final List<(String, AccountNumbers, AccountNumbers)> rows;
}

Impact llmImpact(Map<String, dynamic> scan) {
  final rules = importScan(scan, useLlm: false).data;
  final llm = importScan(scan).data;
  final before = _numbers(rules);
  final after = _numbers(llm);
  return Impact(
    regraded: [
      for (final r in llm.resources)
        if (gradeFor(rules.resource(r.id).piiTypes) != gradeFor(r.piiTypes))
          (
            r.name,
            gradeFor(rules.resource(r.id).piiTypes),
            gradeFor(r.piiTypes),
          ),
    ],
    rows: [
      for (final e in after.entries)
        if (before[e.key] != e.value)
          (llm.account(e.key).name, before[e.key]!, e.value),
    ],
  );
}

String _cut(int? n) => n == null ? '끊을 수 없음' : '$n건';

/// 견준 결과를 마크다운 표로 적습니다.
String impactText(Map<String, dynamic> scan) {
  final i = llmImpact(scan);
  final b = StringBuffer();
  if (i.regraded.isEmpty && i.rows.isEmpty) {
    return 'LLM 판단을 넣어도 등급과 숫자가 달라지지 않았습니다.';
  }
  b
    ..writeln('민감 등급이 달라진 자료 ${i.regraded.length}개')
    ..writeln()
    ..writeln('| 자료 | 규칙만 | LLM 을 더함 |')
    ..writeln('| --- | --- | --- |');
  for (final (name, was, now) in i.regraded) {
    b.writeln('| $name | ${gradeLabel(was)} | ${gradeLabel(now)} |');
  }
  b
    ..writeln()
    ..writeln('계산 결과가 달라진 계정 ${i.rows.length}개 (이 계정이 털리면)')
    ..writeln()
    ..writeln('| 계정 | 개인정보 건수 | 민감 높음 자료 | 길을 끊는 최소 권한 |')
    ..writeln('| --- | --- | --- | --- |');
  for (final (name, was, now) in i.rows) {
    b.writeln(
      '| $name | ${formatNumber(was.records)} → ${formatNumber(now.records)} '
      '| ${was.high}개 → ${now.high}개 | ${_cut(was.cut)} → ${_cut(now.cut)} |',
    );
  }
  return b.toString().trimRight();
}
