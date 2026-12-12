/// 열 이름 분류를 정답셋으로 채점합니다: 낱말 규칙만 썼을 때와 LLM 이 읽었을 때.
///
///   dart run tool/classify/eval.dart          저장해 둔 LLM 답(eval_llm.json)으로 표를 만듭니다
///   dart run tool/classify/eval.dart --run    LLM 에게 새로 묻고(열쇠 필요) 답과 로그를 저장한 뒤 표를 만듭니다
///   dart run tool/classify/eval.dart --run --claude-code    열쇠 없이 Claude Code(claude -p)로 묻습니다
///
/// 한 열의 정답은 종류의 묶음입니다. 묶음이 정답과 똑같아야 맞힌 것으로 셉니다.
/// 결과는 tool/classify/RESULT.md 에도 씁니다.
library;

import 'dart:convert';
import 'dart:io';

import 'package:riscope/llm_columns.dart';
import 'package:riscope/scan_import.dart';

import 'api.dart';

const _answers = 'tool/classify/answers.json';
const _saved = 'tool/classify/eval_llm.json';
const _result = 'tool/classify/RESULT.md';

class Item {
  Item(this.file, this.column, this.answer, this.group);
  final String file;
  final String column;
  final Set<String> answer;
  final String group;
  late final Set<String> rule = piiInColumn(column);
  Set<String>? llm;
}

List<Item> loadAnswers() {
  final j =
      jsonDecode(File(_answers).readAsStringSync()) as Map<String, dynamic>;
  return [
    for (final f in (j['files'] as List).cast<Map<String, dynamic>>())
      for (final c in (f['columns'] as List).cast<Map<String, dynamic>>())
        Item(
          f['file'] as String,
          c['name'] as String,
          (c['kinds'] as List).cast<String>().toSet(),
          c['group'] as String,
        ),
  ];
}

/// 정답셋을 파일마다 표 하나로 묶습니다.
List<TableRef> asTables(List<Item> items) {
  final byFile = <String, List<String>>{};
  for (final i in items) {
    byFile.putIfAbsent(i.file, () => []).add(i.column);
  }
  var id = 0;
  return [
    for (final e in byFile.entries)
      TableRef(id: id++, file: e.key, tab: '', columns: e.value),
  ];
}

bool same(Set<String> a, Set<String> b) =>
    a.length == b.length && a.containsAll(b);

String show(Set<String>? kinds) => kinds == null
    ? '(답 없음)'
    : (kinds.isEmpty ? '없음' : (kinds.toList()..sort()).join(', '));

String report(List<Item> items, Map<String, dynamic>? meta) {
  final hasLlm = items.any((i) => i.llm != null);
  final groups = <String>[];
  for (final i in items) {
    if (!groups.contains(i.group)) groups.add(i.group);
  }
  int right(Iterable<Item> of, Set<String>? Function(Item) by) =>
      of.where((i) => by(i) != null && same(by(i)!, i.answer)).length;

  final b = StringBuffer()
    ..writeln('# 열 이름 분류: 낱말 규칙과 LLM 비교')
    ..writeln()
    ..writeln(
      '정답셋 ${items.length}개 열(`answers.json`)을 두 가지 방법으로 읽고, 종류의 묶음이 정답과 똑같으면 맞힌 것으로 셌습니다.',
    )
    ..writeln()
    ..writeln('- 낱말 규칙: 앱의 `piiInColumn` (정해 둔 낱말이 열 이름에 들어 있는지)')
    ..writeln(
      hasLlm
          ? '- LLM: `${meta!['model']}`, 프롬프트 ${meta['prompt']}, ${meta['at']} 실행, ${meta['via'] ?? viaApi} 로 호출. 파일 이름과 열 이름만 보냈습니다.'
          : '- LLM: 아직 실행하지 않았습니다. `dart run tool/classify/eval.dart --run` 으로 채웁니다.',
    )
    ..writeln()
    ..writeln('| 열의 성격 | 열 수 | 낱말 규칙 | LLM |')
    ..writeln('| --- | --- | --- | --- |');
  for (final g in groups) {
    final of = items.where((i) => i.group == g).toList();
    b.writeln(
      '| $g | ${of.length} | ${right(of, (i) => i.rule)} | ${hasLlm ? right(of, (i) => i.llm) : '-'} |',
    );
  }
  b
    ..writeln(
      '| **합계** | **${items.length}** | **${right(items, (i) => i.rule)}** '
      '| **${hasLlm ? right(items, (i) => i.llm) : '-'}** |',
    )
    ..writeln()
    ..writeln(
      '정답셋은 낱말 규칙이 어디서 틀리는지 보려고 고른 것입니다. 실제 드라이브에서는 규칙이 쉽게 읽는 열의 비율이 더 높습니다.',
    )
    ..writeln()
    ..writeln('## 열마다')
    ..writeln()
    ..writeln('| 파일 | 열 이름 | 정답 | 낱말 규칙 | LLM |')
    ..writeln('| --- | --- | --- | --- | --- |');
  String mark(Set<String>? got, Set<String> answer) =>
      got == null ? '-' : '${same(got, answer) ? 'O' : 'X'} ${show(got)}';
  for (final i in items) {
    b.writeln(
      '| ${i.file} | ${i.column} | ${show(i.answer)} | ${mark(i.rule, i.answer)} '
      '| ${hasLlm ? mark(i.llm, i.answer) : '-'} |',
    );
  }
  if (hasLlm) {
    final gained = items.where(
      (i) => !same(i.rule, i.answer) && same(i.llm ?? {'?'}, i.answer),
    );
    final lost = items.where(
      (i) => same(i.rule, i.answer) && !same(i.llm ?? {'?'}, i.answer),
    );
    b
      ..writeln()
      ..writeln('## 달라진 곳')
      ..writeln()
      ..writeln(
        '- 규칙은 틀리고 LLM 은 맞힌 열 ${gained.length}개: ${gained.map((i) => i.column).join(', ')}',
      )
      ..writeln(
        '- 규칙은 맞히고 LLM 은 틀린 열 ${lost.length}개: ${lost.isEmpty ? '없음' : lost.map((i) => i.column).join(', ')}',
      );
  }
  return b.toString();
}

Future<void> main(List<String> args) async {
  final items = loadAnswers();
  if (args.contains('--run')) {
    final picked = pickSend(args);
    if (picked == null) {
      stderr.writeln(missingKeyMessage);
      exit(2);
    }
    final (send, via) = picked;
    final tables = asTables(items);
    final now = DateTime.now();
    final log = <Map<String, dynamic>>[];
    final verdicts = await classifyTables(tables, send, log: log);
    File(_saved).writeAsStringSync(
      '${const JsonEncoder.withIndent(' ').convert({
        'model': classifierModel,
        'via': via,
        'prompt': classifierPromptVersion,
        'at': now.toUtc().toIso8601String(),
        'log': saveLog('eval', now, log, via: via),
        'tables': [
          for (final t in tables) {
              'file': t.file,
              'columns': [for (final v in verdicts[t.id] ?? const <ColumnVerdict>[]) v.toJson()],
            },
        ],
      })}\n',
    );
  }
  Map<String, dynamic>? meta;
  if (File(_saved).existsSync()) {
    meta = jsonDecode(File(_saved).readAsStringSync()) as Map<String, dynamic>;
    final got = {
      for (final t in (meta['tables'] as List).cast<Map<String, dynamic>>())
        for (final c in (t['columns'] as List).cast<Map<String, dynamic>>())
          (t['file'], c['column']): (c['kinds'] as List).cast<String>().toSet(),
    };
    for (final i in items) {
      i.llm = got[(i.file, i.column)];
    }
  }
  final text = report(items, meta);
  File(_result).writeAsStringSync(text);
  stdout.write(text);
}
