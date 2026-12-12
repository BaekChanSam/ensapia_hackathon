// 시연 영상(submission/Riscope_시연영상.mp4)을 만듭니다.
//
// 빌드한 앱을 크롬으로 열어 정해진 순서대로 조작하면서 화면을 녹화합니다.
// 자막, 마우스 커서, 설명 장면은 앱 화면 위에 덧그린 것입니다. 소리는 없습니다.
//
// 보는 사람이 앱을 처음 본다고 생각하고 짭니다.
// - 처음 20초에 누가 어떤 사고를 걱정하는지와 앱이 해 주는 일을 먼저 말합니다.
// - 자막에는 "공유 설정", "탈취", "민감 등급" 같은 말 대신 "누가 볼 수 있는지", "해킹되면",
//   "유출되면 피해가 큰 파일"처럼 풀어 씁니다.
// - 서비스가 해 주는 일을 차례로 보여 줍니다. AI 는 그 가운데 한 단계(어떤 개인정보가 들었는지 판단)로만 소개합니다.
//
// 실제 드라이브를 점검한 결과 파일이 필요합니다. 스캔 스크립트(scan/riscope-scan.js)가 만든 파일에
// tool/classify/classify.dart 로 판정을 붙인 것입니다. 점검한 사람의 이름과 메일 도메인이 들어 있으므로
// 저장소 밖에 두고 경로만 넘깁니다.
//
// 구글 쪽 점검 화면은 구글 로그인이 필요해 여기서 돌릴 수 없습니다. 실제 계정으로 따로 찍어 둔 점검 화면
// 녹화(CHECK_CLIP)를 그 자리에 화면 가득 틉니다. 녹화가 없으면 무엇을 읽는지 글로 설명하는 장면으로 대신합니다.
//
// 실행: cd tool/demo && node video.js <점검결과.json>     (ffmpeg 필요)
//   CHECK_CLIP=/경로.mp4     실제 구글 계정에서 점검이 돌아가는 화면 녹화(1920x1080, 페이지 내용만).
//   DEMO_OUT=/다른/경로.mp4  결과를 다른 곳에 씁니다(시험 촬영용).
//   DEMO_LOG=1               장면마다 걸린 시간을 찍습니다.
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');
const { ROOT, serve, launch, open, sleep, markSvg, wordCss } = require('./lib');

const W = 1600, H = 900, BAR = 56; // 1.2배로 1920x1080 이 됩니다.
const OUT_DIR = path.join(ROOT, 'submission');
const OUT = process.env.DEMO_OUT || path.join(OUT_DIR, 'Riscope_시연영상.mp4');
const RAW = path.join(path.dirname(OUT), '.raw.webm');

const SCAN_FILE = process.argv[2] || process.env.SCAN_FILE;
if (!SCAN_FILE || !fs.existsSync(SCAN_FILE)) {
  console.error('점검 결과 파일의 경로가 필요합니다: node video.js <점검결과.json>');
  process.exit(1);
}
// 자막의 숫자는 손으로 옮겨 적지 않습니다. 파일 수는 점검 결과에서 읽고, 화면의 숫자는 녹화하면서 앱에서 읽습니다.
const CLIP = process.env.CHECK_CLIP;
if (CLIP && !fs.existsSync(CLIP)) {
  console.error(`CHECK_CLIP 파일이 없습니다: ${CLIP}`);
  process.exit(2);
}
const FILE_COUNT = JSON.parse(fs.readFileSync(SCAN_FILE, 'utf8')).files.length;

const prop = (name, style) => `<img src="assets/assets/objects/${name}.png" style="position:absolute;${style}">`;

const STYLE = `
@font-face{font-family:Pretendard;font-weight:500;src:url("assets/assets/fonts/Pretendard-Medium.otf")}
@font-face{font-family:Pretendard;font-weight:600;src:url("assets/assets/fonts/Pretendard-SemiBold.otf")}
@font-face{font-family:Pretendard;font-weight:700;src:url("assets/assets/fonts/Pretendard-Bold.otf")}
#demo{position:fixed;inset:0;z-index:99999;pointer-events:none;font-family:Pretendard,sans-serif;word-break:keep-all}
#demo *{box-sizing:border-box}
#caption{position:absolute;left:0;right:0;bottom:30px;display:flex;justify-content:center}
#caption span{max-width:1180px;background:rgba(28,28,30,.94);color:#fff;border-radius:18px;padding:13px 26px 14px;
  box-shadow:0 0 0 1px rgba(255,255,255,.2),0 8px 28px rgba(0,0,0,.28);
  font-size:25px;font-weight:500;line-height:1.42;letter-spacing:-.3px;text-align:center;opacity:0;
  transition:opacity .25s;backdrop-filter:blur(12px)}
#cursor{position:absolute;left:0;top:0;width:26px;height:26px;
  transform:translate(${W / 2}px,${H / 2}px);transition:transform .5s cubic-bezier(.3,.1,.2,1)}
#ring{position:absolute;left:0;top:0;width:44px;height:44px;margin:-22px 0 0 -22px;border:2.5px solid #000;
  border-radius:50%;opacity:0;box-shadow:0 0 0 1.5px rgba(255,255,255,.9)}
#ring.on{animation:ring .5s ease-out}
@keyframes ring{from{opacity:.85;transform:var(--at) scale(.3)}to{opacity:0;transform:var(--at) scale(1.15)}}
#card{position:absolute;inset:0;background:#fff;color:#000;transition:opacity .6s;overflow:hidden}
#card .in{position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;
  text-align:center;animation:cardin .55s ease-out both}
@keyframes cardin{from{opacity:0;transform:translateY(10px)}to{opacity:1;transform:none}}
#card.night{background:#000;color:#fff}
${wordCss}
#card .brand{display:flex;align-items:center;gap:13px;font-size:46px;margin-bottom:40px}
#card h1{font-size:92px;line-height:1.18;letter-spacing:-3px;margin:0 0 30px;font-weight:700}
#card p{font-size:29px;line-height:1.6;letter-spacing:-.4px;color:#6E6E73;margin:0;font-weight:500}
#card.night p{color:rgba(255,255,255,.72)}
#card small{display:block;margin-top:44px;font-size:21px;color:#8E8E93;font-weight:500}
#card h2{font-size:60px;line-height:1.22;letter-spacing:-2px;margin:0 0 46px;font-weight:700}
#card dl{display:grid;grid-template-columns:auto auto;column-gap:44px;row-gap:20px;margin:0;text-align:left;
  font-size:27px;line-height:1.5;letter-spacing:-.4px;font-weight:500}
#card dt{color:#8E8E93}
#card dd{margin:0;max-width:820px}
#clip{position:absolute;inset:0;background:#fefefe;opacity:0;transition:opacity .3s}
#clip video{display:block;width:100%;height:100%}
#paper{position:absolute;inset:0;background:rgba(0,0,0,.62);display:flex;justify-content:center;align-items:flex-start;
  opacity:0;transition:opacity .45s}
#paper iframe{width:794px;height:1123px;border:0;background:#fff;margin-top:34px;transform-origin:top center;
  transform:scale(.9);box-shadow:0 24px 70px rgba(0,0,0,.45)}
`;

const OVERLAY = `
<div id="card"></div>
<div id="clip"><video muted playsinline preload="auto"></video></div>
<div id="paper"></div>
<div id="caption"><span></span></div>
<div id="ring"></div>
<svg id="cursor" viewBox="0 0 22 22"><path d="M3 2 L3 18 L7.6 13.8 L10.6 20 L13.2 18.8 L10.3 12.8 L16.5 12.8 Z"
  fill="#000" stroke="#fff" stroke-width="1.5" stroke-linejoin="round"/></svg>`;

const TITLE = `
  ${prop('folder', 'left:-70px;top:120px;width:400px')}
  ${prop('docs', 'left:170px;top:580px;width:270px')}
  ${prop('key', 'right:90px;top:70px;width:330px')}
  ${prop('lock', 'right:-90px;top:400px;width:370px')}
  ${prop('card', 'right:250px;top:650px;width:280px')}
  <div class="brand">${markSvg(55, '#000')}<span class="word">Riscope</span></div>
  <h1>지금 내 계정이 해킹되면<br>개인정보 몇 건이 유출될까요?</h1>
  <p>대부분은 사고가 난 뒤에야 압니다. Riscope는 미리 세어 봅니다.</p>`;

// 누가 어떤 사고를 걱정하는가. 나머지는 자막으로 말합니다.
const WHY = `
  ${prop('docs', 'left:120px;top:150px;width:260px')}
  ${prop('folder', 'right:60px;top:520px;width:360px')}
  <h2 style="margin-bottom:0">동아리, 센터, 작은 회사는<br>회원 명단을 구글 드라이브에 올려 두고<br>여럿이 같이 씁니다</h2>`;

// 앱이 해 주는 일 세 가지.
const GOAL = `
  ${prop('lock', 'right:-70px;top:90px;width:320px')}
  ${prop('clipboard', 'left:90px;top:600px;width:200px')}
  <div class="brand" style="margin-bottom:30px">${markSvg(48, '#000')}<span class="word" style="font-size:40px">Riscope</span></div>
  <h2>해킹을 당해도 피해가 커지지 않게<br>사고가 나기 전에 세 가지를 알려 줍니다</h2>
  <dl>
    <dt>얼마나</dt><dd>내 계정이 해킹되면 개인정보가 몇 건 유출되는지</dd>
    <dt>어디가</dt><dd>필요 이상으로 여러 사람에게 열려 있는 파일이 무엇인지</dd>
    <dt>무엇을</dt><dd>어떤 파일을 지우고 닫아야 피해가 줄어드는지</dd>
  </dl>`;

// 점검은 구글 로그인이 필요해 자동으로 찍을 수 없으므로, 무엇을 보고 무엇을 가져가지 않는지 글로 보여 줍니다.
const SCAN = `
  ${prop('folder', 'left:-80px;top:560px;width:340px')}
  ${prop('key', 'right:40px;top:70px;width:290px')}
  <h2>먼저 내 구글 드라이브를<br>한 번 점검합니다</h2>
  <dl>
    <dt>보는 것</dt><dd>파일 이름, 그 파일을 누가 볼 수 있는지, 표의 맨 윗줄 제목</dd>
    <dt>가져가지 않는 것</dt><dd>표에 적힌 실제 내용. 명단 속 이름과 전화번호는 결과에 들어가지 않습니다</dd>
  </dl>`;

const ENDING = `
  ${prop('toggle', 'right:150px;bottom:90px;width:300px')}
  ${prop('clipboard', 'left:150px;top:110px;width:210px')}
  <div class="brand">${markSvg(55, '#fff')}<span class="word">Riscope</span></div>
  <p style="font-size:40px;color:#fff;font-weight:600;line-height:1.45;letter-spacing:-1px">해킹을 당해도 피해가 커지지 않게<br>미리 확인하고, 미리 정리합니다</p>
  <small>실제 구글 드라이브를 점검해 찍었습니다. 안에 든 명단은 시연하려고 만든 가짜입니다.</small>`;

(async () => {
  fs.mkdirSync(path.dirname(OUT), { recursive: true });
  const server = await serve();
  const { browser, page } = await launch({ width: W, height: H, scale: 1920 / W });
  await browser.defaultBrowserContext().overridePermissions(server.url, ['clipboard-read', 'clipboard-write']);
  await open(page, `${server.url}/`);

  /** 화면에 있는 글을 모두 이어 붙인 것. 숫자를 읽을 때 씁니다. */
  const allText = () => page.evaluate(() => [...document.querySelectorAll('flt-semantics')]
    .map((el) => (el.getAttribute('aria-label') || el.textContent || '').replace(/\u2060/g, '')).join('\n'));
  const read = async (re, what) => {
    const m = (await allText()).match(re);
    if (!m) throw new Error(`화면에서 ${what}을(를) 읽지 못했습니다.`);
    return m;
  };
  /** 리허설 구간의 숫자: 볼 수 있는 파일 수, 개인정보 건수, 피해가 큰 파일 수. */
  const exposure = async () => {
    const a = await read(/개인정보 레코드 ([\d,]+)건이 열립니다/, '개인정보 건수');
    const b = await read(/자료 ([\d,]+)개 가운데 ([\d,]+)개가 민감 등급 높음/, '파일 수');
    return { records: a[1], files: b[1], high: b[2] };
  };

  // 앱 화면 위에 자막, 커서, 설명 장면을 덧그립니다. 누르기는 받지 않습니다.
  await page.evaluate((style, overlay, title) => {
    const s = document.createElement('style');
    s.textContent = style;
    document.head.appendChild(s);
    const d = document.createElement('div');
    d.id = 'demo';
    d.innerHTML = overlay;
    document.body.appendChild(d);
    document.getElementById('card').innerHTML = `<div class="in">${title}</div>`;
  }, STYLE, OVERLAY, TITLE);
  await page.evaluate(() => Promise.all([document.fonts.load('600 20px Pretendard'), document.fonts.load('700 20px Pretendard'),
    document.fonts.load('500 20px Pretendard'), ...[...document.images].map((i) => i.decode().catch(() => {}))]));
  if (CLIP) {
    await page.evaluate(async (b64) => {
      const bytes = Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
      const v = document.querySelector('#clip video');
      v.src = URL.createObjectURL(new Blob([bytes], { type: 'video/mp4' }));
      await new Promise((res, rej) => { v.oncanplaythrough = res; v.onerror = () => rej(new Error('점검 녹화를 열지 못했습니다.')); });
    }, fs.readFileSync(CLIP).toString('base64'));
  }
  await sleep(500);

  // ---- 조작 도구 ----
  let cx = W / 2, cy = H / 2;
  const caption = async (text) => {
    await page.evaluate((t) => {
      const s = document.querySelector('#caption span');
      s.style.opacity = 0;
      if (t) setTimeout(() => { s.textContent = t; s.style.opacity = 1; }, 240);
    }, text);
    await sleep(380);
  };
  // 자막을 띄우고 읽을 시간을 둡니다. 녹화 중에는 화면 그리기가 느려 실제보다 길게 잡히므로 조금 줄입니다.
  const t0 = Date.now();
  const say = async (text, ms) => {
    if (process.env.DEMO_LOG) console.log(((Date.now() - t0) / 1000).toFixed(1).padStart(6), text.slice(0, 24));
    await caption(text);
    await sleep(ms * 0.8);
  };
  /**
   * 자막을 먼저 띄우고, 자막이 떠 있는 동안 [action] 을 합니다.
   * 화면이 바뀌는 동안 앞 장면의 자막이 남지 않고, 조작한 결과를 볼 시간도 조금 둡니다.
   */
  const sayWhile = async (text, ms, action) => {
    if (process.env.DEMO_LOG) console.log(((Date.now() - t0) / 1000).toFixed(1).padStart(6), text.slice(0, 24));
    await caption(text);
    const start = Date.now();
    await action();
    await sleep(Math.max(ms * 0.8 - (Date.now() - start), 1800));
  };
  const card = (html, night = false) => page.evaluate((h, night) => {
    const c = document.getElementById('card');
    if (h) { c.innerHTML = `<div class="in">${h}</div>`; c.className = night ? 'night' : ''; }
    c.style.opacity = h ? 1 : 0;
  }, html, night);
  const move = async (x, y) => {
    await page.evaluate((x, y) => {
      document.getElementById('cursor').style.transform = `translate(${x}px,${y}px)`;
    }, x, y);
    await page.mouse.move(x, y, { steps: 14 });
    cx = x; cy = y;
    await sleep(430);
  };

  /** 글자가 [text]인(포함하는, 또는 starts 면 그 글로 시작하는) 노드들의 자리. where: bar(위 메뉴), view(보이는 본문), any. */
  const find = async (text, { exact = true, starts = false, where = 'view', index = 0 } = {}) => {
    const boxes = await page.evaluate((text, exact, starts) => {
      const nodes = [...document.querySelectorAll('flt-semantics')].filter((el) => {
        const label = (el.getAttribute('aria-label') || '').trim();
        // 누를 수 없는 글자는 aria-label 이 아니라 안쪽 span 에 들어 있습니다.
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
  const press = async (x, y) => {
    await move(x, y);
    await page.evaluate((x, y) => {
      const r = document.getElementById('ring');
      r.style.setProperty('--at', `translate(${x}px,${y}px)`);
      r.classList.remove('on'); void r.offsetWidth; r.classList.add('on');
    }, x, y);
    await page.mouse.click(x, y);
    await sleep(480);
  };
  const click = async (text, opt = {}) => {
    const b = await need(text, opt);
    await press(b.x + Math.min(b.w / 2, opt.dx ?? b.w / 2), b.cy);
  };
  /**
   * [text] 의 위쪽 끝이 화면의 [y] 에 올 때까지 휠을 굴립니다.
   * 화면에서 멀리 떨어진 글자는 접근성 트리에 없으므로, 보일 때까지는 아래로 내립니다.
   */
  const scrollTo = async (text, y, opt = {}) => {
    if (cy < 200 || cy > H - 200) await move(W / 2, H / 2);
    let last = null, stuck = 0;
    for (let i = 0; i < 240; i++) {
      const b = await find(text, { ...opt, where: 'any' });
      const d = b ? b.y - y : 120;
      if (Math.abs(d) < 10) break;
      // 화면 끝에 닿아 더 움직이지 않으면 멈춥니다.
      stuck = b && last !== null && Math.abs(b.y - last) < 0.5 ? stuck + 1 : 0;
      if (stuck > 6) break;
      last = b ? b.y : null;
      await page.mouse.wheel({ deltaY: Math.sign(d) * Math.min(Math.abs(d) * 0.35 + 4, 60) });
      await sleep(18);
    }
    await need(text, { ...opt, where: 'any' });
    await sleep(450);
  };
  /** 위 메뉴를 눌러 구간으로 갑니다. */
  const go = async (text) => { await click(text, { where: 'bar' }); await sleep(1100); };

  /**
   * 버튼을 눌러 파일 고르는 창을 띄우고 [file] 을 올립니다.
   * 점검 주소를 넣어 빌드한 앱은 '내 드라이브 점검하기' 창이 먼저 뜨므로, 거기서 결과 파일 올리기를 누릅니다.
   */
  const upload = async (label, file) => {
    const chooser = page.waitForFileChooser({ timeout: 15000 });
    await click(label);
    await sleep(500);
    if (await find('받은 결과 파일 올리기', { where: 'any' })) {
      await sleep(1400);
      await click('받은 결과 파일 올리기', { where: 'any' });
    }
    await (await chooser).accept([file]);
    await sleep(2400);
  };
  /** 실제 구글 계정으로 찍어 둔 점검 화면 녹화를 보이거나 숨깁니다. 녹화에 커서가 들어 있어 덧그린 커서는 감춥니다. */
  const showClip = async (on) => {
    await page.evaluate((on) => {
      document.getElementById('clip').style.opacity = on ? 1 : 0;
      document.getElementById('cursor').style.opacity = on ? 0 : 1;
    }, on);
    await sleep(350);
  };
  /** 녹화를 처음부터 끝까지 틉니다. [cues] 는 [몇 초에, 자막] 묶음입니다. */
  const playClip = async (cues) => {
    for (const [at, text] of cues) {
      if (at > 0) await page.waitForFunction((at) => document.querySelector('#clip video').currentTime >= at, { polling: 80, timeout: 90000 }, at);
      if (process.env.DEMO_LOG) console.log(((Date.now() - t0) / 1000).toFixed(1).padStart(6), text.slice(0, 24));
      await caption(text);
      if (at === 0) await page.evaluate(() => { const v = document.querySelector('#clip video'); v.currentTime = 0; return v.play(); });
    }
    await page.waitForFunction(() => document.querySelector('#clip video').ended, { polling: 80, timeout: 90000 });
  };
  /** 열려 있는 창을 닫습니다. */
  const done = async () => { await click('완료', { where: 'any' }); await sleep(500); };
  /**
   * 'PDF로 저장'이 만드는 문서를 화면 위에 종이처럼 보여 줍니다.
   * 인쇄 창은 녹화에 잡히지 않아서, 앱이 인쇄하려고 만든 문서를 그대로 꺼내 씁니다.
   */
  const showPaper = async () => {
    const ok = await page.evaluate(() => {
      const f = document.getElementById('riscope-print');
      if (!f) return false;
      const paper = document.getElementById('paper');
      const view = document.createElement('iframe');
      // 종이의 여백은 인쇄할 때만 생기므로 화면에서는 같은 크기로 띄워 줍니다.
      view.srcdoc = f.srcdoc.replace('</head>', '<style>body{padding:16mm 16mm 0}</style></head>');
      paper.replaceChildren(view);
      return new Promise((res) => { view.onload = () => view.contentDocument.fonts.ready.then(() => { paper.style.opacity = 1; res(true); }); });
    });
    if (!ok) throw new Error('PDF 문서가 만들어지지 않았습니다.');
    await sleep(700);
  };
  const hidePaper = () => page.evaluate(() => { document.getElementById('paper').style.opacity = 0; });

  // 녹화 중에는 인쇄 창을 띄우지 않습니다. 문서는 그대로 만들어집니다.
  await page.evaluate(() => {
    const d = Object.getOwnPropertyDescriptor(HTMLIFrameElement.prototype, 'contentWindow');
    Object.defineProperty(HTMLIFrameElement.prototype, 'contentWindow', {
      get() { const w = d.get.call(this); if (w && this.id === 'riscope-print') w.print = () => {}; return w; },
    });
  });

  // ---- 녹화 ----
  const recorder = await page.screencast({ path: RAW });
  await sleep(3900);

  // 1. 누가 어떤 사고를 걱정하나
  await card(WHY);
  await sleep(600);
  await say('담당자 한 사람의 계정이 해킹되면, 그 계정으로 볼 수 있던 명단이 전부 같이 유출됩니다. 몇 건이 유출되는지는 사고가 난 뒤에야 압니다.', 8000);
  await caption('');

  // 2. 앱이 해 주는 일
  await card(GOAL);
  await sleep(7600);

  if (CLIP) {
    // 3. Riscope 에서 점검을 시작합니다. 녹화용 브라우저는 구글에 로그인돼 있지 않으므로 새 탭은 열지 않고,
    //    그 자리에 실제 계정으로 찍어 둔 점검 화면을 틉니다.
    await page.evaluate(() => { window.open = () => null; });
    await card('');
    await sleep(900);
    await sayWhile("Riscope에서 '드라이브 점검 시작'을 누르면, 구글이 내 계정에서 점검 프로그램을 돌립니다.", 6500, async () => {
      await click('내 드라이브로 해 보기');
      await sleep(1900);
      await click('드라이브 점검 시작', { where: 'any' });
      await sleep(500);
    });
    await showClip(true);
    await playClip([
      [0, '실제 구글 계정에서 점검이 돌아가는 화면입니다. 파일 이름과 누가 볼 수 있는지, 표의 맨 윗줄 제목만 읽고, 원래 있던 파일은 고치지 않습니다.'],
    ]);
    await caption('');
    await showClip(false);

    // 4. 점검 결과 올리기
    await sayWhile('결과 파일의 표 제목을 AI에게 읽힌 뒤 Riscope에 올립니다. 이 파일은 내 브라우저 안에서만 읽습니다.', 6500, async () => {
      await sleep(900);
      const chooser = page.waitForFileChooser({ timeout: 15000 });
      await click('받은 결과 파일 올리기', { where: 'any' });
      await (await chooser).accept([SCAN_FILE]);
      await sleep(1600);
    });
  } else {
    // 3. 드라이브 점검: 무엇을 보고 무엇을 가져가지 않나
    await card(SCAN);
    await sleep(600);
    await say(`점검 프로그램은 본인이 자기 계정에서 직접 실행합니다. 원래 있던 파일은 읽기만 하고 고치지 않습니다. 이번에는 파일 ${FILE_COUNT}개를 봤습니다.`, 8000);
    await caption('');
    await card('');
    await sleep(900);

    // 4. 점검 결과 올리기
    await caption('점검 결과 파일을 Riscope에 올립니다. 이 파일은 내 컴퓨터의 브라우저 안에서만 읽고 서버로 보내지 않습니다.');
    await sleep(2400);
    await upload('내 드라이브로 해 보기', SCAN_FILE);
  }
  await say('실제 구글 계정의 드라이브를 점검한 결과입니다. 안에 든 명단은 시연하려고 만든 가짜 명단입니다.', 5000);

  // 5. 해킹되면 몇 건이 유출되나
  await go('리허설');
  const now = await exposure();
  await say(`처음 질문의 답입니다. 이 계정이 해킹되면 파일 ${now.files}개에 든 개인정보 ${now.records}건이 유출될 수 있습니다.`, 6500);
  await say('블록 하나가 파일 하나입니다. 빨간색은 주민등록번호나 상담 기록처럼 유출되면 피해가 큰 파일입니다.', 6500);
  await sayWhile('어림한 숫자가 아닙니다. 파일마다 개인정보가 몇 줄 들었는지 더한 값이고, 어떻게 나온 숫자인지 눌러서 확인할 수 있습니다.', 8500, () => click('계산 근거'));

  // 6. 파일 하나를 눌러 보면: 무엇이 들었고 왜 그렇게 봤나
  await sayWhile("파일을 누르면 어떤 개인정보가 들었는지 나옵니다. 이 '상담 기록'에는 상담 내용과 가정 형편이 들어 있습니다.", 9500, async () => {
    await done();
    await scrollTo('상담 기록', 560, { starts: true });
    await click('상담 기록', { starts: true, dx: 80 });
  });
  await say('어떤 개인정보인지는 AI(Claude)가 표의 맨 윗줄 제목만 읽고 판단합니다. 명단에 적힌 실제 내용은 AI에게 보내지 않습니다.', 7500);

  // 7. 해킹은 어떻게 시작되나: 훈련 메일
  await sayWhile("해킹은 보통 이런 메일에서 시작됩니다. '접근 권한이 오늘 만료된다'며 로그인을 다시 하라고 합니다.", 8500, async () => {
    await done();
    await go('훈련 메일');
  });
  await sayWhile('Riscope가 보여 주는 훈련용 메일입니다. 속아서 누르면 훈련이었다고 알려 주고, 진짜였다면 몇 건이 유출됐을지 보여 줍니다.', 9000, () => click('계정 다시 확인하기'));

  // 8. 해킹이 아니어도 유출되는 길: 누구나 볼 수 있게 열어 둔 파일
  await sayWhile('해킹이 아니어도 유출되는 길이 있습니다. 주소(링크)만 알면 로그인 없이 누구나 볼 수 있게 열어 둔 파일입니다.', 7500, () => go('체험'));
  await click('공유 링크가 밖에 돌았다', { exact: false });
  await sleep(900);
  await click('모두 열기', { exact: false });
  await sleep(400);
  const linkFiles = (await read(/열 수 있는 자료 ([\d,]+)개 가운데/, '링크로 열리는 파일 수'))[1];
  const linkRecords = (await read(/개인정보 레코드 ([\d,]+)건을 열었습니다/, '링크로 열리는 개인정보 건수'))[1];
  await say(`그 주소가 단체방에 한 번 퍼졌다고 해 봅니다. 파일 ${linkFiles}개, 개인정보 ${linkRecords}건을 아무나 볼 수 있습니다. 주민등록번호가 든 명단도 있습니다.`, 8000);
  await sayWhile("이 명단은 '2025 여름 캠프' 폴더를 누구나 볼 수 있게 열어 둔 탓에 같이 열려 있었습니다. 이 명단을 닫아 봅니다.", 9000, async () => {
    await click('이제 막아 보기');
    await sleep(700);
    await scrollTo('끊을 권한을 고르세요', 520, { exact: false });
  });
  await sayWhile('닫았다고 치고 다시 해 보면 주민등록번호 명단은 더 이상 열리지 않습니다. 실제로 닫기 전에 효과를 미리 확인하는 것입니다.', 10500, async () => {
    await click('끊기', { where: 'any' });
    await sleep(700);
    await scrollTo('같은 공격 다시 돌리기', 300);
    await click('같은 공격 다시 돌리기');
    await sleep(700);
  });

  // 9. 해야 할 일을 적은 문서
  await sayWhile('마지막으로 해야 할 일을 문서로 정리해 줍니다. 어떤 파일에 무엇이 들었고 왜 위험한지, 지워야 하는지 닫아야 하는지를 쉬운 말로 적습니다.', 9000, () => go('리포트'));
  await sayWhile('닫아야 하는 파일에는 구글 드라이브에서 어떤 메뉴를 누르면 되는지까지 적습니다. 보안을 몰라도 따라 할 수 있습니다.', 8000, () => scrollTo('공유를 끊어야 하는 자료', 130, { exact: false }));
  await sayWhile('해킹 자체를 막는 방법도 함께 적습니다. 2단계 인증을 켜고, 다른 사이트와 같은 비밀번호는 바꾸라고 안내합니다.', 8000, () => scrollTo('계정 자체를 지키세요', 600));
  await sayWhile('PDF로 저장해 담당자끼리 돌려 볼 수 있습니다. Riscope가 드라이브를 직접 바꾸지는 않고, 정리는 본인이 합니다.', 10500, async () => {
    await scrollTo('PDF로 저장', 420);
    await click('PDF로 저장');
    await showPaper();
  });

  // 끝
  await caption('');
  await hidePaper();
  await sleep(500);
  await card(ENDING, true);
  await sleep(4100);
  await recorder.stop();
  await browser.close();
  server.close();

  execFileSync('ffmpeg', [
    '-y', '-loglevel', 'error', '-i', RAW,
    '-vf', 'fps=30,scale=1920:1080:flags=lanczos,format=yuv420p',
    '-c:v', 'libx264', '-preset', 'slow', '-crf', '20', '-movflags', '+faststart', '-an', OUT,
  ]);
  fs.unlinkSync(RAW);
  const dur = execFileSync('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', OUT]).toString().trim();
  console.log(OUT, `${Math.round(dur)}초`, (fs.statSync(OUT).size / 1e6).toFixed(1) + 'MB');
})().catch((e) => { console.error(e); process.exit(1); });
