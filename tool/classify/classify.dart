/// 스캔 파일의 열 이름을 LLM 에게 읽혀, 판단이 덧붙은 스캔 파일을 만듭니다.
///
///   dart run tool/classify/classify.dart <스캔 파일> [결과 파일] [--claude-code]
///
/// 보내는 것은 파일 이름, 탭 이름, 열 이름뿐입니다. 결과 파일을 Riscope 에 올리면 앱이 그 판단을 읽습니다.
/// 보낸 요청과 받은 응답은 tool/classify/logs/ 에 그대로 남습니다.
library;

import 'dart:convert';
import 'dart:io';

import 'package:riscope/llm_columns.dart';

import 'api.dart';
import 'impact.dart';

Future<void> main(List<String> all) async {
  final args = all.where((a) => !a.startsWith('--')).toList();
  if (args.isEmpty) {
    stderr.writeln(
      '사용법: dart run tool/classify/classify.dart <스캔 파일> [결과 파일] [--claude-code]',
    );
    exit(2);
  }
  final picked = pickSend(all);
  if (picked == null) {
    stderr.writeln(missingKeyMessage);
    exit(2);
  }
  final (send, via) = picked;
  final input = File(args[0]);
  final scan = jsonDecode(input.readAsStringSync()) as Map<String, dynamic>;
  final output = args.length > 1
      ? args[1]
      : args[0].replaceFirst(RegExp(r'\.json$'), '-llm.json');

  final now = DateTime.now();
  final log = <Map<String, dynamic>>[];
  final asked = await annotateScan(scan, send, now: now, log: log);
  File(output).writeAsStringSync('${jsonEncode(scan)}\n');

  stdout
    ..writeln('표 $asked개의 열 이름을 $classifierModel 에게 읽혔습니다 ($via).')
    ..writeln('결과 파일: $output')
    ..writeln('로그: ${saveLog('classify', now, log, via: via)}')
    ..writeln()
    ..writeln(impactText(scan));
}
