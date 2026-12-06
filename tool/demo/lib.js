// 빌드한 앱(build/web)을 크롬으로 열어 조작하는 데 쓰는 공통 함수.
//
// Flutter 웹은 화면을 캔버스에 그리기 때문에 버튼을 DOM 에서 바로 찾을 수 없습니다.
// 접근성 트리를 켜면 글자가 달린 노드가 생기므로, 그 노드의 위치를 읽어 마우스로 누릅니다.
const http = require('http');
const fs = require('fs');
const path = require('path');
const puppeteer = require('puppeteer-core');

const ROOT = path.resolve(__dirname, '..', '..');
const WEB = path.join(ROOT, 'build', 'web');
const CHROME =
  process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';

const TYPES = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript',
  '.json': 'application/json', '.wasm': 'application/wasm', '.png': 'image/png',
  '.svg': 'image/svg+xml', '.otf': 'font/otf', '.ttf': 'font/ttf', '.css': 'text/css',
  '.jpg': 'image/jpeg', '.webp': 'image/webp',
};

/** build/web 을 임시 포트로 띄웁니다. */
function serve() {
  if (!fs.existsSync(path.join(WEB, 'index.html'))) {
    throw new Error('build/web 이 없습니다. 먼저 flutter build web --release 를 실행하세요.');
  }
  const server = http.createServer((req, res) => {
    let p = decodeURIComponent(req.url.split('?')[0]);
    if (p.endsWith('/')) p += 'index.html';
    const file = path.join(WEB, p);
    if (!file.startsWith(WEB) || !fs.existsSync(file)) {
      res.writeHead(404); res.end(); return;
    }
    res.writeHead(200, { 'content-type': TYPES[path.extname(file)] || 'application/octet-stream' });
    fs.createReadStream(file).pipe(res);
  });
  return new Promise((resolve) => server.listen(0, '127.0.0.1', () => {
    resolve({ url: `http://127.0.0.1:${server.address().port}`, close: () => server.close() });
  }));
}

async function launch({ width, height, scale = 1 }) {
  const browser = await puppeteer.launch({
    executablePath: CHROME,
    headless: 'new',
    args: ['--enable-unsafe-swiftshader', '--hide-scrollbars', '--force-color-profile=srgb'],
  });
  const page = await browser.newPage();
  await page.setViewport({ width, height, deviceScaleFactor: scale });
  return { browser, page };
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/** 앱을 열고 첫 화면이 그려질 때까지 기다린 뒤 접근성 트리를 켭니다. */
async function open(page, url) {
  await page.goto(url, { waitUntil: 'networkidle0', timeout: 60000 });
  await page.waitForFunction(() => !document.getElementById('loading'), { timeout: 60000 });
  await sleep(600);
  await page.evaluate(() => {
    const b = document.querySelector('flt-semantics-placeholder');
    if (b) b.click();
  });
  await sleep(500);
}

/**
 * 글자가 [text]인(또는 포함하는) 노드의 화면 좌표를 돌려줍니다.
 * 같은 글자가 여러 개면 [index]번째를 씁니다.
 */
async function locate(page, text, { index = 0, exact = true } = {}) {
  const box = await page.evaluate((text, index, exact) => {
    const nodes = [...document.querySelectorAll('flt-semantics')].filter((el) => {
      const label = (el.getAttribute('aria-label') || '').trim();
      // 누를 수 없는 글자는 aria-label 이 아니라 안쪽 span 에 들어 있습니다.
        const own = el.querySelector('flt-semantics')
          ? [...el.childNodes].filter((n) => n.nodeType === 3).map((n) => n.textContent).join('').trim()
          : el.textContent.trim();
      // 앱은 한글 낱말이 쪼개지지 않게 글자 사이에 이음표(U+2060)를 넣으므로 빼고 비교합니다.
      const t = (label || own).replace(/\u2060/g, '');
      return exact ? t === text : t.includes(text);
    });
    // 가장 안쪽 노드를 우선합니다.
    const leaf = nodes.filter((el) => !nodes.some((o) => o !== el && el.contains(o)));
    const el = leaf[index];
    if (!el) return null;
    const r = el.getBoundingClientRect();
    return { x: r.x, y: r.y, w: r.width, h: r.height };
  }, text, index, exact);
  if (!box) throw new Error(`화면에서 "${text}" 을(를) 찾지 못했습니다.`);
  return { ...box, cx: box.x + box.w / 2, cy: box.y + box.h / 2 };
}

/** 화면을 [dy]px 만큼 내립니다(음수면 올립니다). 사람이 휠을 굴리듯 여러 번에 나눠 보냅니다. */
async function wheel(page, dy, { steps = 12, pause = 16 } = {}) {
  const v = page.viewport();
  await page.mouse.move(v.width / 2, v.height / 2);
  for (let i = 0; i < steps; i++) {
    await page.mouse.wheel({ deltaY: dy / steps });
    await sleep(pause);
  }
  await sleep(350);
}

/**
 * 로고 표식. 한쪽이 움푹 파인 둥근 덩어리 하나입니다.
 * 앱의 RiscopeMark(lib/ui/common.dart)와 같은 모양입니다.
 */
const BLOB = 'M47 4 C58 4 65 10 65 19 C65 30 53 33 50 42 C48 50 53 57 62 56 C71 55 75 45 85 45 C92 45 96 50 96 55 C94 79 75 96 50 96 C25 96 4 76 4 50 C4 25 22 4 47 4 Z';
const markSvg = (size, color = '#000') => `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 100 100">
  <path d="${BLOB}" fill="${color}"/>
</svg>`;

/**
 * 로고 글자에 쓰는 글꼴과 .word 규칙. 글꼴을 글 안에 그대로 넣어서
 * 앱 화면 위에 얹는 자막(http)과 파일로 여는 PDF 양쪽에서 똑같이 불러옵니다.
 * 쓰는 법: <span class="word">Riscope</span>
 */
const wordCss = `@font-face{font-family:DynaPuff;font-weight:400 700;src:url(data:font/ttf;base64,${require('fs')
  .readFileSync(require('path').join(ROOT, 'assets', 'fonts', 'DynaPuff-Variable.ttf')).toString('base64')})}
.word{font-family:DynaPuff;font-weight:560;letter-spacing:0;line-height:1.15}`;

module.exports = { ROOT, WEB, serve, launch, open, locate, sleep, wheel, markSvg, wordCss };
