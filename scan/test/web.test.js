// 웹 앱(주소 하나로 점검)이 화면에 돌려주는 값을 가짜 드라이브로 시험합니다. 실행: node --test scan/test/*.test.js
const test = require('node:test');
const assert = require('node:assert/strict');
const scan = require('../riscope-scan.js');
const { fakeDrive, fakeClock } = require('./fake-drive.js');
const sample = require('./sample-drive.js');

const L = scan.RISCOPE_LIMITS;
const drive = () => fakeDrive({ me: sample.me, name: '김하늘', files: sample.files(), pageSize: 3 });

test('webScan: 끝나면 내려받을 파일 이름과 글, 드라이브 주소, 요약을 돌려준다', () => {
  const d = drive();
  const out = scan.webScan(d, fakeClock(), L);
  assert.equal(out.done, true);
  assert.match(out.name, /^riscope-scan-\d{8}-\d{4}\.json$/);
  assert.match(out.link, /^https:\/\//);
  assert.match(out.summary, /파일 \d+개를 읽었습니다/);
  // 내려받는 글은 드라이브에 저장한 파일과 같다
  assert.equal(out.text, d.saved.find((s) => s.name === out.name).body);
  assert.equal(JSON.parse(out.text).version, 2);
});

test('webScan: 다 못 읽으면 진행 상황만 돌려주고, 다시 부르면 이어 읽어 끝낸다', () => {
  const d = drive();
  const limits = { ...L, timeBudgetMs: 1000, batch: 1 };
  let out = scan.webScan(d, fakeClock(400), limits);
  assert.equal(out.done, false);
  assert.ok(out.progress.length > 0);
  assert.ok(!/scan 을 다시 실행/.test(out.progress), '코드 화면용 안내는 넣지 않는다');
  assert.deepEqual(Object.keys(out).sort(), ['done', 'progress']);
  for (let i = 0; !out.done; i++) {
    assert.ok(i < 30, '끝나지 않는다');
    out = scan.webScan(d, fakeClock(400), limits);
  }
  assert.equal(JSON.parse(out.text).complete, true);
});

test('webLimits: 한 번에 쓰는 시간만 줄이고 나머지 제한은 그대로 둔다', () => {
  const w = scan.webLimits(L);
  assert.ok(w.timeBudgetMs <= 40 * 1000);
  assert.equal(L.timeBudgetMs > w.timeBudgetMs, true, '원래 제한은 바꾸지 않는다');
  const { timeBudgetMs: a, ...restW } = w;
  const { timeBudgetMs: b, ...restL } = L;
  assert.deepEqual(restW, restL);
});

test('webPage: 바깥 파일을 부르지 않고, 화면이 부르는 함수 이름이 실제 함수와 같다', () => {
  const html = scan.webPage();
  assert.ok(!/(src|href)="https?:/.test(html), '바깥 주소를 넣지 않는다');
  assert.match(html, /\.scanFromWeb\(\)/);
  for (const id of ['working', 'done', 'failed', 'progress', 'summary', 'name', 'drive', 'get', 'retry', 'why']) {
    assert.ok(html.includes(`id="${id}"`), id);
  }
});
