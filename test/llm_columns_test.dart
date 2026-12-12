// 열 이름을 LLM 에게 읽히는 부분: 요청, 답 읽기, 앱 반영, 숫자 비교.
// 실제 API 는 부르지 않고, 정해 둔 답을 돌려주는 가짜로 시험합니다.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riscope/exposure.dart';
import 'package:riscope/llm_columns.dart';
import 'package:riscope/scan_import.dart';

import '../tool/classify/api.dart';
import '../tool/classify/eval.dart' as eval;
import '../tool/classify/impact.dart';

const _me = 'center@pureunsup.example';
Map<String, dynamic> _owner() => {
  'id': 'u1',
  'type': 'user',
  'role': 'owner',
  'email': _me,
};
Map<String, dynamic> _link() => {
  'id': 'anyoneWithLink',
  'type': 'anyone',
  'role': 'reader',
  'discoverable': false,
};

Map<String, dynamic> _file(
  String id,
  String name,
  List<String> columns,
  int records, {
  bool link = false,
}) => {
  'id': id,
  'name': name,
  'kind': 'sheet',
  'mimeType': 'application/vnd.google-apps.spreadsheet',
  'link': 'https://drive.google.com/open?id=$id',
  'owner': _me,
  'created': '2026-03-01T00:00:00Z',
  'modified': '2026-12-01T00:00:00Z',
  'parent': null,
  'sharedDrive': false,
  'sharingVisible': true,
  'permissions': [_owner(), if (link) _link()],
  'tables': [
    {'title': '시트1', 'columns': columns, 'records': records},
  ],
  'tablesNote': null,
};

/// 규칙이 놓치는 표 하나, 규칙이 잘못 잡는 표 하나, 규칙이 맞게 읽는 표 하나.
Map<String, dynamic> _scan() => {
  'format': 'riscope-scan',
  'version': 2,
  'scannedAt': '2026-12-06T00:00:00.000Z',
  'startedAt': '2026-12-06T00:00:00.000Z',
  'runs': 1,
  'scanner': {'email': _me, 'name': '윤가람', 'domain': 'pureunsup.example'},
  'complete': true,
  'notes': <String>[],
  'files': [
    _file('a', '상담 기록', ['날짜', '아동', '상담 내용', '가정 형편'], 40, link: true),
    _file('b', '프로그램 시간표', ['요일', '프로그램 이름', '장소'], 15, link: true),
    _file('c', '비상 연락망', ['이름', '연락처'], 58),
    {
      ..._file('d', '임시 연락처', ['열 A', '열 B'], 12),
      'tables': [
        {
          'title': '시트1',
          'columns': ['열 A', '열 B'],
          'records': 12,
          'headerless': true,
        },
      ],
    },
  ],
  'since': null,
};

/// 요청에 든 표를 보고 정해 둔 답을 돌려주는 가짜 모델.
Send _fake(
  Map<String, List<String>> kindsByColumn, {
  List<Map<String, dynamic>>? seen,
}) => (body) async {
  seen?.add(body);
  final asked = jsonDecode(
    (body['messages'] as List).first['content'] as String,
  ) as Map<String, dynamic>;
  return {
    'stop_reason': 'end_turn',
    'model': classifierModel,
    'content': [
      {'type': 'thinking', 'thinking': ''},
      {
        'type': 'text',
        'text': jsonEncode({
          'tables': [
            for (final t
                in (asked['tables'] as List).cast<Map<String, dynamic>>())
              {
                'id': t['id'],
                'columns': [
                  for (final c
                      in (t['columns'] as List).cast<Map<String, dynamic>>())
                    {
                      'i': c['i'],
                      'kinds': kindsByColumn[c['name']] ?? <String>[],
                      'why': '시험용 이유',
                    },
                ],
              },
          ],
        }),
      },
    ],
  };
};

const _verdicts = {
  '아동': ['name'],
  '상담 내용': ['counsel'],
  '가정 형편': ['family'],
  '이름': ['name'],
  '연락처': ['phone'],
};

void main() {
  test('요청에는 고정한 모델, 종류 목록, 파일 이름과 열 이름만 들어간다', () {
    final tables = [for (final p in tablesToClassify(_scan())) p.$1];
    // 머리글이 없는 표는 읽을 이름이 없어 묻지 않는다
    expect(tables.map((t) => t.file), ['상담 기록', '프로그램 시간표', '비상 연락망']);
    final body = classifierRequest(tables);
    expect(body['model'], 'claude-sonnet-5-5');
    expect(body['output_config']['format']['type'], 'json_schema');
    expect(body.containsKey('temperature'), isFalse);
    expect(body.containsKey('tool_choice'), isFalse);
    final system = body['system'] as String;
    for (final k in llmKinds.keys) {
      expect(system, contains('- $k:'));
    }
    final sent = jsonDecode(
      (body['messages'] as List).single['content'] as String,
    );
    expect(sent['tables'][0], {
      'id': 0,
      'file': '상담 기록',
      'tab': '시트1',
      'columns': [
        {'i': 0, 'name': '날짜'},
        {'i': 1, 'name': '아동'},
        {'i': 2, 'name': '상담 내용'},
        {'i': 3, 'name': '가정 형편'},
      ],
    });
    // 스캔 파일에 든 것 가운데 공유 대상이나 행 수는 보내지 않는다
    expect(jsonEncode(body), isNot(contains(_me)));
    expect(jsonEncode(body), isNot(contains('records')));
  });

  test('프롬프트의 예시는 정답셋의 열 이름과 겹치지 않는다', () {
    final system = classifierRequest(const [])['system'] as String;
    for (final i in eval.loadAnswers()) {
      expect(system, isNot(contains('"${i.column}"')), reason: i.column);
    }
  });

  test('답 읽기: 모르는 표, 범위 밖 열, 목록에 없는 종류, 겹친 열은 버린다', () {
    const t = TableRef(id: 3, file: 'f', tab: '', columns: ['가', '나']);
    Map<String, dynamic> response(Object tables, [String stop = 'end_turn']) =>
        {
          'stop_reason': stop,
          'content': [
            {
              'type': 'text',
              'text': jsonEncode({'tables': tables}),
            },
          ],
        };
    final got = readClassifierResponse(
      response([
        {
          'id': 3,
          'columns': [
            {
              'i': 0,
              'kinds': ['phone', 'name', 'phone', 'made-up'],
              'why': ' 이유 ',
            },
            {
              'i': 0,
              'kinds': ['rrn'],
              'why': '',
            },
            {
              'i': 7,
              'kinds': ['rrn'],
              'why': '',
            },
          ],
        },
        {'id': 9, 'columns': []},
      ]),
      [t],
    );
    expect(got.keys, [3]);
    expect(got[3]!.single.toJson(), {
      'column': '가',
      'kinds': ['name', 'phone'],
      'why': '이유',
    });
    expect(
      () => readClassifierResponse(response([], 'refusal'), [t]),
      throwsFormatException,
    );
    expect(
      () => readClassifierResponse(response([], 'max_tokens'), [t]),
      throwsFormatException,
    );
  });

  test('표를 나눠서 묻고, 보낸 것과 받은 것을 로그에 쌓는다', () async {
    final tables = [
      for (var i = 0; i < 5; i++)
        TableRef(id: i, file: 'f$i', tab: '', columns: const ['이름']),
    ];
    final log = <Map<String, dynamic>>[];
    final got = await classifyTables(
      tables,
      _fake(_verdicts),
      chunk: 2,
      log: log,
    );
    expect(log.length, 3);
    expect(got.length, 5);
    expect(got[4]!.single.kinds, ['name']);
    expect(log.first.keys, ['request', 'response']);
  });

  test('열이 많은 표가 몰리면 열 수로도 끊어 묻는다', () {
    TableRef table(int id, int columns) => TableRef(
      id: id,
      file: 'f$id',
      tab: '',
      columns: [for (var c = 0; c < columns; c++) '열$c'],
    );
    final parts = chunkTables([
      table(0, 80),
      table(1, 80),
      table(2, 30),
      table(3, 5),
      table(4, 200), // 혼자서 한도를 넘는 표도 빠뜨리지 않는다
      table(5, 1),
    ]);
    expect(parts.map((p) => p.map((t) => t.id).toList()), [
      [0],
      [1, 2, 3],
      [4],
      [5],
    ]);
    // 열이 적으면 표 수로 끊는다
    expect(
      chunkTables([for (var i = 0; i < 30; i++) table(i, 2)])
          .map((p) => p.length),
      [12, 12, 6],
    );
    expect(chunkTables([]), isEmpty);
  });

  group('앱이 읽는 방식', () {
    late Map<String, dynamic> scan;
    setUp(() async {
      scan = _scan();
      await annotateScan(
        scan,
        _fake(_verdicts),
        now: DateTime.utc(2026, 12, 6),
      );
    });

    test('스캔 파일에 판단과 모델 이름이 적힌다', () {
      expect(scan['classifier'], {
        'model': 'claude-sonnet-5-5',
        'prompt': 'v1',
        'at': '2026-12-06T00:00:00.000Z',
      });
      final llm = scan['files'][0]['tables'][0]['llm'] as List;
      expect(llm.map((v) => v['column']), ['날짜', '아동', '상담 내용', '가정 형편']);
      expect(scan['files'][3]['tables'][0].containsKey('llm'), isFalse);
    });

    test('규칙이 놓친 열을 LLM 이 읽으면 종류와 등급과 건수가 달라진다', () {
      final rules = importScan(scan, useLlm: false);
      final llm = importScan(scan);
      final before = rules.data.resource('a');
      final after = llm.data.resource('a');
      expect(before.piiTypes, isEmpty);
      expect(before.records, 0);
      expect(after.piiTypes, ['counsel', 'family', 'name']);
      expect(gradeFor(after.piiTypes), Grade.high);
      expect(after.records, 40);
      expect(
        after.rationale,
        contains("'상담 내용' 열은 AI 가 상담 기록으로 읽었습니다 (시험용 이유)."),
      );
    });

    test('규칙이 잘못 잡은 열을 LLM 이 바로잡으면 개인정보 자료에서 빠진다', () {
      final before = importScan(scan, useLlm: false).data.resource('b');
      final after = importScan(scan).data.resource('b');
      expect(before.piiTypes, ['name']);
      expect(before.records, 15);
      expect(after.piiTypes, isEmpty);
      expect(after.records, 0);
      expect(after.rationale, contains("'프로그램 이름' 열은 AI 가 개인정보가 아니라고 읽었습니다"));
    });

    test('규칙과 똑같이 읽은 열은 규칙이 찾은 것으로 남고, 판단이 없는 표는 규칙으로 읽는다', () {
      final r = importScan(scan);
      expect(
        r.data.resource('c').rationale,
        "열 이름 '이름', '연락처' 에서 개인정보 항목을 찾았습니다.",
      );
      expect(r.data.resource('d').piiTypes, isEmpty);
      expect(
        [
          r.report.foundByLlm,
          r.report.clearedByLlm,
          r.report.changedByLlm,
          r.report.regradedByLlm,
          r.report.classifier,
        ],
        [1, 1, 2, 2, 'claude-sonnet-5-5'],
      );
      final off = importScan(scan, useLlm: false).report;
      expect([off.changedByLlm, off.classifier], [0, null]);
    });

    test('LLM 판단이 유출 건수, 민감 높음 자료 수, 최소 차단 권한 수를 바꾼다', () {
      final i = llmImpact(scan);
      expect(i.regraded, [
        ('상담 기록', Grade.none, Grade.high),
        ('프로그램 시간표', Grade.low, Grade.none),
      ]);
      final (name, was, now) = i.rows.firstWhere((r) => r.$1.contains('링크'));
      expect(name, isNotEmpty);
      // 링크만 있으면 누구나: 규칙만으로는 시간표 15건, LLM 을 넣으면 상담 기록 40건
      expect([was.records, was.high, was.cut], [15, 0, 0]);
      expect([now.records, now.high, now.cut], [40, 1, 1]);
      expect(impactText(scan), contains('| 상담 기록 | 없음 | 높음 |'));
    });
  });

  test('정답셋 채점: 낱말 규칙의 점수와 표', () {
    final items = eval.loadAnswers();
    expect(items.length, 37);
    for (final i in items) {
      expect(llmKinds.keys, containsAll(i.answer), reason: i.column);
    }
    final right = items.where((i) => eval.same(i.rule, i.answer)).length;
    expect(right, 16);
    final text = eval.report(items, null);
    expect(text, contains('| **합계** | **37** | **16** | **-** |'));
    // LLM 답이 있으면 달라진 곳을 적는다
    for (final i in items) {
      i.llm = i.answer;
    }
    final full = eval.report(items, {
      'model': classifierModel,
      'prompt': 'v1',
      'at': 'now',
    });
    expect(full, contains('| **합계** | **37** | **16** | **37** |'));
    expect(full, contains('규칙은 틀리고 LLM 은 맞힌 열 21개'));
  });

  test('열쇠가 없으면 보내는 함수를 만들지 않는다', () {
    if ((Platform.environment['ANTHROPIC_API_KEY'] ?? '').isEmpty &&
        (Platform.environment['ANTHROPIC_AUTH_TOKEN'] ?? '').isEmpty) {
      expect(sendFromEnvironment(), isNull);
    }
  });

  group('Claude Code 헤드리스 모드', () {
    final tables = [
      const TableRef(id: 0, file: '명단', tab: '', columns: ['학생명', '반']),
    ];

    test('시스템 프롬프트에 답의 스키마를 글로 덧붙인다', () {
      final prompt = claudeCodeSystemPrompt(classifierRequest(tables));
      expect(prompt, startsWith(classifierSystemPrompt));
      expect(prompt, contains('"additionalProperties":false'));
      expect(prompt, contains('JSON 하나만'));
    });

    test('코드 블록이나 앞뒤 말이 붙은 답에서도 JSON 을 꺼낸다', () {
      expect(jsonFromReply('```json\n{"tables":[]}\n```'), '{"tables":[]}');
      expect(jsonFromReply('답입니다: {"a":{"b":1}} 끝'), '{"a":{"b":1}}');
      expect(() => jsonFromReply('모르겠습니다'), throwsFormatException);
    });

    test('출력을 API 응답 모양으로 옮기면 같은 코드로 읽힌다', () {
      final response = responseFromClaudeCode({
        'subtype': 'success',
        'is_error': false,
        'result': '```json\n{"tables":[{"id":0,"columns":[{"i":0,"kinds":["name"],"why":"학생 이름"},{"i":1,"kinds":[],"why":"반 이름"}]}]}\n```',
        'modelUsage': {classifierModel: {}},
      });
      expect(response['via'], viaClaudeCode);
      final got = readClassifierResponse(response, tables);
      expect(got[0]!.map((v) => v.kinds), [
        ['name'],
        <String>[],
      ]);
    });

    test('실패한 출력은 오류로 알린다', () {
      expect(
        () => responseFromClaudeCode({
          'subtype': 'error_during_execution',
          'is_error': true,
        }),
        throwsFormatException,
      );
    });

    test('--claude-code 를 붙이면 열쇠 없이도 보내는 함수를 고른다', () {
      expect(pickSend(['--run', '--claude-code'])!.$2, viaClaudeCode);
    });
  });
}
