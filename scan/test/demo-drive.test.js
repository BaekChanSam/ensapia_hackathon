// 시연용 드라이브 계획(scan/demo-drive/fill-drive.js)을 시험합니다.
// 구글에 파일을 만드는 부분은 여기서 시험하지 못합니다. 계획을 가짜 드라이브에 옮겨 스캔까지 돌려 봅니다.
const test = require('node:test');
const assert = require('node:assert/strict');
const scan = require('../riscope-scan.js');
const demo = require('../demo-drive/fill-drive.js');
const { checkScan } = require('../check-scan.js');
const { fakeDrive, fakeClock, SHEET, FOLDER } = require('./fake-drive.js');

const me = 'demo.pureunsup@gmail.com';
const friends = ['friend.one@gmail.com', 'friend.two@gmail.com'];

/** 계획대로 만들어진 드라이브를 가짜 드라이브의 파일 목록으로 옮깁니다. */
function asDrive(plan, { changed = false, withFriends = true } = {}) {
  const owner = { id: 'u-me', type: 'user', role: 'owner', emailAddress: me, displayName: '푸른숲 시연' };
  const files = [{ id: 'root', name: demo.DEMO_ROOT, mimeType: FOLDER, permissions: [owner] }];
  // 실제 드라이브의 id 는 영문과 숫자입니다.
  plan.folders.forEach((f, i) => files.push({ id: `folder${i}`, name: f.name, mimeType: FOLDER, parent: 'root', permissions: [owner] }));
  const byName = Object.fromEntries(files.map((f) => [f.name, f]));
  plan.files.forEach((f, i) => {
    files.push({ id: `file${i}`, name: f.name, parent: byName[f.folder].id, permissions: [owner], modified: '2026-12-06T03:00:00Z',
      ...(f.csv !== undefined ? { mimeType: 'text/csv', csv: f.csv } : { mimeType: SHEET, tabs: f.tabs }) });
  });
  for (const f of files) byName[f.name] = f;
  const perm = (s) => (s.link
    ? { id: 'anyoneWithLink', type: 'anyone', role: s.role, allowFileDiscovery: false }
    : { id: `u-friend${s.friend}`, type: 'user', role: s.role, emailAddress: friends[s.friend] });
  const apply = (s) => {
    const target = byName[s.target];
    const inside = files.filter((f) => f === target || f.parent === target.id);
    if (s.remove) { for (const f of inside) f.permissions = f.permissions.filter((p) => p.type !== 'anyone'); return; }
    if (!s.link && !withFriends) return;
    for (const f of inside) f.permissions = f.permissions.filter((p) => p.id !== perm(s).id).concat(perm(s));
  };
  plan.sharing.forEach(apply);
  if (changed) plan.changes.forEach(apply);
  return files;
}

const run = (files, saved = []) => {
  const d = fakeDrive({ me, name: '푸른숲 시연', files, saved });
  return scan.runScan(d, fakeClock(), scan.RISCOPE_LIMITS).result;
};
const table = (r, name) => r.files.find((f) => f.name === name).tables[0];

test('계획은 실행할 때마다 같다', () => {
  assert.deepEqual(demo.buildPlan(), demo.buildPlan());
  const plan = demo.buildPlan();
  assert.equal(plan.files.length, 14);
  const names = plan.folders.map((f) => f.name).concat(plan.files.map((f) => f.name));
  assert.equal(new Set(names).size, names.length, '이름이 겹치면 changeSharing 이 찾지 못한다');
  for (const s of plan.sharing.concat(plan.changes)) assert.ok(names.includes(s.target), s.target);
  for (const f of plan.files) assert.ok(plan.folders.some((x) => x.name === f.folder));
});

test('꾸며 낸 주민등록번호는 모양은 맞고 검증 번호는 틀리다', () => {
  for (let i = 0; i < 60; i++) {
    const rrn = demo.fakeRrn_(i);
    assert.equal(scan.valueKind(rrn), 'rrn', rrn);
    const d = rrn.replace('-', '').split('').map(Number);
    const sum = [2, 3, 4, 5, 6, 7, 8, 9, 2, 3, 4, 5].reduce((a, w, k) => a + w * d[k], 0);
    assert.notEqual((11 - (sum % 11)) % 10, d[12], `${rrn} 은 실제로 있을 수 있는 번호다`);
  }
});

test('전화번호는 쓰이지 않는 국번이고 메일은 example.com 이다', () => {
  const text = JSON.stringify(demo.buildPlan().files);
  for (const phone of text.match(/01\d-\d{3,4}-\d{4}/g)) assert.match(phone, /^010-0000-/);
  for (const mail of text.match(/[\w.]+@[\w.]+/g)) assert.match(mail, /@example\.com$/);
});

test('시트에 넣을 표는 네모로 맞춘다', () => {
  assert.deepEqual(demo.rectangle_([['a'], ['b', 2, 'c']]), [['a', '', ''], ['b', '2', 'c']]);
});

test('이 드라이브를 스캔하면 기대한 것이 읽히고, 셀 값은 결과에 남지 않는다', () => {
  const r = run(asDrive(demo.buildPlan()));
  assert.equal(r.files.length, 19); // 폴더 5, 파일 14
  assert.deepEqual(table(r, '2026 이용 아동 명단').columns, ['이름', '생년월일', '학교', '보호자 연락처', '주소']);
  assert.equal(table(r, '2026 이용 아동 명단').records, 58);
  // 열 이름으로는 알 수 없고 값의 모양으로만 찾는 것
  assert.deepEqual(table(r, '근로계약 메모').patterns, [{ column: '메모', type: 'rrn', hits: 6, of: 6 }]);
  assert.deepEqual(table(r, '여행자 보험 가입 명단').patterns, [{ column: '식별번호', type: 'rrn', hits: 20, of: 20 }]);
  assert.deepEqual(table(r, '후원금 입금 내역').patterns, [{ column: '비고', type: 'account', hits: 20, of: 20 }]);
  assert.deepEqual(table(r, '프로그램 참가 메모').patterns, [{ column: '메모', type: 'phone', hits: 8, of: 8 }]);
  // 머리글 없는 시트는 열 이름을 읽지 않는다
  assert.deepEqual([table(r, '임시 연락처').columns, table(r, '임시 연락처').headerless, table(r, '임시 연락처').records], [['열 A', '열 B'], true, 12]);
  assert.equal(table(r, '버스 좌석 배정.csv').records, 34);
  // 폴더에 건 공유가 안의 파일로 내려온다
  const camp = r.files.find((f) => f.name === '캠프 참가자 명단');
  assert.deepEqual(camp.permissions.find((p) => p.type === 'anyone').from, { id: 'folder2', name: '2025 여름 캠프' });
  assert.equal(camp.permissions.find((p) => p.email === friends[0]).role, 'writer');

  const c = checkScan(r, JSON.stringify(r), [demo.DEMO_MARK, demo.DEMO_MARK_PHONE.slice(4), '한부모', '천식', '솔빛로']);
  assert.deepEqual(c.problems, []);
});

test('changeSharing 뒤에 다시 스캔하면 달라진 공유가 잡힌다', () => {
  const plan = demo.buildPlan();
  const first = run(asDrive(plan));
  const second = scan.diffScans(first, run(asDrive(plan, { changed: true })));
  assert.deepEqual(second.opened.map((o) => [o.name, o.who, o.role]).sort(), [
    ['2026 이용 아동 명단', friends[1], 'writer'], ['건강·알레르기 조사', null, 'reader']]);
  assert.deepEqual(second.closed.map((o) => o.name), ['프로그램 시간표']);
});

test('FRIENDS 를 비워 두면 링크 공유만 생긴다', () => {
  const r = run(asDrive(demo.buildPlan(), { withFriends: false }));
  const shared = r.files.flatMap((f) => f.permissions).filter((p) => p.role !== 'owner');
  assert.ok(shared.length > 0 && shared.every((p) => p.type === 'anyone'));
});
