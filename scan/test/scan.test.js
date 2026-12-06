// 스캔 스크립트를 가짜 드라이브로 시험합니다. 실행: node --test scan/test/*.test.js
const test = require('node:test');
const assert = require('node:assert/strict');
const scan = require('../riscope-scan.js');
const { fakeDrive, fakeClock } = require('./fake-drive.js');
const sample = require('./sample-drive.js');

const L = scan.RISCOPE_LIMITS;
const drive = (opt = {}) => fakeDrive({ me: sample.me, name: '김하늘', files: sample.files(), pageSize: 3, ...opt });
const run = (d = drive(), limits = L) => scan.runScan(d, fakeClock(), limits).result;
const byId = (r) => Object.fromEntries(r.files.map((f) => [f.id, f]));

test('목록을 끝까지 읽고 바로가기는 뺀다', () => {
  const d = drive();
  const r = run(d);
  assert.deepEqual(r.files.map((f) => f.id), ['folder1', 's1', 'sd1', 's2', 'c1', 'e1', 'p1']);
  assert.equal(d.calls.filter((c) => /\/drive\/v3\/files\?pageSize/.test(c.url)).length, 3);
  assert.equal(r.complete, true);
  assert.equal(r.version, 2);
  assert.deepEqual(r.scanner, { email: 'lead@festa.example.org', name: '김하늘', domain: 'festa.example.org' });
});

test('공유 정보를 정리한다: 이메일 소문자, 이름, 만료일, 지워진 공유 제외', () => {
  const f = byId(run());
  assert.deepEqual(f.s1.permissions[0], { id: 'u-lead', type: 'user', role: 'owner', email: 'lead@festa.example.org', name: '김하늘' });
  assert.deepEqual(f.s1.permissions[1], { id: 'anyoneWithLink', type: 'anyone', role: 'reader', discoverable: false });
  assert.equal(f.s1.permissions[3].expires, '2026-12-31T00:00:00Z');
  // 공유 드라이브 파일은 따로 물어서 채운다
  assert.deepEqual(f.sd1.permissions, [{ id: 'g-staff', type: 'group', role: 'writer', email: 'staff@festa.example.org' }]);
  // 공유할 수 없는 파일은 공유 목록이 비어도 "공유 없음"이 아니다
  assert.equal(f.s2.sharingVisible, false);
  assert.equal(f.c1.sharingVisible, true);
});

test('폴더에서 내려온 권한에는 그 폴더를 적는다', () => {
  const f = byId(run());
  const from = (file, id) => file.permissions.find((p) => p.id === id).from;
  assert.deepEqual(from(f.s1, 'u-vendor'), { id: 'folder1', name: '2026 봄축제' });
  assert.deepEqual(from(f.p1, 'u-vendor'), { id: 'folder1', name: '2026 봄축제' });
  assert.equal(from(f.s1, 'anyoneWithLink'), undefined); // 이 파일에만 건 링크 공유
  assert.equal(from(f.s1, 'u-lead'), undefined); // 소유자는 따지지 않는다
});

test('여러 겹의 폴더에서는 가장 위 폴더를 적는다', () => {
  const p = (id) => [{ id, type: 'user', role: 'reader' }];
  const files = [
    { id: 'top', name: '맨 위', parent: null, permissions: p('u') },
    { id: 'mid', name: '가운데', parent: 'top', permissions: p('u') },
    { id: 'leaf', name: '파일', parent: 'mid', permissions: p('u') },
    { id: 'own', name: '따로 준 파일', parent: 'mid', permissions: [{ id: 'u', type: 'user', role: 'writer' }] },
  ];
  scan.markInherited(files);
  assert.deepEqual(files[2].permissions[0].from, { id: 'top', name: '맨 위' });
  assert.equal(files[3].permissions[0].from, undefined); // 폴더보다 높은 권한은 직접 준 것
});

test('시트는 탭마다 열 이름과 행 수만 남기고 값은 남기지 않는다', () => {
  const r = run();
  const [answers, memo] = byId(r).s1.tables;
  assert.deepEqual(answers.columns, ['타임스탬프', '이름', '연락처', '보호자 메일', '비고']);
  assert.equal(answers.records, 41); // 표본 밖의 행까지 앞 세 열로 센다
  // 앞 세 열이 비어 있어도 표본에 보이는 행은 센다. 머리글 없이 값만 있는 열에는 "열 D" 같은 이름을 붙인다
  assert.deepEqual([memo.title, memo.columns, memo.records, memo.hidden], ["정산'메모", ['항목', '금액', '열 D'], 1, true]);
  const text = JSON.stringify(r);
  for (const secret of ['010-1234', '참가자3', 'guardian', '1234567']) {
    assert.ok(!text.includes(secret), `셀 값 "${secret}" 이 결과에 들어가면 안 된다`);
  }
});

test('열 이름과 상관없이 값의 모양으로 개인정보를 찾는다', () => {
  const [answers] = byId(run()).s1.tables;
  assert.deepEqual(answers.patterns, [
    { column: '연락처', type: 'phone', hits: 20, of: 20 },
    { column: '보호자 메일', type: 'email', hits: 20, of: 20 },
    { column: '비고', type: 'rrn', hits: 10, of: 10 }, // 이름은 "비고"인데 값은 주민등록번호
  ]);
});

test('값의 모양 판별', () => {
  const kind = scan.valueKind;
  assert.equal(kind('900101-1234567'), 'rrn');
  assert.equal(kind('주민 9001011234567'), 'rrn');
  assert.equal(kind('901301-1234567'), null); // 13월은 없다
  assert.equal(kind('010-1234-5678'), 'phone');
  assert.equal(kind('01012345678'), 'phone');
  assert.equal(kind('031-123-4567'), 'phone');
  assert.equal(kind('a.b@school.ac.kr'), 'email');
  assert.equal(kind('110-123-456789'), 'account');
  assert.equal(kind('2026-12-06'), null); // 날짜
  assert.equal(kind('2026001'), null); // 학번
  assert.equal(kind('12,000원'), null);
});

test('드문드문 맞는 값은 적지 않는다', () => {
  const cols = [{ name: '메모', index: 0 }];
  const rows = (hits, of) => Array.from({ length: of }, (_, i) => [i < hits ? '010-1111-2222' : '없음']);
  assert.deepEqual(scan.detectPatterns(cols, rows(1, 10)), []);
  assert.deepEqual(scan.detectPatterns(cols, rows(2, 10)), []); // 30% 미만
  assert.deepEqual(scan.detectPatterns(cols, rows(3, 10)), [{ column: '메모', type: 'phone', hits: 3, of: 10 }]);
});

test('작은따옴표가 든 탭 이름을 범위 문법에 맞게 감싸고, 앞쪽 행과 앞 세 열만 달라고 한다', () => {
  const d = drive();
  run(d);
  const u = new URL(d.calls.find((c) => /s1\/values:batchGet/.test(c.url)).url);
  assert.deepEqual(u.searchParams.getAll('ranges'), ["'응답'!1:26", "'응답'!A:C", "'정산''메모'!1:26", "'정산''메모'!A:C"]);
});

test('CSV 는 앞부분만 받아 열 이름과 행 수를 읽는다', () => {
  const d = drive();
  const f = byId(run(d));
  assert.deepEqual(f.c1.tables, [{ columns: ['이름, 성', '학번', '메모 "비밀"'], records: 2, title: '명단.csv' }]);
  assert.equal(d.calls.find((c) => /c1\?alt=media/.test(c.url)).headers.Range, 'bytes=0-16383');
});

test('긴 CSV 는 파일 크기로 행 수를 어림한다', () => {
  const line = (i) => `학생${String(i).padStart(4, '0')},010-2222-${String(1000 + (i % 9000))}\n`;
  const csv = '이름,연락처\n' + Array.from({ length: 5000 }, (_, i) => line(i)).join('');
  const t = scan.summarizeCsv(csv.slice(0, 4000), Buffer.byteLength(csv), { ...L, csvBytes: Buffer.byteLength(csv.slice(0, 4000)) });
  assert.equal(t.approx, true);
  assert.ok(Math.abs(t.records - 5000) < 100, `어림한 행 수 ${t.records}`);
  assert.deepEqual(t.patterns, [{ column: '연락처', type: 'phone', hits: 20, of: 20 }]);
});

test('읽지 못한 파일은 이유를 남긴다', () => {
  const f = byId(run());
  assert.equal(f.s2.tables, null);
  assert.equal(f.s2.tablesNote, 'error');
  assert.equal(f.e1.tablesNote, 'unsupported');
  assert.equal(f.p1.kind, 'media');
});

test('구글이 잠시 뒤 다시 하라고 하면 간격을 늘려 다시 보낸다', () => {
  const d = drive();
  d.fail(/spreadsheets\/s1\?/, { code: 429, text: 'slow down' }, 2);
  d.fail(/\/about/, { code: 403, text: '{"error":{"errors":[{"reason":"userRateLimitExceeded"}]}}' }, 1);
  const clock = fakeClock();
  const r = scan.runScan(d, clock, L).result;
  assert.equal(byId(r).s1.tables.length, 2);
  assert.deepEqual(clock.slept, [500, 500, 1000]);
});

test('계속 실패하면 그 파일만 읽지 못한 것으로 남긴다', () => {
  const d = drive();
  d.fail(/spreadsheets\/s1\?/, { code: 500, text: 'oops' }, 99);
  const f = byId(run(d));
  assert.equal(f.s1.tablesNote, 'error');
  assert.equal(f.c1.tables.length, 1);
});

test('권한이 거부되면 이유가 담긴 오류를 낸다', () => {
  const d = drive();
  d.fail(/\/about/, { code: 403, text: 'denied' }, 9);
  assert.throws(() => run(d), /권한을 허용했는지/);
});

test('시간이 모자라면 멈췄다가 이어 읽고, 한 번에 읽은 것과 같은 결과를 낸다', () => {
  const whole = run();
  const d = drive();
  const limits = { ...L, timeBudgetMs: 1000, batch: 1 };
  let state = null;
  let out;
  let runs = 0;
  do {
    out = scan.runScan(d, fakeClock(400), limits, state && JSON.parse(JSON.stringify(state)));
    state = out.state;
    assert.ok(++runs < 30, '끝나지 않는다');
  } while (!out.done);
  assert.ok(runs >= 3, `여러 번에 나눠 읽어야 한다 (${runs}번)`);
  const strip = (r) => ({ ...r, runs: 0, scannedAt: '', startedAt: '' });
  assert.deepEqual(strip(out.result), strip(whole));
  assert.equal(out.result.runs, runs);
});

test('이어 읽기 표가 만료되면 목록만 처음부터 다시 읽는다', () => {
  const paused = scan.runScan(drive(), fakeClock(600), { ...L, timeBudgetMs: 1000 });
  assert.equal(paused.done, false);
  assert.equal(paused.state.phase, 'list');
  assert.ok(paused.state.pageToken);
  const d2 = drive({ expiredTokens: new Set([paused.state.pageToken]) });
  const r = scan.runScan(d2, fakeClock(), L, paused.state).result;
  assert.deepEqual(r.files.map((f) => f.id), ['folder1', 's1', 'sd1', 's2', 'c1', 'e1', 'p1']);
});

test('파일 수 상한을 넘으면 거기서 멈추고 일부만 읽었다고 적는다', () => {
  const r = run(drive(), { ...L, maxFiles: 2 });
  assert.equal(r.files.length, 2);
  assert.equal(r.complete, false);
  assert.match(r.notes[0], /2개를 넘어/);
});

test('개인 gmail 계정이면 조직 도메인이 없다', () => {
  assert.equal(run(drive({ me: 'me@gmail.com' })).scanner.domain, null);
});

test('scanOnce: 다 못 읽으면 진행 파일을 남기고, 다음 실행이 이어 읽어 결과를 저장한 뒤 진행 파일을 지운다', () => {
  const d = drive();
  const limits = { ...L, timeBudgetMs: 1000, batch: 1 };
  const first = scan.scanOnce(d, fakeClock(400), limits);
  assert.equal(first.done, false);
  assert.match(first.message, /다시 실행하면 이어서/);
  assert.deepEqual(d.saved.map((s) => s.name), [scan.PROGRESS_NAME]);
  assert.ok(/^[\x00-\x7f]*$/.test(d.saved[0].body), '본문은 ASCII 여야 한다');

  let out = first;
  for (let i = 0; !out.done; i++) {
    assert.ok(i < 30, '끝나지 않는다');
    out = scan.scanOnce(d, fakeClock(400), limits);
  }
  assert.match(out.saved.name, /^riscope-scan-20261206-\d{4}\.json$/);
  assert.equal(d.saved.find((s) => s.name === scan.PROGRESS_NAME).trashed, true);
  // 올린 본문을 다시 읽으면 결과와 같다
  assert.deepEqual(JSON.parse(d.saved.find((s) => s.name === out.saved.name).body), out.result);
  // 스크립트가 만든 파일은 스캔 목록에 넣지 않는다
  assert.ok(!out.result.files.some((f) => /riscope-scan/.test(f.name)));
  assert.equal(out.result.since, null);
});

test('scanOnce: 하루 넘게 묵은 진행 파일은 버리고 처음부터 읽는다', () => {
  const d = drive();
  scan.scanOnce(d, fakeClock(400), { ...L, timeBudgetMs: 1000, batch: 1 });
  const later = fakeClock(0, Date.UTC(2026, 11, 8, 6, 0, 0));
  const out = scan.scanOnce(d, later, L);
  assert.equal(out.done, true);
  assert.equal(out.result.runs, 1);
});

test('지난 스캔과 비교해 새로 생긴 공유와 없어진 공유를 적는다', () => {
  const d = drive();
  scan.scanOnce(d, fakeClock(), L);
  // 그 뒤로: 포스터에 링크 공유가 생기고, 외주 업체가 응답 시트에서 빠지고, 새 파일이 공유된 채로 생겼다
  const files = d.files;
  files.find((f) => f.id === 'p1').permissions.push(sample.link);
  const s1 = files.find((f) => f.id === 's1');
  s1.permissions = s1.permissions.filter((p) => p.id !== 'u-vendor');
  files.find((f) => f.id === 'c1').permissions.push({ ...sample.vendor, role: 'reader' });
  files.push({ id: 'n1', name: '새 명단', mimeType: 'application/vnd.google-apps.document', permissions: [sample.owner, sample.link] });

  const out = scan.scanOnce(d, fakeClock(0, Date.UTC(2026, 11, 7, 6, 0, 0)), L);
  const since = out.result.since;
  assert.equal(since.scannedAt, '2026-12-06T06:00:00.000Z');
  assert.deepEqual(since.opened, [
    { id: 'c1', name: '명단.csv', type: 'user', who: 'editor@vendor.example.com', role: 'reader' },
    { id: 'p1', name: '포스터.png', type: 'anyone', who: null, role: 'reader' },
    { id: 'n1', name: '새 명단', type: 'anyone', who: null, role: 'reader', newFile: true },
  ]);
  assert.deepEqual(since.closed, [
    { id: 's1', name: '참가 신청 응답', type: 'user', who: 'editor@vendor.example.com', role: 'writer' },
  ]);
  assert.deepEqual([since.openedTotal, since.closedTotal, since.newFiles, since.goneFiles], [3, 1, 1, 0]);
  assert.match(out.message, /새로 생긴 공유 3건, 없어진 공유 1건/);
});

test('같은 대상의 권한이 보기에서 편집으로 바뀌면 새로 생긴 공유로 적는다', () => {
  const file = (role) => ({ files: [{ id: 'a', name: 'a', permissions: [{ type: 'user', email: 'x@y.z', role }] }] });
  const since = scan.diffScans({ ...file('reader'), scannedAt: 't' }, file('writer'));
  assert.deepEqual(since.opened, [{ id: 'a', name: 'a', type: 'user', who: 'x@y.z', role: 'writer', was: 'reader' }]);
});

// ---- 어느 행이 머리글인가 ----
// 열 이름은 결과 파일에 글자 그대로 남으므로, 머리글이 아닌 행을 머리글로 읽으면 셀 값이 샙니다.

test('머리글 없이 첫 줄부터 데이터인 표는 열 이름을 읽지 않고, 첫 줄도 데이터로 센다', () => {
  const rows = [
    ['서지우', '010-1234-5678', '가천초 3학년'],
    ['한도윤', '010-2222-3333', '성남초 5학년'],
    ['오하람', '010-4444-5555', '가천초 1학년'],
  ];
  const t = scan.summarizeTab(rows, rows, L);
  assert.deepEqual(t.columns, ['열 A', '열 B', '열 C']);
  assert.equal(t.headerless, true);
  assert.equal(t.records, 3);
  assert.deepEqual(t.patterns, [{ column: '열 B', type: 'phone', hits: 3, of: 3 }]);
  const text = JSON.stringify(t);
  for (const secret of ['서지우', '1234', '가천초']) assert.ok(!text.includes(secret), `"${secret}" 이 남으면 안 된다`);
});

test('설문 응답처럼 첫 칸이 날짜인 줄도 데이터로 본다', () => {
  const rows = [['2026. 11. 3 오후 2:11:05', '서지우', '참석'], ['2026. 11. 4 오전 9:02:41', '한도윤', '불참']];
  const t = scan.summarizeTab(rows, rows, L);
  assert.deepEqual([t.columns, t.headerless, t.records], [['열 A', '열 B', '열 C'], true, 2]);
});

test('맨 위의 표 제목 줄은 건너뛰고 그 아래 줄을 머리글로 읽는다', () => {
  const rows = [['2026 이용 아동 명단'], [], ['이름', '보호자 연락처'], ['서지우', '010-1234-5678'], ['한도윤', '010-2222-3333']];
  const t = scan.summarizeTab(rows, rows, L);
  assert.deepEqual(t.columns, ['이름', '보호자 연락처']);
  assert.equal(t.records, 2);
  assert.equal(t.headerless, undefined);
  // 칸이 하나뿐인 표는 그 칸이 머리글이다
  assert.deepEqual(scan.summarizeTab([['이름'], ['서지우']], [['이름'], ['서지우']], L).columns, ['이름']);
});

test('고정해 둔 행이 있으면 그 마지막 행이 머리글이다', () => {
  const rows = [['수정하지 마세요', '담당 윤가람'], ['이름', '연락처'], ['서지우', '010-1234-5678']];
  const t = scan.summarizeTab(rows, rows, L, 2);
  assert.deepEqual([t.columns, t.records], [['이름', '연락처'], 1]);
  // 고정한 행이라도 값으로 보이는 칸의 글자는 남기지 않는다
  const odd = scan.summarizeTab([['이름', '010-9999-0000'], ['서지우', '010-1234-5678']], [], L, 1);
  assert.deepEqual(odd.columns, ['이름', '열 B']);
});

test('고정한 행 수를 구글에 묻고 그대로 쓴다', () => {
  const files = sample.files();
  const s1 = files.find((f) => f.id === 's1');
  s1.tabs = [{ title: '명단', frozen: 2, rows: [['2026 봄축제 스태프'], ['이름', '연락처'], ['서지우', '010-1234-5678']] }];
  const d = drive({ files });
  const r = run(d);
  assert.ok(d.calls.some((c) => /s1\?fields=/.test(c.url) && decodeURIComponent(c.url).includes('gridProperties(frozenRowCount)')));
  assert.deepEqual(byId(r).s1.tables[0].columns, ['이름', '연락처']);
});

test('열 이름은 줄바꿈을 지우고 80자에서 자른다', () => {
  const long = '개인정보 수집 및 이용에\n동의하십니까? ' + '가'.repeat(100);
  const t = scan.summarizeTab([[long, '이름'], ['예', '서지우']], [], L);
  assert.equal(t.columns[0].length, 80);
  assert.ok(!t.columns[0].includes('\n'));
});

test('CSV 도 머리글이 없으면 열 이름을 읽지 않는다', () => {
  const t = scan.summarizeCsv('서지우,jiwoo@example.com\n한도윤,doyun@example.com\n', 0, L);
  assert.deepEqual([t.columns, t.headerless, t.records], [['열 A', '열 B'], true, 2]);
  assert.ok(!JSON.stringify(t).includes('jiwoo'));
});

// ---- 실제 구글에서만 만나는 한도 ----

const { SHEET } = require('./fake-drive.js');
const START = Date.UTC(2026, 11, 6, 6, 0, 0);

/** 시트 읽기를 1분에 [perMinute] 번만 받아 주는 구글. 요청 한 묶음에 0.8초가 걸립니다. */
function throttledDrive(files, perMinute = 60) {
  const d = fakeDrive({ me: 'me@org.example', files });
  let t = START;
  let minute = -1;
  let used = 0;
  const clock = { now: () => t, sleep: (ms) => { t += ms; } };
  const http = {
    refused: 0,
    all(requests) {
      t += 800;
      return requests.map((r) => {
        if (/sheets\.googleapis\.com/.test(r.url)) {
          if (Math.floor(t / 60000) !== minute) { minute = Math.floor(t / 60000); used = 0; }
          if (++used > perMinute) { http.refused++; return { code: 429, text: '{"error":{"status":"RESOURCE_EXHAUSTED"}}' }; }
        }
        return d.all([r])[0];
      });
    },
  };
  return { d, http, clock, elapsed: () => t - START };
}

const manySheets = (n) => Array.from({ length: n }, (_, i) => ({ id: 's' + i, name: '명단' + i, mimeType: SHEET,
  modified: `2026-12-0${1 + (i % 5)}T00:00:00Z`,
  tabs: [{ title: '시트1', rows: [['이름', '연락처'], ['가', '010-1234-5678'], ['나', '010-1234-5679']] }] }));

test('시트 읽기 한도(1분에 60번)에 걸려도 읽지 못한 파일로 적지 않고, 쉬어 가며 끝까지 읽는다', () => {
  const g = throttledDrive(manySheets(100));
  let out;
  let runs = 0;
  do {
    out = scan.scanOnce(g.http, g.clock, L);
    runs++;
    assert.ok(runs < 10, '끝나지 않는다');
  } while (!out.done);
  const files = out.result.files;
  assert.equal(files.filter((f) => f.tables && f.tables.length === 1).length, 100);
  assert.equal(files.filter((f) => f.tablesNote === 'error').length, 0);
  assert.equal(out.result.complete, true);
  // 속도를 맞춰 보내므로 거절당하는 요청이 거의 없다
  assert.ok(g.http.refused <= 20, `거절당한 요청 ${g.http.refused}개`);
  assert.ok(!JSON.stringify(out.result).includes('_held'));
});

test('한도에 걸린 채 시간이 다 되면 멈추고, 다음 실행이 이어 읽는다', () => {
  const g = throttledDrive(manySheets(40), 10);
  const first = scan.scanOnce(g.http, g.clock, { ...L, timeBudgetMs: 60 * 1000 });
  assert.equal(first.done, false);
  assert.match(first.message, /천천히 읽고 있습니다/);
  let out = first;
  for (let i = 0; i < 40 && !out.done; i++) out = scan.scanOnce(g.http, g.clock, { ...L, timeBudgetMs: 60 * 1000 });
  assert.equal(out.done, true);
  assert.equal(out.result.files.filter((f) => f.tables && f.tables.length === 1).length, 40);
});

test('아무리 기다려도 한도가 풀리지 않으면 그 파일을 읽지 못했다고 적고 일부만 읽었다고 알린다', () => {
  const d = fakeDrive({ me: 'me@org.example', files: manySheets(2) });
  d.fail(/spreadsheets\/s0\?/, { code: 429, text: 'quota' }, 100000);
  let out;
  for (let i = 0; i < 20; i++) { out = scan.scanOnce(d, fakeClock(), L); if (out.done) break; }
  assert.equal(out.done, true);
  const f = byId(out.result);
  assert.equal(f.s0.tablesNote, 'error');
  assert.equal(f.s1.tables.length, 1);
  assert.equal(out.result.complete, false);
  assert.match(out.result.notes.join(' '), /요청 한도/);
});

test('한글 탭 이름이 많아도 요청 주소가 2KB 를 넘지 않게 나눠 보낸다', () => {
  const tabs = Array.from({ length: 20 }, (_, i) => ({ title: `${i + 1}주차 참가자 명단`,
    rows: [['이름', '연락처'], ['가' + i, '010-1234-5678']] }));
  const long = { title: '가'.repeat(100), rows: [['이름'], ['나']] }; // 탭 이름은 100자까지 됩니다
  const d = fakeDrive({ me: 'me@org.example', files: [
    { id: 'a1', name: '출석부', mimeType: SHEET, tabs },
    { id: 'a2', name: '긴 탭', mimeType: SHEET, tabs: [long] },
  ] });
  const r = scan.runScan(d, fakeClock(), L).result;
  const longest = Math.max(...d.calls.map((c) => c.url.length));
  assert.ok(longest <= 2000, `가장 긴 주소 ${longest}자`);
  assert.deepEqual(byId(r).a1.tables.map((t) => t.title), tabs.map((t) => t.title));
  assert.deepEqual(byId(r).a1.tables.map((t) => t.records), tabs.map(() => 1));
  assert.deepEqual(byId(r).a1.tables[19].columns, ['이름', '연락처']);
  assert.equal(byId(r).a2.tables[0].records, 1);
  assert.ok(d.calls.filter((c) => /a1\/values:batchGet/.test(c.url)).length > 1);
});

test('나눠 보낸 요청 가운데 하나라도 실패하면 그 파일은 읽지 못한 것으로 남긴다', () => {
  const tabs = Array.from({ length: 20 }, (_, i) => ({ title: `${i + 1}주차 참가자 명단`, rows: [['이름'], ['가']] }));
  const d = fakeDrive({ me: 'me@org.example', files: [{ id: 'a1', name: '출석부', mimeType: SHEET, tabs }] });
  d.fail(/a1\/values:batchGet.*20/, { code: 404, text: 'gone' }, 1);
  const f = byId(scan.runScan(d, fakeClock(), L).result).a1;
  assert.equal(f.tables, null);
  assert.equal(f.tablesNote, 'error');
});

test('머리글 칸이 빈 열도 값의 모양을 본다', () => {
  const people = (n, row) => Array.from({ length: n }, (_, i) => row(i));
  const plain = [['이름', '학교', ''], ...people(10, (i) => ['사람' + i, '푸른초', '010-1234-56' + (10 + i)])];
  const t = scan.summarizeTab(plain, plain.map((r) => r.slice(0, 3)), L, 0);
  assert.deepEqual(t.columns, ['이름', '학교', '열 C']);
  assert.deepEqual(t.patterns, [{ column: '열 C', type: 'phone', hits: 10, of: 10 }]);

  // 머리글을 두 줄로 쓰고 윗줄을 합친 표: 윗줄이 머리글로 읽히고 아랫줄은 데이터가 된다
  const merged = [['인적사항', '', '', '보호자', ''], ['이름', '생년월일', '연락처', '이름', '연락처'],
    ...people(10, (i) => ['사람' + i, '2015-03-0' + ((i % 9) + 1), '010-1234-56' + (10 + i), '보호' + i, '010-9999-00' + (10 + i)])];
  const m = scan.summarizeTab(merged, merged.map((r) => r.slice(0, 3)), L, 0);
  assert.deepEqual(m.columns, ['인적사항', '열 B', '열 C', '보호자', '열 E']);
  assert.deepEqual(m.patterns.filter((p) => p.type === 'phone').map((p) => p.column), ['열 C', '열 E']);
  assert.ok(!JSON.stringify(m).includes('생년월일'), '둘째 줄의 글자는 남기지 않는다');
});

test('공유 드라이브 파일의 공유를 묻지 못했으면 공유 현황을 모른다고 적는다', () => {
  const d = fakeDrive({ me: 'me@org.example', files: [{ id: 'd1', name: '공유 드라이브 명단', mimeType: SHEET, driveId: 'D',
    tabs: [{ title: 't', rows: [['이름'], ['가']] }] }] });
  d.fail(/\/permissions\?/, { code: 404, text: 'nope' }, 10);
  const f = scan.runScan(d, fakeClock(), L).result.files[0];
  assert.equal(f.sharingVisible, false);
  assert.deepEqual(f.permissions, []);
});

test('D열에서 시작하는 표는 그 열로 행 수를 다시 센다', () => {
  const rows = [['', '', '', '이름', '연락처'], ...Array.from({ length: 500 }, (_, i) => ['', '', '', '사람' + i, '010-1234-' + (1000 + i)])];
  const files = () => [{ id: 'a1', name: '명단', mimeType: SHEET, tabs: [{ title: '시트1', rows }] }];
  const d = fakeDrive({ me: 'me@org.example', files: files() });
  const t = scan.runScan(d, fakeClock(), L).result.files[0].tables[0];
  assert.deepEqual([t.columns, t.records, t.approx], [['이름', '연락처'], 500, undefined]);
  const again = new URL(d.calls.filter((c) => /values:batchGet/.test(c.url))[1].url);
  assert.deepEqual(again.searchParams.getAll('ranges'), ["'시트1'!D:F"]);

  // 다시 세지 못하면 앞쪽에서 센 수를 어림으로 남긴다
  const broken = fakeDrive({ me: 'me@org.example', files: files() });
  broken.fail(/D%3AF/, { code: 500, text: 'oops' }, 99);
  const u = scan.runScan(broken, fakeClock(), L).result.files[0].tables[0];
  assert.deepEqual([u.records, u.approx], [20, true]);
});

test('차트만 있는 탭은 건너뛴다', () => {
  const d = fakeDrive({ me: 'me@org.example', files: [{ id: 'a1', name: '통계', mimeType: SHEET, tabs: [
    { title: '명단', rows: [['이름'], ['가'], ['나']] }, { title: '차트1', chart: true, rows: [] }] }] });
  const f = scan.runScan(d, fakeClock(), L).result.files[0];
  assert.deepEqual(f.tables, [{ columns: ['이름'], records: 2, title: '명단' }]);
  assert.equal(f.tablesNote, null);
});

test('권한이 편집에서 보기로 줄어든 것은 새로 생긴 공유로 적지 않는다', () => {
  const file = (role) => ({ files: [{ id: 'a', name: 'a', permissions: [{ type: 'user', email: 'x@y.z', role }] }] });
  const since = scan.diffScans({ ...file('writer'), scannedAt: 't' }, file('reader'));
  assert.deepEqual([since.opened, since.openedTotal, since.closedTotal], [[], 0, 0]);
});

test('엑셀이 저장한 CSV(CP949)는 그 문자셋으로 다시 읽는다', () => {
  const d = fakeDrive({ me: 'me@org.example', files: [{ id: 'c9', name: '명단.csv', mimeType: 'text/csv', csv: 'x' }] });
  const http = { all: (requests) => d.all(requests).map((res, i) => (/c9\?alt=media/.test(requests[i].url)
    ? { code: 200, text: '����,��\n�,1\n',
      as: (charset) => { if (charset === 'MS949') throw new Error('모르는 문자셋'); return '이름,학번\n김,1\n'; } }
    : res)) };
  const t = scan.runScan(http, fakeClock(), L).result.files[0].tables[0];
  assert.deepEqual(t.columns, ['이름', '학번']);
});

test('UTF-8 CSV 는 끝 글자 하나가 잘려도 다른 문자셋으로 읽지 않는다', () => {
  const d = fakeDrive({ me: 'me@org.example', files: [{ id: 'c9', name: '명단.csv', mimeType: 'text/csv', csv: 'x' }] });
  const http = { all: (requests) => d.all(requests).map((res, i) => (/c9\?alt=media/.test(requests[i].url)
    ? { code: 200, text: '이름,학번\n김,1\n이�', as: () => { throw new Error('부르면 안 된다'); } }
    : res)) };
  assert.deepEqual(scan.runScan(http, fakeClock(), L).result.files[0].tables[0].columns, ['이름', '학번']);
});

test('주소가 없는 권한 둘을 하나로 합치지 않는다', () => {
  const now = { files: [{ id: 'a', name: 'a', permissions: [{ id: '1', type: 'user', role: 'reader' }, { id: '2', type: 'user', role: 'writer' }] }] };
  const since = scan.diffScans({ scannedAt: 't', files: [{ id: 'a', name: 'a', permissions: [] }] }, now);
  assert.equal(since.openedTotal, 2);
});
