// 소개 PDF 에 넣을, 실제 드라이브 점검 결과 화면을 docs/screenshots/drive 에 만듭니다.
//
// 점검 결과 파일에는 점검한 사람의 이름과 메일 도메인이 들어 있으므로 저장소 밖에 두고 경로만 넘깁니다.
// 실행: cd tool/demo && node shots-drive.js <점검결과.json> [점검 화면 녹화.mp4]
//   녹화를 함께 넘기면 실제 계정에서 점검이 끝난 화면도 한 장 뽑습니다(ffmpeg 필요).
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');
const { ROOT, serve, launch, open, sleep } = require('./lib');

const SCAN_FILE = process.argv[2];
const CLIP = process.argv[3];
if (!SCAN_FILE || !fs.existsSync(SCAN_FILE)) {
  console.error('쓰는 법: node shots-drive.js <점검결과.json> [점검 화면 녹화.mp4]');
  process.exit(1);
}

const OUT = path.join(ROOT, 'docs', 'screenshots', 'drive');
const W = 1440, H = 900, BAR = 56;
const SCAN_W = 560, SCAN_H = 572; // 구글 쪽 점검 화면을 그리는 크기

(async () => {
  fs.rmSync(OUT, { recursive: true, force: true });
  fs.mkdirSync(OUT, { recursive: true });
  const server = await serve();
  const { browser, page } = await launch({ width: W, height: H, scale: 2 });

  const shot = async (name) => {
    await sleep(1400);
    await page.screenshot({ path: path.join(OUT, name) });
    console.log(name);
  };
  /** 글자가 [text]인(포함하는, 또는 그 글로 시작하는) 노드의 자리. 없으면 null. */
  const find = async (text, { exact = true, starts = false, where = 'view', index = 0 } = {}) => {
    const boxes = await page.evaluate((text, exact, starts) => {
      const nodes = [...document.querySelectorAll('flt-semantics')].filter((el) => {
        const label = (el.getAttribute('aria-label') || '').trim();
        const own = el.querySelector('flt-semantics')
          ? [...el.childNodes].filter((n) => n.nodeType === 3).map((n) => n.textContent).join('').trim()
          : el.textContent.trim();
        const t = (label || own).replace(/⁠/g, '');
        return starts ? t.startsWith(text) : exact ? t === text : t.includes(text);
      });
      const leaf = nodes.filter((el) => !nodes.some((o) => o !== el && el.contains(o)));
      return leaf.map((el) => { const r = el.getBoundingClientRect(); return { x: r.x, y: r.y, w: r.width, h: r.height }; });
    }, text, exact, starts);
    let list = boxes.filter((b) => b.w > 0).map((b) => ({ ...b, cx: b.x + b.w / 2, cy: b.y + b.h / 2 }));
    if (where === 'bar') list = list.filter((b) => b.cy < BAR);
    if (where === 'view') list = list.filter((b) => b.cy > BAR && b.cy < H - 16);
    return list[index] || null;
  };
  const need = async (text, opt) => {
    const b = await find(text, opt);
    if (!b) throw new Error(`화면에서 "${text}" 을(를) 찾지 못했습니다.`);
    return b;
  };
  const click = async (text, opt = {}) => {
    const b = await need(text, opt);
    await page.mouse.click(b.x + Math.min(b.w / 2, opt.dx ?? b.w / 2), b.cy);
    // 말풍선이 마우스 밑의 블록으로 바뀌지 않게 빈 자리로 옮겨 둡니다.
    await page.mouse.move(8, 400);
    await sleep(900);
  };
  /** [text] 의 위쪽 끝이 화면의 [y] 에 올 때까지 휠을 굴립니다. */
  const scrollTo = async (text, y, opt = {}) => {
    await page.mouse.move(W / 2, H / 2);
    let last = null, stuck = 0;
    for (let i = 0; i < 300; i++) {
      const b = await find(text, { ...opt, where: 'any' });
      const d = b ? b.y - y : 120;
      if (Math.abs(d) < 6) break;
      stuck = b && last !== null && Math.abs(b.y - last) < 0.5 ? stuck + 1 : 0;
      if (stuck > 6) break;
      last = b ? b.y : null;
      await page.mouse.wheel({ deltaY: Math.sign(d) * Math.min(Math.abs(d) * 0.5 + 4, 80) });
      await sleep(18);
    }
    await need(text, { ...opt, where: 'any' });
    await page.mouse.move(8, 400);
    await sleep(500);
  };
  const go = async (text) => { await click(text, { where: 'bar' }); await sleep(1200); };

  await open(page, `${server.url}/`);
  // 점검 주소로 새 탭을 여는 대신 그 자리에 머뭅니다. 인쇄 창도 띄우지 않습니다.
  await page.evaluate(() => {
    window.open = () => null;
    const d = Object.getOwnPropertyDescriptor(HTMLIFrameElement.prototype, 'contentWindow');
    Object.defineProperty(HTMLIFrameElement.prototype, 'contentWindow', {
      get() { const w = d.get.call(this); if (w && this.id === 'riscope-print') w.print = () => {}; return w; },
    });
  });

  // 1. '내 드라이브 점검하기' 창 (점검 주소를 넣어 빌드한 앱에서만 뜹니다)
  await click('내 드라이브로 해 보기');
  const sheet = await find('받은 결과 파일 올리기', { where: 'any' });
  const chooser = page.waitForFileChooser({ timeout: 15000 });
  if (sheet) {
    await shot('01-check-sheet.png');
    await click('받은 결과 파일 올리기', { where: 'any' });
  }
  await (await chooser).accept([SCAN_FILE]);
  await sleep(2600);
  // 올린 직후의 첫 화면에는 점검한 계정의 메일 도메인이 적히므로 찍지 않습니다.

  // 2. 리허설: 해킹되면 몇 건이 유출되나
  await go('리허설');
  await shot('03-rehearsal.png');
  await click('계산 근거');
  await shot('04-breakdown.png');
  await click('완료', { where: 'any' });

  // 3. 파일 하나: 무엇이 들었고 왜 그렇게 봤나
  await scrollTo('상담 기록', 560, { starts: true });
  await shot('05-lists.png');
  await click('상담 기록', { starts: true, dx: 80 });
  await shot('06-file.png');
  await click('완료', { where: 'any' });

  // 4. 훈련 메일
  await go('훈련 메일');
  await shot('07-training-mail.png');
  await click('계정 다시 확인하기');
  await shot('08-training-result.png');

  // 5. 누구나 볼 수 있게 열어 둔 파일
  await go('체험');
  await shot('09-play.png');
  await click('공유 링크가 밖에 돌았다', { exact: false });
  await sleep(900);
  await click('모두 열기', { exact: false });
  await shot('10-play-link.png');
  await click('이제 막아 보기');
  await sleep(700);
  await scrollTo('끊을 권한을 고르세요', 300, { exact: false });
  await shot('11-play-fix.png');
  await click('끊기', { where: 'any' });
  await sleep(700);
  await scrollTo('같은 공격 다시 돌리기', 300);
  await click('같은 공격 다시 돌리기');
  await sleep(700);
  await shot('12-play-again.png');

  // 6. 리포트
  await go('리포트');
  await shot('13-report.png');
  await scrollTo('공유를 끊어야 하는 자료', 130, { exact: false });
  await shot('14-report-close.png');
  await scrollTo('계정 자체를 지키세요', 300);
  await shot('15-report-account.png');
  await scrollTo('PDF로 저장', 420);
  await click('PDF로 저장');
  await sleep(600);

  // 7. 'PDF로 저장'이 만드는 문서. 인쇄 창은 캡처할 수 없어서 문서를 종이 크기로 따로 띄워 찍습니다.
  const doc = await page.evaluate(() => {
    const f = document.getElementById('riscope-print');
    return f ? f.srcdoc : null;
  });
  if (!doc) throw new Error('PDF 문서가 만들어지지 않았습니다.');
  const paper = await browser.newPage();
  await paper.setViewport({ width: 794, height: 1123, deviceScaleFactor: 2 });
  // 문서의 글꼴 주소가 앱 주소 기준이라, 앱과 같은 주소에서 문서를 엽니다.
  await paper.goto(`${server.url}/manifest.json`);
  await paper.setContent(doc.replace('</head>', '<style>body{padding:16mm 16mm 0}</style></head>'), { waitUntil: 'networkidle0' });
  await paper.evaluate(() => document.fonts.ready);
  await paper.screenshot({ path: path.join(OUT, '16-paper.png') });
  console.log('16-paper.png');
  await paper.close();

  // 8. 구글 쪽 점검 화면. 구글에 올린 것과 같은 화면 코드(scan/riscope-scan.js 의 webPage)를 여기서 그대로 그립니다.
  //    점검이 도는 동안의 화면이라 숫자는 들어 있지 않습니다.
  const hold = '<script>window.google={script:{run:(function(){var a={withSuccessHandler:function(){return a},'
    + 'withFailureHandler:function(){return a},scanFromWeb:function(){}};return a})()}};</script>';
  const scanPage = await browser.newPage();
  await scanPage.setViewport({ width: SCAN_W, height: SCAN_H, deviceScaleFactor: 2 });
  await scanPage.setContent(require(path.join(ROOT, 'scan', 'riscope-scan.js')).webPage().replace('<script>', hold + '<script>'));
  await sleep(900);
  await scanPage.screenshot({ path: path.join(OUT, '17-scan-page.png') });
  console.log('17-scan-page.png');
  await scanPage.close();

  await browser.close();
  server.close();

  // 9. 실제 계정에서 점검이 끝난 화면(녹화의 마지막 장면)
  if (CLIP && fs.existsSync(CLIP)) {
    const dur = Number(execFileSync('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', CLIP]).toString().trim());
    execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-ss', String(Math.max(dur - 0.6, 0)), '-i', CLIP, '-frames:v', '1', path.join(OUT, '18-scan-done.png')]);
    console.log('18-scan-done.png');
  }
})().catch((e) => { console.error(e); process.exit(1); });
