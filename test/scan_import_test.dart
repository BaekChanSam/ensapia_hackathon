import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riscope/exposure.dart';
import 'package:riscope/models.dart';
import 'package:riscope/scan_import.dart';

/// scan/test/make-fixture.js 가 가짜 드라이브를 스캔 스크립트에 통과시켜 만든 결과.
Map<String, dynamic> fixture() =>
    jsonDecode(File('test/fixtures/scan_sample.json').readAsStringSync())
        as Map<String, dynamic>;

/// scan/example/make-example.js 가 만든 예시 학원 드라이브. 지난주 스캔과의 비교가 들어 있습니다.
Map<String, dynamic> example() =>
    jsonDecode(File('assets/data/scan_example.json').readAsStringSync())
        as Map<String, dynamic>;

void main() {
  final imported = importScan(fixture());
  final d = imported.data;

  group('열 이름 분류', () {
    test('흔한 열 이름에서 개인정보 종류를 찾는다', () {
      expect(piiInColumn('보호자 연락처(비상)'), {'phone'});
      expect(piiInColumn('Full Name'), {'name'});
      expect(piiInColumn('주민번호 뒷자리'), {'rrn'});
      expect(piiInColumn('복용 중인 약'), {'health'});
      expect(piiInColumn('강사 신분증 사본'), {'rrn'});
      expect(piiInColumn('타임스탬프'), isEmpty);
    });

    test("'이메일 주소'를 집 주소로 읽지 않는다", () {
      expect(piiInColumn('이메일 주소'), {'email'});
      expect(piiInColumn('메일주소'), {'email'});
      expect(piiInColumn('집 주소'), {'address'});
    });
  });

  group('스캔 결과 읽기', () {
    test('폴더와 사진은 빼고 자료로 올린다', () {
      expect(d.resources.map((r) => r.id), ['s1', 'sd1', 's2', 'c1', 'e1']);
      expect(imported.report.skipped, 2);
      expect(imported.report.complete, isTrue);
      expect(d.resource('s1').link, 'https://drive.google.com/open?id=s1');
    });

    test('열 이름에 없는 개인정보를 값의 모양에서 찾아 등급을 올린다', () {
      final s1 = d.resource('s1');
      // 이름·연락처는 열 이름에서, 이메일('보호자 메일')과 주민등록번호('비고')는 값의 모양에서
      expect(s1.piiTypes, ['email', 'name', 'phone', 'rrn']);
      expect(gradeFor(s1.piiTypes), Grade.high);
      expect(s1.records, 41);
      expect(s1.rationale, contains("열 이름 '이름', '연락처' 에서"));
      expect(
        s1.rationale,
        contains("'비고' 열은 이름에는 드러나지 않지만 값의 모양이 주민등록번호입니다 (표본 10행 중 10행)."),
      );
      // 열 이름이 이미 말해 준 것은 다시 적지 않는다
      expect(s1.rationale, isNot(contains("'연락처' 열은")));
      expect(imported.report.foundByValue, 1);
    });

    test('행 수를 모르는 자료와 공유 현황을 못 본 자료를 센다', () {
      expect(d.resource('c1').piiTypes, ['name', 'studentId']);
      expect(d.resource('c1').records, 2);
      expect(imported.report.unknownRecords, 0);
      expect(imported.report.hiddenSharing, 1); // 내가 공유할 수 없는 '남의 시트'
      expect(d.resource('e1').rationale, contains('엑셀'));
    });

    test('공유 대상마다 계정을 만들고, 조직 안 계정은 이름으로 부른다', () {
      expect(d.accounts.map((a) => a.id), [
        'lead@festa.example.org',
        'anyone',
        'editor@vendor.example.com',
        'temp@festa.example.org',
        'group:staff@festa.example.org',
        'other@festa.example.org',
      ]);
      final lead = d.account('lead@festa.example.org');
      expect([lead.role, lead.name], ['스캔한 계정', '김하늘']);
      expect(d.account('temp@festa.example.org').name, 'temp');
      // 조직 밖 계정은 주소 전체로 드러낸다
      final vendor = d.account('editor@vendor.example.com');
      expect(
        [vendor.name, vendor.external],
        ['editor@vendor.example.com', true],
      );
      expect(d.account('anyone').external, isTrue);
    });

    test('링크 공유는 모든 계정에 열린다', () {
      for (final a in d.accounts) {
        expect(computeExposure(d, a).canOpen('s1'), isTrue, reason: a.id);
      }
      final group = d.account('group:staff@festa.example.org');
      expect(computeExposure(d, group).resourceIds, {'s1', 'sd1'});
    });

    test('권한이 어느 폴더에서 내려왔는지와 만료일을 적는다', () {
      Grant of(String who) =>
          d.grants.singleWhere((g) => g.resource == 's1' && g.grantee == who);
      expect(
        of('editor@vendor.example.com').reason,
        "직접 공유, 편집, 폴더 '2026 봄축제' 공유에서 내려옴",
      );
      expect(of(anyoneGroupId).reason, '링크 공유, 보기');
      expect(
        of('temp@festa.example.org').reason,
        matches(r'^직접 공유, 보기, 2026-12-3\d 만료$'),
      );
      expect(of('lead@festa.example.org').fixed, isTrue);
    });
  });

  group('실제 드라이브에서 만나는 모양', () {
    Map<String, dynamic> scanOf(
      List<Map<String, dynamic>> files, {
      String me = 'me@gmail.com',
      String? domain,
    }) => {
      'format': 'riscope-scan',
      'version': 2,
      'scannedAt': '2026-12-06T06:00:00.000Z',
      'scanner': {'email': me, 'name': '나', 'domain': domain},
      'complete': true,
      'notes': <String>[],
      'files': files,
      'since': null,
    };
    Map<String, dynamic> sheet(
      String id, {
      String owner = 'me@gmail.com',
      List<Map<String, dynamic>>? permissions,
      bool visible = true,
      List<String> columns = const ['이름', '주민등록번호'],
      List<Map<String, dynamic>>? llm,
    }) => {
      'id': id,
      'name': '명단 $id',
      'kind': 'sheet',
      'owner': owner,
      'created': '2024-03-01T09:00:00Z',
      'modified': '2026-12-01T00:00:00Z',
      'parent': null,
      'sharingVisible': visible,
      'permissions':
          permissions ??
          [
            {'id': 'o', 'type': 'user', 'role': 'owner', 'email': owner},
          ],
      'tables': [
        {'title': 't', 'columns': columns, 'records': 300, 'llm': ?llm},
      ],
    };

    test('조직 도메인이 없는 개인 계정에서는 다른 계정을 모두 바깥으로 본다', () {
      final data = importScan(
        scanOf([
          sheet(
            'a',
            permissions: [
              {
                'id': 'o',
                'type': 'user',
                'role': 'owner',
                'email': 'me@gmail.com',
              },
              {
                'id': 'v',
                'type': 'user',
                'role': 'writer',
                'email': 'vendor@naver.com',
              },
              {
                'id': 'f',
                'type': 'user',
                'role': 'reader',
                'email': 'friend@gmail.com',
              },
            ],
          ),
        ]),
      ).data;
      expect(data.account('me@gmail.com').external, isFalse);
      expect(data.account('vendor@naver.com').external, isTrue);
      // 같은 gmail 이어도 같은 조직이라는 뜻이 아니다
      expect(data.account('friend@gmail.com').external, isTrue);
      expect(data.account('vendor@naver.com').name, 'vendor@naver.com');
      final reasons = {for (final g in data.grants) g.grantee: g.cleanupReason};
      expect(reasons['vendor@naver.com'], '조직 밖 계정이 개인정보 자료를 편집할 수 있음');
      expect(reasons['me@gmail.com'], isNull);
    });

    test('조직 도메인이 있으면 같은 도메인 계정은 안쪽이다', () {
      final data = importScan(
        scanOf(
          [
            sheet(
              'a',
              owner: 'me@org.kr',
              permissions: [
                {
                  'id': 'o',
                  'type': 'user',
                  'role': 'owner',
                  'email': 'me@org.kr',
                },
                {
                  'id': 'c',
                  'type': 'user',
                  'role': 'writer',
                  'email': 'kim@org.kr',
                },
                {
                  'id': 'v',
                  'type': 'user',
                  'role': 'writer',
                  'email': 'kim@gmail.com',
                },
              ],
            ),
          ],
          me: 'me@org.kr',
          domain: 'org.kr',
        ),
      ).data;
      expect(data.account('kim@org.kr').external, isFalse);
      expect(data.account('kim@gmail.com').external, isTrue);
    });

    test('공유 현황이 숨겨진 남의 파일도 스캔한 계정으로는 열린다', () {
      final data = importScan(
        scanOf(
          [sheet('a', owner: 'boss@org.kr', permissions: [], visible: false)],
          me: 'me@org.kr',
          domain: 'org.kr',
        ),
      ).data;
      final me = computeExposure(data, data.account('me@org.kr'));
      expect(me.canOpen('a'), isTrue);
      expect(summarize(data, me).records, 300);
      final mine = data.grants.singleWhere((g) => g.grantee == 'me@org.kr');
      expect(mine.level, 'view');
      expect(mine.fixed, isFalse);
      expect(mine.reason, contains('공유 현황은 볼 수 없음'));
      // 소유자도 그대로 있다
      expect(
        computeExposure(data, data.account('boss@org.kr')).canOpen('a'),
        isTrue,
      );
    });

    test('소유자도 공유도 모르는 공유 드라이브 파일은 스캔한 계정에만 연다', () {
      final file = sheet('a', permissions: [], visible: false)
        ..['owner'] = null;
      final data = importScan(scanOf([file], me: 'me@org.kr', domain: 'org.kr'))
          .data;
      expect(data.grants.map((g) => g.grantee), ['me@org.kr']);
    });

    test('주소가 없는 권한이 있어도 읽고, 주소를 모르는 계정으로 둔다', () {
      final data = importScan(
        scanOf([
          sheet(
            'a',
            permissions: [
              {
                'id': 'o',
                'type': 'user',
                'role': 'owner',
                'email': 'me@gmail.com',
              },
              {'id': 'gone1', 'type': 'user', 'role': 'writer'},
              {
                'id': 'gone2',
                'type': 'group',
                'role': 'reader',
                'name': '옛 모임',
              },
            ],
          ),
          sheet(
            'b',
            permissions: [
              {
                'id': 'o',
                'type': 'user',
                'role': 'owner',
                'email': 'me@gmail.com',
              },
              {'id': 'gone1', 'type': 'user', 'role': 'reader'},
            ],
          ),
        ]),
      ).data;
      final gone = data.account('unknown:gone1');
      expect([gone.name, gone.external], ['주소를 알 수 없는 계정', true]);
      expect(data.account('unknown:gone2').name, '옛 모임');
      // 같은 권한 id 는 같은 계정이다: 두 파일이 한 계정에 모인다
      expect(computeExposure(data, gone).resourceIds, {'a', 'b'});
    });

    test('같은 이름의 열이 여럿이면 LLM 판단을 합친다', () {
      Grade grade(List<Map<String, dynamic>> llm) {
        final data = importScan(
          scanOf([
              sheet('a', columns: ['이름', '내용', '내용'], llm: llm),
            ])
            ..['classifier'] = {
              'model': 'm',
              'prompt': 'v1',
              'at': '2026-12-06T00:00:00Z',
            },
        ).data;
        return gradeFor(data.resource('a').piiTypes);
      }

      const counsel = {
        'column': '내용',
        'kinds': ['counsel'],
        'why': '상담 기록',
      };
      const none = {'column': '내용', 'kinds': <String>[], 'why': '일반 메모'};
      const name = {
        'column': '이름',
        'kinds': ['name'],
        'why': '',
      };
      // 어느 쪽이 뒤에 오든 결과가 같다
      expect(grade([name, counsel, none]), Grade.high);
      expect(grade([name, none, counsel]), Grade.high);
    });
  });

  group('올린 파일 글자 읽기', () {
    String message(String text) {
      try {
        readScanText(text);
      } on FormatException catch (e) {
        return e.message;
      }
      return '';
    }

    test('정상 파일은 그대로 읽습니다', () {
      final scan = readScanText(jsonEncode(fixture()));
      expect(scan.data.resources, isNotEmpty);
    });

    test('어떤 파일이 와도 한국어로 이유를 말합니다', () {
      final cut = jsonEncode(fixture());
      final broken = <String>[
        '',
        '   ',
        'not json',
        cut.substring(0, cut.length ~/ 2),
        '[]',
        'null',
        '3',
        '"riscope-scan"',
        '{}',
        '{"format":"riscope-scan"}',
        '{"format":"riscope-scan","version":1}',
        '{"format":"riscope-scan","version":2,"scanner":{"email":"a@b.c"},'
            '"scannedAt":"어제","files":[]}',
        '{"format":"riscope-scan","version":2,"scanner":{"email":"a@b.c"},'
            '"scannedAt":"2026-12-01T00:00:00Z","files":{}}',
        '{"format":"riscope-scan","version":2,"scanner":{"email":"a@b.c"},'
            '"scannedAt":"2026-12-01T00:00:00Z","files":[{"kind":"sheet"}]}',
        '{"format":"riscope-scan","version":2,"scanner":"나",'
            '"scannedAt":"2026-12-01T00:00:00Z","files":[]}',
      ];
      for (final text in broken) {
        final said = message(text);
        expect(said, isNotEmpty, reason: '오류가 나야 합니다: $text');
        expect(
          RegExp('[가-힣]').hasMatch(said),
          isTrue,
          reason: '한국어 문장이어야 합니다: $said',
        );
        expect(
          said.contains('Exception') ||
              said.contains('Unexpected') ||
              said.contains('Invalid') ||
              said.contains('subtype'),
          isFalse,
          reason: '엔진 오류 문장이 새면 안 됩니다: $said',
        );
      }
    });

    test('빈 파일과 JSON 이 아닌 파일은 다르게 말합니다', () {
      expect(message(''), '빈 파일입니다.');
      expect(message('안녕하세요'), contains('JSON 파일이 아닙니다'));
    });
  });

  group('정리 후보 규칙', () {
    test('링크 공유와 외부 편집 권한을 후보로 올리고, 소유자와 만료일이 걸린 권한은 올리지 않는다', () {
      final s1 = d.grants.where((g) => g.resource == 's1').toList();
      expect(s1.map((g) => g.cleanupReason), [
        null, // 소유자
        '링크만 있으면 누구나 열 수 있는 개인정보 자료',
        '조직 밖 계정이 개인정보 자료를 편집할 수 있음',
        null, // 12월 31일에 만료되는 권한
      ]);
      // 개인정보가 없는 자료의 그룹 공유는 후보가 아니다
      expect(
        d.grants.singleWhere((g) => g.resource == 'sd1').cleanupReason,
        isNull,
      );
    });

    test('다른 경로가 남으면 권한 하나를 회수해도 닫히지 않는다', () {
      final vendor = d.grants.singleWhere(
        (g) => g.grantee == 'editor@vendor.example.com',
      );
      final link = d.grants.singleWhere((g) => g.grantee == anyoneGroupId);
      // 외부 계정은 링크로도 열 수 있어서, 편집 권한만 회수하면 닫히지 않는다
      expect(impactOf(d, vendor).closedFor, isEmpty);
      // 링크 공유를 먼저 회수하면 그때는 닫힌다
      expect(
        impactOf(d, vendor, revoked: {link.id}).closedFor.map((a) => a.id),
        ['editor@vendor.example.com'],
      );
      expect(rankCleanup(d).first.grant.id, link.id);
    });

    test('오래 고치지 않은 민감 자료의 편집 권한과 도메인 공유를 후보로 올린다', () {
      final j = fixture();
      final files = (j['files'] as List).cast<Map<String, dynamic>>();
      final s1 = files.firstWhere((f) => f['id'] == 's1');
      s1['modified'] = '2025-01-01T00:00:00Z';
      s1['permissions'] = [
        {'type': 'user', 'role': 'owner', 'email': 'lead@festa.example.org'},
        {'type': 'user', 'role': 'writer', 'email': 'kim@festa.example.org'},
        {
          'type': 'domain',
          'role': 'reader',
          'domain': 'festa.example.org',
          'discoverable': false,
        },
      ];
      // 외부 계정은 다른 파일에서만 보기 권한을 갖게 한다
      files.firstWhere((f) => f['id'] == 'c1')['permissions'] = [
        {
          'type': 'user',
          'role': 'reader',
          'email': 'editor@vendor.example.com',
        },
      ];
      final data = importScan(j).data;
      final grants = data.grants.where((g) => g.resource == 's1').toList();
      expect(grants[1].cleanupReason, '1년 넘게 고치지 않은 민감 자료의 편집 권한');
      expect(grants[2].cleanupReason, '조직 전체에 열린 민감 등급 높음 자료');
      // 도메인 공유는 조직 안 계정에만 열린다
      bool opens(String who) =>
          computeExposure(data, data.account(who)).canOpen('s1');
      expect(opens('kim@festa.example.org'), isTrue);
      expect(opens('editor@vendor.example.com'), isFalse);
    });
  });

  group('지난 스캔과 비교', () {
    test('처음 스캔이면 비교가 없다', () {
      expect(imported.report.since, isNull);
    });

    test('새로 생긴 공유를 위험한 것부터 놓는다', () {
      final since = importScan(example()).report.since!;
      expect([since.openedTotal, since.closedTotal, since.risky], [4, 1, 3]);
      expect(since.previous, matches(r'^2026-11-(29|28)$'));
      expect(
        [
          for (final c in since.opened)
            '${c.resource} | ${c.who} | ${c.detail}',
        ],
        [
          '수강료 납부 내역 | kim@taxoffice.example.com | 보기에서 편집으로 바뀜',
          '2024 여름 캠프 참가자 | studio.hana@gmail.com | 편집 권한이 생김',
          '겨울방학 특강 신청 (응답) | 링크를 아는 누구나 | 새 파일, 보기 권한',
          '겨울방학 특강 신청 (응답) | teachers@saebom.example | 새 파일, 보기 권한',
        ],
      );
      expect(
        [for (final c in since.opened) c.risky],
        [true, true, true, false],
      );
    });
  });

  group('예시 학원 드라이브', () {
    final ex = importScan(example());

    test('열 이름만 보면 평범한 메모에서 주민등록번호를 찾는다', () {
      final memo = ex.data.resources.singleWhere((r) => r.name == '강사 계약 메모');
      expect(memo.piiTypes, ['name', 'rrn']);
      expect(gradeFor(memo.piiTypes), Grade.high);
      expect(ex.report.foundByValue, 1);
    });

    test('폴더 공유에서 내려온 권한은 정리 후보에도 그 폴더를 적는다', () {
      final roster = ex.data.resources.singleWhere(
        (r) => r.name == '2026 원생 명단',
      );
      final domain = ex.data.grants.singleWhere(
        (g) =>
            g.resource == roster.id &&
            g.grantee == domainGroupId('saebom.example'),
      );
      expect(domain.cleanupReason, '조직 전체에 열린 민감 등급 높음 자료');
      expect(domain.reason, contains("폴더 '원생 관리' 공유에서 내려옴"));
    });
  });

  test('다른 형식의 파일은 거절한다', () {
    expect(() => importScan({'format': 'x'}), throwsFormatException);
    expect(
      () => importScan({...fixture(), 'version': 3}),
      throwsFormatException,
    );
  });
}
