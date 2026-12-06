// 시연 영상(submission/Riscope_시연영상.mp4)을 만듭니다.
//
// 빌드한 앱을 크롬으로 열어 정해진 순서대로 조작하면서 화면을 녹화합니다.
// 자막, 마우스 커서, 처음과 끝의 표지는 앱 화면 위에 덧그린 것입니다. 소리는 없습니다.
// 실행: cd tool/demo && node video.js     (ffmpeg 필요)
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');
const { ROOT, serve, launch, open, sleep, markSvg, wordCss } = require('./lib');

const W = 1600, H = 900, BAR = 56; // 1.2배로 1920x1080 이 됩니다.
const OUT_DIR = path.join(ROOT, 'submission');
const RAW = path.join(OUT_DIR, '.raw.webm');
const OUT = path.join(OUT_DIR, 'Riscope_시연영상.mp4');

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
  transform:translate(${W / 2}px,${H / 2}px);transition:transform .65s cubic-bezier(.3,.1,.2,1)}
#ring{position:absolute;left:0;top:0;width:44px;height:44px;margin:-22px 0 0 -22px;border:2.5px solid #000;
  border-radius:50%;opacity:0;box-shadow:0 0 0 1.5px rgba(255,255,255,.9)}
#ring.on{animation:ring .5s ease-out}
@keyframes ring{from{opacity:.85;transform:var(--at) scale(.3)}to{opacity:0;transform:var(--at) scale(1.15)}}
#card{position:absolute;inset:0;background:#fff;color:#000;display:flex;flex-direction:column;align-items:center;
  justify-content:center;text-align:center;transition:opacity .6s;overflow:hidden}
#card.night{background:#000;color:#fff}
${wordCss}
#card .brand{display:flex;align-items:center;gap:13px;font-size:46px;margin-bottom:40px}
#card h1{font-size:92px;line-height:1.18;letter-spacing:-3px;margin:0 0 30px;font-weight:700}
#card p{font-size:29px;line-height:1.6;letter-spacing:-.4px;color:#6E6E73;margin:0;font-weight:500}
#card.night p{color:rgba(255,255,255,.72)}
#card small{display:block;margin-top:44px;font-size:21px;color:#8E8E93;font-weight:500}
`;

const OVERLAY = `
<div id="card"></div>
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
  <h1>계정 하나가 탈취되면<br>어디까지 열릴까요</h1>
  <p>권한 표로 미리 해 보는 데이터 유출 리허설</p>`;

const ENDING = `
  ${prop('toggle', 'right:150px;bottom:90px;width:300px')}
  ${prop('clipboard', 'left:150px;top:110px;width:210px')}
  <div class="brand">${markSvg(55, '#fff')}<span class="word">Riscope</span></div>
  <p style="font-size:40px;color:#fff;font-weight:600;line-height:1.45;letter-spacing:-1px">보안 담당자가 없는 조직이<br>권한 표만으로 해 보는 데이터 유출 리허설</p>
  <small>가상 데이터로 동작하는 데모입니다. Flutter Web, 자동 테스트 39건.</small>`;

(async () => {
  fs.mkdirSync(OUT_DIR, { recursive: true });
  const server = await serve();
  const { browser, page } = await launch({ width: W, height: H, scale: 1920 / W });
  await browser.defaultBrowserContext().overridePermissions(server.url, ['clipboard-read', 'clipboard-write']);
  await open(page, `${server.url}/`);

  // 앱 화면 위에 자막, 커서, 표지를 덧그립니다. 누르기는 받지 않습니다.
  await page.evaluate((style, overlay, title) => {
    const s = document.createElement('style');
    s.textContent = style;
    document.head.appendChild(s);
    const d = document.createElement('div');
    d.id = 'demo';
    d.innerHTML = overlay;
    document.body.appendChild(d);
    document.getElementById('card').innerHTML = title;
  }, STYLE, OVERLAY, TITLE);
  await page.evaluate(() => Promise.all([document.fonts.load('600 20px Pretendard'), document.fonts.load('700 20px Pretendard'),
    document.fonts.load('500 20px Pretendard'), ...[...document.images].map((i) => i.decode().catch(() => {}))]));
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
  const card = (html, night = false) => page.evaluate((h, night) => {
    const c = document.getElementById('card');
    if (h) { c.innerHTML = h; c.className = night ? 'night' : ''; }
    c.style.opacity = h ? 1 : 0;
  }, html, night);
  const move = async (x, y) => {
    await page.evaluate((x, y) => {
      document.getElementById('cursor').style.transform = `translate(${x}px,${y}px)`;
    }, x, y);
    await page.mouse.move(x, y, { steps: 14 });
    cx = x; cy = y;
    await sleep(560);
  };

  /** 글자가 [text]인(또는 포함하는) 노드들의 자리. where: bar(위 메뉴), view(보이는 본문), any. */
  const find = async (text, { exact = true, where = 'view', index = 0 } = {}) => {
    const boxes = await page.evaluate((text, exact) => {
      const nodes = [...document.querySelectorAll('flt-semantics')].filter((el) => {
        const label = (el.getAttribute('aria-label') || '').trim();
        // 누를 수 없는 글자는 aria-label 이 아니라 안쪽 span 에 들어 있습니다.
        const own = el.querySelector('flt-semantics')
          ? [...el.childNodes].filter((n) => n.nodeType === 3).map((n) => n.textContent).join('').trim()
          : el.textContent.trim();
        const t = (label || own).replace(/⁠/g, '');
        return exact ? t === text : t.includes(text);
      });
      const leaf = nodes.filter((el) => !nodes.some((o) => o !== el && el.contains(o)));
      return leaf.map((el) => { const r = el.getBoundingClientRect(); return { x: r.x, y: r.y, w: r.width, h: r.height }; });
    }, text, exact);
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
    await sleep(620);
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
      await page.mouse.wheel({ deltaY: Math.sign(d) * Math.min(Math.abs(d) * 0.35 + 4, 42) });
      await sleep(22);
    }
    await need(text, { ...opt, where: 'any' });
    await sleep(450);
  };
  /** 위 메뉴를 눌러 구간으로 갑니다. */
  const go = async (text) => { await click(text, { where: 'bar' }); await sleep(1300); };

  // ---- 녹화 ----
  const recorder = await page.screencast({ path: RAW });
  await sleep(4200);
  await card('');
  await sleep(900);

  // 1. 첫 화면
  await say('한빛대학교 봄축제 운영위원회. 꾸며 낸 조직이고, 계정 12개와 자료 40개, 권한 69건이 있습니다.', 5000);
  await go('리허설');

  // 2. 리허설: 노출이 가장 큰 계정
  await say('축제는 5월 22일에 끝났지만 권한 표는 그대로입니다. 지금 기획팀원 계정 하나가 탈취되면 개인정보 레코드 4,997건이 열립니다.', 6500);

  // 3. 외주 업체 계정으로 바꾸기
  await caption('제목 안의 이름을 눌러 계정을 바꿉니다. 영상 외주 업체 계정을 고릅니다.');
  await click('계정 바꾸기', { exact: false });
  await sleep(900);
  for (let i = 0; i < 40; i++) {
    const b = await need('스튜디오 온', { exact: false, where: 'any' });
    if (b.cy < H - 150) break;
    if (i === 0) await move(W / 2, H / 2 + 80);
    await page.mouse.wheel({ deltaY: 36 });
    await sleep(30);
  }
  await sleep(500);
  await click('스튜디오 온', { exact: false, where: 'any', dx: 60 });
  await sleep(900);
  await say('납품은 끝났지만 이 계정으로 아직 자료 4개, 개인정보 레코드 2,090건이 열립니다.', 5500);

  // 4. 계산 근거
  await click('계산 근거');
  await say('숫자에는 계산 근거가 붙어 있습니다. 자료 네 개의 행 수를 더한 값입니다.', 5200);
  await click('완료', { where: 'any' });

  // 5. 훈련 메일
  await go('훈련 메일');
  await say('이 계정에 "접근 권한이 오늘 만료됩니다"라는 메일이 옵니다. 훈련 메일입니다.', 5200);
  await click('계정 다시 확인하기');
  await say('누르면 훈련이었다고 알리고, 같은 메일로 계정이 실제로 탈취될 때 열리는 범위를 보여 줍니다.', 6500);
  await click('노출 범위 보기');
  await sleep(1300);

  // 6. 권한 정리
  await say('납품 뒤에도 남아 있는 권한 3건이 정리 후보입니다. 회수했다고 가정해 봅니다.', 3600);
  await click('정리 후보 3건 모두 회수');
  await sleep(600);
  await say('열리는 개인정보가 2,090건에서 15건으로 줄어듭니다. 닫힌 자료는 블록에서 색이 빠집니다.', 6200);
  await scrollTo('정리 후보 3건', 320);
  await say('아래 목록에서 권한을 하나씩 켜고 끄며 다시 계산해 볼 수 있습니다.', 4800);

  // 7. 조직 전체
  await go('조직 전체');
  await say('조직 전체에서는 계정 12개를 하나씩 탈취됐다고 보고 같은 계산을 돌립니다. 밝은 블록일수록 많은 계정이 여는 자료입니다.', 7000);
  await scrollTo('먼저 회수할 권한', 150);
  await say('정리 후보 16건은 효과가 큰 순서로 놓입니다. 남은 것을 모두 회수해 봅니다.', 4200);
  await click('모두 회수', { exact: false });
  await sleep(700);
  await go('조직 전체');
  await say('계정 하나가 탈취될 때 열리는 개인정보가 평균 3,610건에서 1,231건이 됩니다.', 6500);

  // 8. 계산 기준과 분류
  await go('계산 기준');
  await say('계산 기준과 한계는 질문과 답으로 적어 두었습니다. 권한 표에서 확인되는 범위만 말하고, 실제 피해 규모는 추정하지 않습니다.', 6500);
  await click('개인정보 종류는 누가 분류했나요?');
  await say('개인정보 종류는 Claude가 열 이름을 보고 미리 분류해 두었습니다. 앱은 실행 중에 AI를 부르지 않습니다.', 6500);
  await click('자료 40개의 분류 보기');
  await sleep(600);
  await say('분류 결과는 키워드 규칙으로 한 번 더 확인합니다. 자료 40개가 모두 일치합니다.', 5500);
  await click('완료', { where: 'any' });

  // 9. 리포트
  await go('리포트');
  await say('결과는 리포트 한 장으로 모입니다. 글자로 복사해 메신저나 메일에 붙일 수 있습니다.', 4200);
  await click('글자로 복사');
  await sleep(1800);
  await caption('');
  await scrollTo('권한 표에서 확인되는 범위만 계산했습니다', 600, { exact: false });
  await say('리포트 끝에는 이 숫자가 뜻하는 것과 뜻하지 않는 것을 적어 둡니다.', 5200);

  // 끝
  await caption('');
  await card(ENDING, true);
  await sleep(5200);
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
