// 로고 파일과 웹 아이콘을 만듭니다. 표식은 lib.js 의 markSvg 하나에서 나옵니다.
// 실행: cd tool/demo && node logo.js
//
// 만드는 파일
//   docs/logo/riscope-mark.svg        표식만
//   docs/logo/riscope-logo.png        밝은 바탕용 (표식 + 글자)
//   docs/logo/riscope-logo-dark.png   어두운 바탕용
//   web/favicon.png, web/icons/*.png  브라우저 탭과 홈 화면 아이콘
const fs = require('fs');
const path = require('path');
const { ROOT, launch, markSvg, wordCss } = require('./lib');

const LOGO = path.join(ROOT, 'docs', 'logo');

// 아이콘은 흰 바탕에 검은 표식입니다. 탭이나 홈 화면이 어두워도 보이게 바탕을 칠합니다.
const icon = (size, fill, radius) => `<div style="width:${size}px;height:${size}px;display:flex;align-items:center;justify-content:center;background:#fff;border-radius:${Math.round(size * radius)}px">
  ${markSvg(Math.round(size * fill))}</div>`;
// 글자는 앱 위 메뉴와 같은 DynaPuff 굵기 560 입니다.
const lockup = (color) => `<div style="display:inline-flex;align-items:center;gap:24px;padding:24px 30px;color:${color}">
  ${markSvg(160, color)}<span class="word" style="font-size:136px">Riscope</span></div>`;

const jobs = [
  [path.join(ROOT, 'web', 'favicon.png'), 1, icon(64, 0.66, 0.22)],
  [path.join(ROOT, 'web', 'icons', 'Icon-192.png'), 1, icon(192, 0.6, 0.22)],
  [path.join(ROOT, 'web', 'icons', 'Icon-512.png'), 1, icon(512, 0.6, 0.22)],
  // 운영체제가 가장자리를 잘라 내는 아이콘은 모서리를 둥글리지 않고 가운데 52%만 씁니다.
  [path.join(ROOT, 'web', 'icons', 'Icon-maskable-192.png'), 1, icon(192, 0.52, 0)],
  [path.join(ROOT, 'web', 'icons', 'Icon-maskable-512.png'), 1, icon(512, 0.52, 0)],
  [path.join(LOGO, 'riscope-logo.png'), 2, lockup('#000')],
  [path.join(LOGO, 'riscope-logo-dark.png'), 2, lockup('#fff')],
];

(async () => {
  fs.mkdirSync(LOGO, { recursive: true });
  fs.writeFileSync(path.join(LOGO, 'riscope-mark.svg'), markSvg(100, '#1D1D1F').replace(' width="100" height="100"', '') + '\n');
  const tmp = path.join(LOGO, '.logo.html');
  const { browser, page } = await launch({ width: 1400, height: 700, scale: 1 });
  for (const [out, scale, html] of jobs) {
    await page.setViewport({ width: 1400, height: 700, deviceScaleFactor: scale });
    fs.writeFileSync(tmp, `<!doctype html><meta charset="utf-8"><style>${wordCss}
      html,body{margin:0;background:transparent}svg{display:block}</style><div id="x" style="display:inline-block">${html}</div>`);
    await page.goto('file://' + tmp, { waitUntil: 'networkidle0' });
    await page.evaluate(() => document.fonts.ready);
    await (await page.$('#x > div')).screenshot({ path: out, omitBackground: true });
    console.log(path.relative(ROOT, out));
  }
  await browser.close();
  fs.unlinkSync(tmp);
})().catch((e) => { console.error(e); process.exit(1); });
