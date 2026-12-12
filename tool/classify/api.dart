/// Claude 에게 묻고, 보낸 것과 받은 것을 그대로 로그에 남깁니다.
///
/// 묻는 길은 둘입니다.
/// - API 열쇠: Messages API 를 HTTP 로 직접 부릅니다. 열쇠는 환경 변수에서만 읽고, 로그에는 적지 않습니다.
/// - Claude Code: 열쇠 없이 `claude -p`(헤드리스 모드)를 부릅니다. 로그인해 둔 계정으로 돌아갑니다.
library;

import 'dart:convert';
import 'dart:io';

import 'package:riscope/llm_columns.dart';

const _endpoint = 'https://api.anthropic.com/v1/messages';
const _apiVersion = '2026-10-21';

typedef Send = Future<Map<String, dynamic>> Function(Map<String, dynamic> body);

/// 환경 변수의 열쇠로 실제 API 를 부르는 함수. 열쇠가 없으면 null.
Send? sendFromEnvironment() {
  final key = Platform.environment['ANTHROPIC_API_KEY'] ?? '';
  final token = Platform.environment['ANTHROPIC_AUTH_TOKEN'] ?? '';
  if (key.isEmpty && token.isEmpty) return null;
  return (body) async {
    final client = HttpClient();
    try {
      final request = await client.postUrl(Uri.parse(_endpoint));
      request.headers
        ..set('content-type', 'application/json')
        ..set('anthropic-version', _apiVersion);
      if (key.isNotEmpty) {
        request.headers.set('x-api-key', key);
      } else {
        request.headers.set('authorization', 'Bearer $token');
      }
      request.add(utf8.encode(jsonEncode(body)));
      final response = await request.close();
      final text = await utf8.decodeStream(response);
      if (response.statusCode != 200) {
        throw HttpException('API 오류 ${response.statusCode}: $text');
      }
      return jsonDecode(text) as Map<String, dynamic>;
    } finally {
      client.close();
    }
  };
}

/// `--claude-code` 가 있으면 Claude Code 로, 없으면 환경 변수의 열쇠로 묻습니다.
/// 돌려주는 이름은 결과표와 로그에 "어떻게 물었는지"로 남습니다.
(Send, String)? pickSend(List<String> args) {
  if (args.contains('--claude-code')) {
    return (sendViaClaudeCode(), viaClaudeCode);
  }
  final send = sendFromEnvironment();
  return send == null ? null : (send, viaApi);
}

const viaApi = 'Messages API';
const viaClaudeCode = 'Claude Code 헤드리스 모드(claude -p)';

/// `claude -p` 에 넘길 시스템 프롬프트. API 에서는 output_config 가 답의 모양을 강제하지만
/// 헤드리스 모드에는 그 기능이 없어, 같은 스키마를 글로 덧붙입니다.
String claudeCodeSystemPrompt(Map<String, dynamic> body) {
  final schema = (body['output_config'] as Map)['format']['schema'];
  return '${body['system']}\n\n'
      '답의 모양\n'
      '아래 JSON 스키마에 맞는 JSON 하나만 출력하세요. 설명, 머리말, 코드 블록 표시(```)는 붙이지 마세요.\n'
      '${jsonEncode(schema)}';
}

/// `claude -p` 가 낸 글에서 JSON 을 꺼냅니다. 코드 블록으로 감쌌거나 앞뒤에 말을 붙였어도 읽습니다.
String jsonFromReply(String reply) {
  final start = reply.indexOf('{');
  final end = reply.lastIndexOf('}');
  if (start < 0 || end < start) {
    throw FormatException(
      '모델의 답에 JSON 이 없습니다: ${reply.length > 200 ? reply.substring(0, 200) : reply}',
    );
  }
  return reply.substring(start, end + 1);
}

/// `claude -p` 의 출력(--output-format json)을 Messages API 응답 모양으로 옮깁니다.
Map<String, dynamic> responseFromClaudeCode(Map<String, dynamic> out) {
  if (out['is_error'] == true || out['subtype'] != 'success') {
    throw FormatException(
      'claude -p 가 실패했습니다: ${out['subtype']} ${out['result'] ?? ''}',
    );
  }
  return {
    'via': viaClaudeCode,
    'stop_reason': 'end_turn',
    'content': [
      {'type': 'text', 'text': jsonFromReply(out['result'] as String)},
    ],
    'reply': out['result'],
    'models': (out['modelUsage'] as Map?)?.keys.toList(),
    'usage': out['usage'],
    'duration_ms': out['duration_ms'],
  };
}

/// Claude Code 를 헤드리스 모드로 부르는 함수. 도구와 MCP 는 모두 끄고, 빈 폴더에서 실행해
/// 프로젝트의 지시문(CLAUDE.md)이 섞이지 않게 합니다. 시스템 프롬프트는 우리 것으로 바꿉니다.
Send sendViaClaudeCode({String command = 'claude'}) => (body) async {
  final dir = Directory.systemTemp.createTempSync('riscope-classify-');
  try {
    final process = await Process.start(command, [
      '-p',
      '--model',
      body['model'] as String,
      '--system-prompt',
      claudeCodeSystemPrompt(body),
      '--tools',
      '',
      '--strict-mcp-config',
      '--output-format',
      'json',
    ], workingDirectory: dir.path);
    process.stdin.add(
      utf8.encode((body['messages'] as List).first['content'] as String),
    );
    await process.stdin.close();
    final out = await utf8.decodeStream(process.stdout);
    final err = await utf8.decodeStream(process.stderr);
    if (await process.exitCode != 0) {
      throw ProcessException(command, const [
        '-p',
      ], 'claude -p 가 실패했습니다: $err $out');
    }
    return responseFromClaudeCode(jsonDecode(out) as Map<String, dynamic>);
  } finally {
    dir.deleteSync(recursive: true);
  }
};

/// 한 번에 물어볼 표 묶음으로 나눕니다. 표는 [chunk] 개까지, 열은 합쳐서 [maxColumns] 개까지 담습니다.
/// 열이 많은 표가 몰리면 답이 길어져 중간에 잘리므로(max_tokens) 열 수로도 끊습니다.
List<List<TableRef>> chunkTables(
  List<TableRef> tables, {
  int chunk = 12,
  int maxColumns = 120,
}) {
  final parts = <List<TableRef>>[];
  var columns = 0;
  for (final t in tables) {
    final full =
        parts.isEmpty ||
        parts.last.length >= chunk ||
        columns + t.columns.length > maxColumns;
    if (full) {
      parts.add([]);
      columns = 0;
    }
    parts.last.add(t);
    columns += t.columns.length;
  }
  return parts;
}

/// 표를 나눠 물어보고 판단을 모읍니다. 요청과 응답은 [log] 에 쌓습니다.
Future<Map<int, List<ColumnVerdict>>> classifyTables(
  List<TableRef> tables,
  Send send, {
  int chunk = 12,
  int maxColumns = 120,
  List<Map<String, dynamic>>? log,
}) async {
  final out = <int, List<ColumnVerdict>>{};
  for (final part in chunkTables(
    tables,
    chunk: chunk,
    maxColumns: maxColumns,
  )) {
    final body = classifierRequest(part);
    final response = await send(body);
    log?.add({'request': body, 'response': response});
    out.addAll(readClassifierResponse(response, part));
  }
  return out;
}

/// 로그를 tool/classify/logs/ 에 저장하고 경로를 돌려줍니다.
String saveLog(
  String name,
  DateTime at,
  List<Map<String, dynamic>> log, {
  String via = viaApi,
}) {
  final stamp = at.toUtc().toIso8601String().replaceAll(RegExp('[:.]'), '-');
  final file = File('tool/classify/logs/$name-$stamp.json')
    ..createSync(recursive: true)
    ..writeAsStringSync(
      '${const JsonEncoder.withIndent(' ').convert({'model': classifierModel, 'via': via, 'prompt': classifierPromptVersion, 'at': at.toUtc().toIso8601String(), 'calls': log})}\n',
    );
  return file.path;
}

const missingKeyMessage = '''
API 열쇠가 없습니다. 터미널에서 아래처럼 넣은 뒤 다시 실행하세요. 열쇠는 채팅이나 파일에 적지 마세요.

  export ANTHROPIC_API_KEY=...   (https://platform.claude.com 에서 만든 열쇠)

열쇠가 없으면 명령 끝에 --claude-code 를 붙이세요. 로그인해 둔 Claude Code(claude -p)로 묻습니다.
''';
