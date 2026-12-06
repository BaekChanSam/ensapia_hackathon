// 결과 파일 확인 명령(scan/check-scan.js)을 시험합니다. 실행: node --test scan/test/*.test.js
const test = require('node:test');
const assert = require('node:assert/strict');
const scan = require('../riscope-scan.js');
const { checkScan, reportText } = require('../check-scan.js');
const { fakeDrive, fakeClock } = require('./fake-drive.js');
const sample = require('./sample-drive.js');

const result = () => scan.runScan(fakeDrive({ me: sample.me, name: '김하늘', files: sample.files() }), fakeClock(), scan.RISCOPE_LIMITS).result;
const check = (r, phrases = []) => checkScan(r, JSON.stringify(r), phrases);

test('스캔 스크립트가 만든 결과는 통과한다', () => {
  const c = check(result(), ['참가자3', '010-1234']);
  assert.deepEqual(c.problems, []);
  assert.equal(c.ok, true);
  assert.ok(c.columnNames.includes('연락처'));
});

test('정해 두지 않은 칸이 하나라도 있으면 실패한다', () => {
  const r = result();
  r.files[1].tables[0].sampleRows = [['서지우', '010-1234-5678']];
  const c = check(r);
  assert.equal(c.ok, false);
  assert.match(c.problems.join('\n'), /정해 두지 않은 칸.*files\.tables\.sampleRows/);
});

test('열 이름 자리에 값이 들어가 있으면 실패하고 어느 파일인지 알려 준다', () => {
  const r = result();
  r.files[1].tables[0].columns[1] = '010-1234-5678';
  const c = check(r);
  assert.equal(c.ok, false);
  assert.match(c.problems.join('\n'), new RegExp(`값으로 보이는 글자.*'${r.files[1].name}'`));
});

test('셀에 적어 둔 문구가 결과에 있으면 실패한다', () => {
  const r = result();
  assert.equal(check(r, ['리스코프확인7391']).ok, true);
  r.files[1].tables[0].columns.push('리스코프확인7391');
  const c = check(r, ['리스코프확인7391']);
  assert.equal(c.ok, false);
  assert.match(c.problems.join('\n'), /문구 "리스코프확인7391".*열 이름/);
});

test('숫자 칸에 글자가 들어가 있으면 실패한다', () => {
  const r = result();
  r.files[1].tables[0].records = '서지우 외 40명';
  assert.equal(check(r).ok, false);
});

test('Riscope 결과 파일이 아니면 실패한다', () => {
  assert.equal(checkScan({ rows: [['서지우']] }, '{}').ok, false);
  assert.equal(checkScan([], '[]').ok, false);
});

test('보고 글에 결과와 이유가 들어간다', () => {
  const r = result();
  const ok = reportText('a.json', 2048, check(r, ['참가자3']), ['참가자3'], false);
  assert.match(ok, /결과: 통과$/);
  r.extra = 1;
  const bad = reportText('a.json', 2048, check(r), [], true);
  assert.match(bad, /결과: 실패\n  - 정해 두지 않은 칸이 있습니다: extra/);
  assert.match(bad, /열 이름 \d+가지/);
});
