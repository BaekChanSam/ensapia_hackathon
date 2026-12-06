/// Claude Messages API 를 부르고, 보낸 것과 받은 것을 그대로 로그에 남깁니다.
///
/// Dart 에는 공식 SDK 가 없어 HTTP 로 직접 부릅니다.
/// 열쇠는 환경 변수에서만 읽고, 로그에는 적지 않습니다.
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
String saveLog(String name, DateTime at, List<Map<String, dynamic>> log) {
  final stamp = at.toUtc().toIso8601String().replaceAll(RegExp('[:.]'), '-');
  final file = File('tool/classify/logs/$name-$stamp.json')
    ..createSync(recursive: true)
    ..writeAsStringSync(
      '${const JsonEncoder.withIndent(' ').convert({'model': classifierModel, 'prompt': classifierPromptVersion, 'at': at.toUtc().toIso8601String(), 'calls': log})}\n',
    );
  return file.path;
}

const missingKeyMessage = '''
API 열쇠가 없습니다. 터미널에서 아래처럼 넣은 뒤 다시 실행하세요. 열쇠는 채팅이나 파일에 적지 마세요.

  export ANTHROPIC_API_KEY=...   (https://platform.claude.com 에서 만든 열쇠)
''';
