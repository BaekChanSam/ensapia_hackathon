/**
 * 시연용 드라이브 채우기 (Google Apps Script)
 *
 * 새로 만든 시연용 구글 계정의 드라이브에 꾸며 낸 조직 "푸른숲 지역아동센터"의 자료와 공유 설정을 만듭니다.
 * 스캔 스크립트(riscope-scan.js)를 실제 구글에서 돌려 보려는 용도입니다.
 *
 * !! 시연용으로 새로 만든 계정에서만 실행하세요. 드라이브에 파일을 만들고 공유를 바꾸는 권한을 요청합니다.
 *    (스캔 스크립트는 읽기 권한만 씁니다. 그래서 이 파일은 따로 둡니다.)
 *
 * 순서
 *   1. 아래 FRIENDS 에 내가 가진 다른 구글 계정 주소를 0~2개 적습니다. (조직 밖 사람 역할)
 *   2. fillDrive 를 실행합니다. 1분쯤 걸립니다.
 *   3. 스캔 스크립트의 scan 을 실행합니다. (첫 스캔)
 *   4. changeSharing 을 실행하고 scan 을 한 번 더 실행합니다. ("지난 스캔 이후 달라진 공유"가 생깁니다)
 *   5. 다 쓰면 removeDemo 로 지웁니다.
 *
 * 들어가는 이름, 전화번호, 주민등록번호, 계좌번호는 모두 꾸며 낸 것입니다.
 * 전화번호는 쓰이지 않는 010-0000 국번이고, 주민등록번호는 검증 번호가 틀리게 만들었습니다.
 */

// 조직 밖 사람 역할을 할 내 다른 구글 계정. 실제로 있는 구글 계정이어야 공유됩니다.
// 첫째는 "캠프 업체이자 퇴사한 직원", 둘째는 "세무사이자 자원봉사자" 역할입니다. 비워 두면 링크 공유만 만듭니다.
var FRIENDS = [];

var DEMO_ROOT = '푸른숲 지역아동센터 (Riscope 시연)';
// 결과 파일에 남으면 안 되는 표시. check-scan.js 에 이 둘을 넘겨 확인합니다.
var DEMO_MARK = '리스코프확인7391';
var DEMO_MARK_PHONE = '010-0000-7391';

function fillDrive() {
  if (liveRoot_()) {
    throw new Error("'" + DEMO_ROOT + "' 폴더가 이미 있습니다. 다시 만들려면 removeDemo 를 먼저 실행하세요.");
  }
  var plan = buildPlan();
  var friends = FRIENDS.map(function (e) { return String(e).trim(); }).filter(String);
  var root = DriveApp.createFolder(DEMO_ROOT);
  var ids = {}; // 계획의 이름 → 드라이브 id

  plan.folders.forEach(function (f) {
    var folder = root.createFolder(f.name);
    ids[f.name] = folder.getId();
  });
  plan.files.forEach(function (f) {
    var folder = DriveApp.getFolderById(ids[f.folder]);
    if (f.csv !== undefined) {
      ids[f.name] = folder.createFile(f.name, f.csv, MimeType.CSV).getId();
    } else {
      var book = SpreadsheetApp.create(f.name);
      f.tabs.forEach(function (t, i) {
        var sheet = i === 0 ? book.getSheets()[0].setName(t.title) : book.insertSheet(t.title);
        var grid = rectangle_(t.rows);
        // 글자 그대로 넣습니다. 그러지 않으면 시트가 날짜나 숫자로 바꿔 적습니다.
        sheet.getRange(1, 1, grid.length, grid[0].length).setNumberFormat('@').setValues(grid);
        if (t.frozen) sheet.setFrozenRows(t.frozen);
        if (t.hidden) sheet.hideSheet();
      });
      SpreadsheetApp.flush();
      ids[f.name] = book.getId();
      DriveApp.getFileById(book.getId()).moveTo(folder);
    }
    Logger.log('만들었습니다: ' + f.folder + ' / ' + f.name);
  });

  plan.sharing.forEach(function (s) { share_(ids[s.target], s, friends); });
  Logger.log('끝났습니다. 폴더 ' + plan.folders.length + '개, 파일 ' + plan.files.length + '개. 이제 스캔 스크립트의 scan 을 실행하세요.');
  Logger.log(root.getUrl());
}

/** 첫 스캔 뒤에 실행합니다. 공유 두 건을 새로 열고 한 건을 닫습니다. */
function changeSharing() {
  var root = demoRoot_();
  var friends = FRIENDS.map(function (e) { return String(e).trim(); }).filter(String);
  buildPlan().changes.forEach(function (s) {
    var id = findInDemo_(root, s.target);
    if (s.remove) closeLink_(id, s);
    else share_(id, s, friends);
    Logger.log((s.remove ? '공유를 닫았습니다: ' : '공유를 열었습니다: ') + s.target);
  });
  Logger.log('끝났습니다. scan 을 한 번 더 실행하면 지난 스캔과 달라진 공유가 결과에 담깁니다.');
}

/** 시연용 폴더를 통째로 휴지통에 넣습니다. */
function removeDemo() {
  demoRoot_().setTrashed(true);
  Logger.log("'" + DEMO_ROOT + "' 폴더를 휴지통에 넣었습니다.");
}

function demoRoot_() {
  var root = liveRoot_();
  if (!root) throw new Error("'" + DEMO_ROOT + "' 폴더가 없습니다. fillDrive 를 먼저 실행하세요.");
  return root;
}

/** 시연용 폴더. 이름으로 찾으면 휴지통에 든 것도 나오므로 휴지통에 없는 것만 고릅니다. 없으면 null. */
function liveRoot_() {
  var it = DriveApp.getFoldersByName(DEMO_ROOT);
  while (it.hasNext()) {
    var folder = it.next();
    if (!folder.isTrashed()) return folder;
  }
  return null;
}

function findInDemo_(root, name) {
  var folders = root.getFolders();
  while (folders.hasNext()) {
    var folder = folders.next();
    if (folder.getName() === name) return folder.getId();
    var files = folder.getFilesByName(name);
    if (files.hasNext()) return files.next().getId();
  }
  throw new Error("'" + name + "' 을(를) 찾지 못했습니다.");
}

/** 공유 한 건을 겁니다. friend 번호의 계정이 없으면 건너뜁니다. 알림 메일은 보내지 않습니다. */
function share_(id, s, friends) {
  var body;
  if (s.link) body = { type: 'anyone', role: s.role };
  else if (friends[s.friend]) body = { type: 'user', role: s.role, emailAddress: friends[s.friend] };
  else return;
  var res = UrlFetchApp.fetch('https://www.googleapis.com/drive/v3/files/' + id + '/permissions?sendNotificationEmail=false', {
    method: 'post', contentType: 'application/json', payload: JSON.stringify(body), muteHttpExceptions: true,
    headers: { Authorization: 'Bearer ' + ScriptApp.getOAuthToken() },
  });
  if (res.getResponseCode() !== 200) {
    throw new Error("'" + s.target + "' 공유에 실패했습니다(" + res.getResponseCode() + '). ' + res.getContentText().slice(0, 300));
  }
}

/** 링크 공유를 닫습니다. 이미 닫혀 있으면(404) 그대로 둡니다. */
function closeLink_(id, s) {
  var res = UrlFetchApp.fetch('https://www.googleapis.com/drive/v3/files/' + id + '/permissions/anyoneWithLink', {
    method: 'delete', muteHttpExceptions: true,
    headers: { Authorization: 'Bearer ' + ScriptApp.getOAuthToken() },
  });
  var code = res.getResponseCode();
  if (code !== 204 && code !== 200 && code !== 404) {
    throw new Error("'" + s.target + "' 공유를 닫지 못했습니다(" + code + '). ' + res.getContentText().slice(0, 300));
  }
}

function rectangle_(rows) {
  var width = rows.reduce(function (w, r) { return Math.max(w, r.length); }, 1);
  return rows.map(function (r) {
    var out = r.map(String);
    while (out.length < width) out.push('');
    return out;
  });
}

// ---------------------------------------------------------------------------
// 아래는 무엇을 만들지 정한 계획입니다. 구글을 부르지 않으므로 이 컴퓨터에서 그대로 시험합니다.
// ---------------------------------------------------------------------------

var FAMILY = ['서', '한', '오', '윤', '문', '배', '남', '류', '진', '표'];
var GIVEN = ['지우', '도윤', '하람', '서아', '이준', '채원', '시온', '유주', '건우', '다온', '라희', '태오', '소율', '준서', '아린', '은호'];
var SCHOOLS = ['푸른초', '솔빛초', '한울초', '새잎중'];
var ALLERGY = ['없음', '땅콩', '달걀', '갑각류', '우유', '없음', '복숭아', '없음'];
var MEDICINE = ['없음', '없음', '천식 흡입기', '없음', '항히스타민제', '없음'];
var HOME = ['한부모 가정', '조부모와 생활', '기초생활 수급', '맞벌이', '차상위', '다자녀'];
var TALK = ['학교에서 친구와 다툼이 있었음', '숙제를 자주 빠뜨림. 집에서 봐 줄 사람이 없음', '최근 말수가 줄어 지켜보기로 함',
  '보호자 면담 요청. 저녁 돌봄 필요', '방학 중 점심 지원 필요'];

function person_(i) { return FAMILY[i % FAMILY.length] + GIVEN[(i * 7 + 3) % GIVEN.length]; }
function two_(n) { return (n < 10 ? '0' : '') + n; }
function four_(n) { return ('0000' + n).slice(-4); }
function phone_(i) { return '010-0000-' + four_(1000 + i * 37 % 9000); }
function birth_(i, from) { return (from + i % 6) + '-' + two_(1 + i * 5 % 12) + '-' + two_(1 + i * 11 % 28); }
function account_(i) { return '110-' + ('000' + (200 + i * 13 % 700)).slice(-3) + '-' + ('000000' + (100000 + i * 7919 % 800000)).slice(-6); }

/** 모양은 주민등록번호지만 검증 번호가 틀린 번호. 실제 번호와 겹치지 않게 합니다. */
function fakeRrn_(i) {
  var front = two_(70 + i * 3 % 30) + two_(1 + i * 5 % 12) + two_(1 + i * 11 % 28);
  var back = String(1 + i % 2) + ('00000' + (10000 + i * 4321 % 80000)).slice(-5);
  var digits = (front + back).split('').map(Number);
  var weights = [2, 3, 4, 5, 6, 7, 8, 9, 2, 3, 4, 5];
  var sum = digits.reduce(function (a, d, k) { return a + d * weights[k]; }, 0);
  var right = (11 - (sum % 11)) % 10;
  return front + '-' + back + ((right + 1) % 10);
}

function rows_(n, make) {
  var out = [];
  for (var i = 0; i < n; i++) out.push(make(i));
  return out;
}

function buildPlan() {
  var sheet = function (folder, name, header, n, make, extra) {
    var tab = { title: (extra && extra.title) || '시트1', rows: (header ? [header] : []).concat(rows_(n, make)) };
    if (extra && extra.frozen) tab.frozen = extra.frozen;
    return { folder: folder, name: name, tabs: [tab].concat((extra && extra.more) || []) };
  };
  var files = [
    sheet('아동 관리', '2026 이용 아동 명단', ['이름', '생년월일', '학교', '보호자 연락처', '주소'], 58, function (i) {
      return [person_(i), birth_(i, 2013), SCHOOLS[i % 4] + ' ' + (1 + i % 6) + '학년', phone_(i), '푸른시 솔빛로 ' + (10 + i * 3) + ', ' + (101 + i % 9) + '동'];
    }, { frozen: 1 }),
    sheet('아동 관리', '건강·알레르기 조사', ['이름', '알레르기', '복용 약', '보호자 연락처'], 58, function (i) {
      return [person_(i), ALLERGY[i % ALLERGY.length], MEDICINE[i % MEDICINE.length], phone_(i)];
    }),
    sheet('아동 관리', '상담 기록', ['날짜', '아동', '상담 내용', '가정 형편', '담당'], 40, function (i) {
      return ['2026-' + two_(3 + i % 9) + '-' + two_(1 + i * 3 % 28), person_(i * 2), TALK[i % TALK.length], HOME[i % HOME.length], person_(90 + i % 3)];
    }),
    sheet('아동 관리', '비상 연락망', ['아동', '보호자', '연락처', '관계'], 58, function (i) {
      return [person_(i), person_(i + 20), phone_(i), ['어머니', '아버지', '할머니', '이모'][i % 4]];
    }),
    sheet('운영', '후원금 입금 내역', ['입금일', '후원자', '금액', '비고'], 120, function (i) {
      return ['2026-' + two_(1 + i % 11) + '-' + two_(1 + i * 7 % 28), person_(i + 40), String(10000 * (1 + i % 5)), account_(i)];
    }),
    sheet('운영', '근로계약 메모', ['이름', '메모'], 6, function (i) { return [person_(90 + i), fakeRrn_(i)]; }),
    sheet('운영', '급식 발주', ['날짜', '품목', '수량', '단가'], 90, function (i) {
      return ['2026-' + two_(1 + i % 11) + '-' + two_(1 + i * 5 % 28), ['쌀', '달걀', '우유', '사과', '두부'][i % 5], String(5 + i % 20), String(1200 + 300 * (i % 7))];
    }),
    sheet('운영', '프로그램 시간표', ['요일', '시간', '프로그램 이름', '장소'], 15, function (i) {
      return [['월', '화', '수', '목', '금'][i % 5], (14 + i % 4) + ':00', ['독서', '미술', '체육', '코딩', '요리'][i % 5], ['큰방', '작은방', '마당'][i % 3]];
    }),
    // 1년 넘게 방치된 폴더. 업체와 링크에 열려 있습니다.
    sheet('2025 여름 캠프', '캠프 참가자 명단', ['이름', '연락처', '보호자 이메일'], 34, function (i) {
      return [person_(i), phone_(i + 5), 'parent' + i + '@example.com'];
    }),
    // 열 이름은 "식별번호"인데 값은 주민등록번호
    sheet('2025 여름 캠프', '여행자 보험 가입 명단', ['이름', '식별번호', '가입 여부'], 34, function (i) {
      return [person_(i), fakeRrn_(i + 10), i % 9 ? '가입' : '미가입'];
    }),
    { folder: '2025 여름 캠프', name: '버스 좌석 배정.csv',
      csv: '좌석,이름,연락처\r\n' + rows_(34, function (i) { return [(1 + i) + '번', person_(i), phone_(i + 5)].join(','); }).join('\r\n') + '\r\n' },
    // 설문 응답 모양: 머리글 행을 고정해 둔 시트
    sheet('봉사자', '겨울방학 봉사자 신청 (응답)', ['타임스탬프', '이름', '연락처', '이메일', '지원 동기'], 22, function (i) {
      return ['2026. 11. ' + (3 + i) + ' 오후 2:' + two_(10 + i) + ':05', person_(i + 60), phone_(i + 60), 'volunteer' + i + '@example.com', '아이들과 시간을 보내고 싶습니다'];
    }, { title: '설문지 응답 시트1', frozen: 1 }),
    // 확인용 표시가 든 시트. 열 이름은 "메모"인데 값은 전화번호
    sheet('봉사자', '프로그램 참가 메모', ['이름', '메모'], 8, function (i) {
      return [DEMO_MARK + '-' + (i + 1), i === 0 ? DEMO_MARK_PHONE : phone_(i + 80)];
    }),
    // 머리글 없이 첫 줄부터 데이터인 시트
    sheet('봉사자', '임시 연락처', null, 12, function (i) { return [person_(i + 70), phone_(i + 70)]; }),
  ];
  return {
    folders: [{ name: '아동 관리' }, { name: '운영' }, { name: '2025 여름 캠프' }, { name: '봉사자' }],
    files: files,
    // link: 링크가 있으면 누구나. friend: FRIENDS 의 몇 번째 계정인지.
    sharing: [
      { target: '2025 여름 캠프', link: true, role: 'reader' },
      { target: '2025 여름 캠프', friend: 0, role: 'writer' },
      { target: '비상 연락망', link: true, role: 'reader' },
      { target: '겨울방학 봉사자 신청 (응답)', link: true, role: 'reader' },
      { target: '프로그램 시간표', link: true, role: 'reader' },
      { target: '근로계약 메모', friend: 0, role: 'writer' },
      { target: '후원금 입금 내역', friend: 1, role: 'reader' },
    ],
    changes: [
      { target: '건강·알레르기 조사', link: true, role: 'reader' },
      { target: '2026 이용 아동 명단', friend: 1, role: 'writer' },
      { target: '프로그램 시간표', remove: true },
    ],
  };
}

// 이 컴퓨터에서 시험할 때만 씁니다. Apps Script 에는 module 이 없어 무시됩니다.
if (typeof module !== 'undefined') {
  module.exports = { buildPlan: buildPlan, fakeRrn_: fakeRrn_, rectangle_: rectangle_,
    DEMO_ROOT: DEMO_ROOT, DEMO_MARK: DEMO_MARK, DEMO_MARK_PHONE: DEMO_MARK_PHONE };
}
