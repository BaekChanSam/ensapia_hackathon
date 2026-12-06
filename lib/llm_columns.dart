/// 열 이름의 뜻을 LLM 에게 묻는 부분.
///
/// 낱말 규칙(scan_import.dart 의 scanKeywordRules)은 정해 둔 낱말이 들어 있는지만 봅니다.
/// 그래서 '학생명', 'HP', '수급 여부'처럼 목록에 없는 이름은 놓치고,
/// '은행나무반', '홈페이지 주소'처럼 낱말만 겹치는 이름은 잘못 잡습니다.
/// LLM 은 파일 이름과 열 이름을 함께 읽고 그 열에 어떤 정보가 들어 있을지 판단합니다.
///
/// LLM 에게 보내는 것은 파일 이름, 탭 이름, 열 이름뿐입니다. 셀 값은 스캔 파일에 없으므로 보낼 수도 없습니다.
/// 이 파일은 요청을 만들고 답을 읽는 순수 함수만 담습니다. 실제로 보내는 일은 tool/classify/ 가 합니다.
/// 앱은 LLM 을 부르지 않고, 스캔 파일에 적혀 온 판단(tables[].llm)만 읽습니다.
library;

import 'dart:convert';

/// 판단을 맡긴 모델. 비교 결과를 다시 만들 수 있게 하나로 고정합니다.
const classifierModel = 'claude-sonnet-5-5';

/// 프롬프트를 고치면 이 값을 올립니다. 스캔 파일의 classifier.prompt 에 남습니다.
const classifierPromptVersion = 'v1';

/// LLM 이 고를 수 있는 종류. 이 밖의 값은 답으로 받지 않습니다.
const llmKinds = <String, String>{
  'name': '사람의 이름 (본인, 보호자, 담당자 등)',
  'phone': '전화번호, 휴대폰 번호',
  'email': '이메일 주소',
  'address': '사는 곳의 주소',
  'birth': '생년월일',
  'rrn': '주민등록번호, 외국인등록번호, 여권번호 같은 고유식별번호',
  'account': '은행 계좌번호',
  'credential': '비밀번호 등 로그인에 쓰는 인증 정보',
  'health': '건강 상태, 질병, 알레르기, 복용 약, 장애',
  'family': '가정 형편: 수급 여부, 소득, 가족 구성 같은 생활 형편',
  'counsel': '상담 내용, 생활 기록, 징계처럼 사람을 평가하거나 관찰한 기록',
  'belief': '종교, 신념, 정치적 견해',
  'studentId': '학번, 사번 같은 구성원 번호',
  'dept': '학과, 전공, 소속 부서',
  'signature': '서명',
  'photo': '얼굴 사진이나 영상',
  'snsId': 'SNS 나 메신저 계정',
  'plate': '차량번호',
  'license': '자격증이나 면허 번호',
};

const classifierSystemPrompt = '''
당신은 작은 조직(학원, 지역아동센터, 동아리, 학생회)의 구글 드라이브를 점검하는 개인정보 담당자입니다.
스프레드시트의 파일 이름, 탭 이름, 열 이름만 보고 각 열에 어떤 개인정보가 들어 있을지 판단합니다. 셀의 값은 볼 수 없습니다.

판단하는 법
- 낱말이 아니라 뜻을 읽으세요. "주소록 버전"은 사는 곳이 아니고, "메일 수신 동의"는 이메일 주소가 아닙니다.
- 줄임말과 영어 표기도 뜻으로 읽으세요. "Tel"은 전화번호, "E-mail"은 이메일 주소입니다.
- 열 이름만으로 모호하면 파일 이름과 탭 이름, 같은 표의 다른 열을 보고 판단하세요. 보험 가입 명단의 "식별번호"는 주민등록번호일 가능성이 큽니다.
- 그 열에 사람에 관한 정보가 들어 있을 때만 종류를 고르세요. "출석", "단가", "동의 여부"처럼 그 자체로 개인정보가 아닌 열은 빈 목록으로 답하세요.
- "메모", "기타"처럼 이름으로는 무엇이 들어 있을지 알 수 없는 열은 추측하지 말고 빈 목록으로 답하세요. 그런 열은 값의 모양을 세는 다른 검사가 맡습니다.
- 한 열에 두 가지가 함께 들어 있으면 둘 다 고르세요.

답은 받은 표마다, 받은 열 번호(i)마다 하나씩 빠짐없이 주세요. why 에는 그렇게 본 이유를 한국어 한 문장으로 적으세요.''';

/// 판단을 맡길 표 하나.
class TableRef {
  const TableRef({
    required this.id,
    required this.file,
    required this.tab,
    required this.columns,
  });

  /// 요청 안에서 표를 가리키는 번호. 답을 제자리에 돌려놓는 데 씁니다.
  final int id;
  final String file;
  final String tab;
  final List<String> columns;

  Map<String, dynamic> toJson() => {
    'id': id,
    'file': file,
    if (tab.isNotEmpty && tab != file) 'tab': tab,
    'columns': [
      for (var i = 0; i < columns.length; i++) {'i': i, 'name': columns[i]},
    ],
  };
}

/// 열 하나에 대한 판단.
class ColumnVerdict {
  const ColumnVerdict(this.column, this.kinds, this.why);
  final String column;
  final List<String> kinds;
  final String why;

  Map<String, dynamic> toJson() => {
    'column': column,
    'kinds': kinds,
    'why': why,
  };
}

Map<String, dynamic> get _answerSchema => {
  'type': 'object',
  'additionalProperties': false,
  'required': ['tables'],
  'properties': {
    'tables': {
      'type': 'array',
      'items': {
        'type': 'object',
        'additionalProperties': false,
        'required': ['id', 'columns'],
        'properties': {
          'id': {'type': 'integer'},
          'columns': {
            'type': 'array',
            'items': {
              'type': 'object',
              'additionalProperties': false,
              'required': ['i', 'kinds', 'why'],
              'properties': {
                'i': {'type': 'integer'},
                'kinds': {
                  'type': 'array',
                  'items': {'type': 'string', 'enum': llmKinds.keys.toList()},
                },
                'why': {'type': 'string'},
              },
            },
          },
        },
      },
    },
  },
};

/// Messages API 에 보낼 요청 본문.
Map<String, dynamic> classifierRequest(List<TableRef> tables) => {
  'model': classifierModel,
  'max_tokens': 16000,
  'system':
      '$classifierSystemPrompt\n\n고를 수 있는 종류\n'
      '${llmKinds.entries.map((e) => '- ${e.key}: ${e.value}').join('\n')}',
  'messages': [
    {
      'role': 'user',
      'content': jsonEncode({'tables': tables.map((t) => t.toJson()).toList()}),
    },
  ],
  'output_config': {
    'effort': 'medium',
    'format': {'type': 'json_schema', 'schema': _answerSchema},
  },
};

/// 응답에서 판단을 꺼냅니다. 표 번호 -> 열마다의 판단.
///
/// 거절하거나 중간에 끊긴 응답은 [FormatException] 을 냅니다.
/// 모르는 표 번호, 범위를 벗어난 열 번호, 목록에 없는 종류는 버립니다.
/// 답이 빠진 열은 결과에 넣지 않습니다. 그런 열은 앱이 낱말 규칙으로 읽습니다.
Map<int, List<ColumnVerdict>> readClassifierResponse(
  Map<String, dynamic> response,
  List<TableRef> tables,
) {
  final stop = response['stop_reason'];
  if (stop != 'end_turn') {
    throw FormatException('모델이 답을 끝까지 주지 않았습니다 (stop_reason: $stop).');
  }
  final text = (response['content'] as List)
      .cast<Map<String, dynamic>>()
      .where((b) => b['type'] == 'text')
      .map((b) => b['text'] as String)
      .join();
  final answer = jsonDecode(text) as Map<String, dynamic>;
  final byId = {for (final t in tables) t.id: t};
  final out = <int, List<ColumnVerdict>>{};
  for (final t in (answer['tables'] as List).cast<Map<String, dynamic>>()) {
    final ref = byId[t['id']];
    if (ref == null) continue;
    final seen = <int>{};
    final verdicts = <ColumnVerdict>[];
    for (final c in (t['columns'] as List).cast<Map<String, dynamic>>()) {
      final i = c['i'] as int;
      if (i < 0 || i >= ref.columns.length || !seen.add(i)) continue;
      final kinds =
          (c['kinds'] as List)
              .cast<String>()
              .where(llmKinds.containsKey)
              .toSet()
              .toList()
            ..sort();
      verdicts.add(
        ColumnVerdict(ref.columns[i], kinds, (c['why'] as String).trim()),
      );
    }
    out[ref.id] = verdicts;
  }
  return out;
}

/// 스캔 파일에서 판단을 맡길 표를 모읍니다. 머리글이 없는 표("열 A")는 읽을 이름이 없어 뺍니다.
///
/// 돌려주는 목록의 순서가 곧 표 번호이고, 짝으로 온 표(스캔 파일 안의 그 자리)에 판단을 적어 넣습니다.
List<(TableRef, Map<String, dynamic>)> tablesToClassify(
  Map<String, dynamic> scan,
) {
  final out = <(TableRef, Map<String, dynamic>)>[];
  for (final f in (scan['files'] as List).cast<Map<String, dynamic>>()) {
    for (final t
        in (f['tables'] as List? ?? const []).cast<Map<String, dynamic>>()) {
      final columns = (t['columns'] as List).cast<String>();
      if (columns.isEmpty || t['headerless'] == true) continue;
      out.add((
        TableRef(
          id: out.length,
          file: f['name'] as String,
          tab: (t['title'] as String?) ?? '',
          columns: columns,
        ),
        t,
      ));
    }
  }
  return out;
}
