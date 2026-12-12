// 소개 PDF(submission/Riscope_소개서.pdf)를 만듭니다.
//
// 화면 그림은 실제 구글 드라이브를 점검한 결과 화면(docs/screenshots/drive)을 씁니다.
// 링크는 docs/links.json 에서 읽습니다.
// 실행: cd tool/demo && node shots-drive.js <점검결과.json> && node pdf.js
//   --png 를 붙이면 쪽마다 docs/.intro-N.png 로도 남깁니다(확인용).
//
// 쓰는 말은 시연 영상과 맞춥니다. "공유 설정", "탈취", "민감 등급", "열 이름" 대신
// "누가 볼 수 있는지", "해킹되면", "유출되면 피해가 큰 파일", "표의 맨 윗줄 제목"처럼 풀어 씁니다.
const fs = require('fs');
const path = require('path');
const { ROOT, launch, markSvg, wordCss } = require('./lib');

const SHOTS = path.join(ROOT, 'docs', 'screenshots', 'drive');
const FONTS = path.join(ROOT, 'assets', 'fonts');
const OUT = process.env.PDF_OUT || path.join(ROOT, 'submission', 'Riscope_소개서.pdf');
const links = JSON.parse(fs.readFileSync(path.join(ROOT, 'docs', 'links.json'), 'utf8'));

// 자동 테스트 수. flutter test 와 node --test scan/test/*.test.js 가 끝에 찍는 수입니다.
const TESTS = { app: 130, scan: 61 };

// 그림은 쪽에 넣은 뒤 보이는 부분만, 보이는 크기에 맞춰 다시 그립니다.
// 캔버스에서 읽을 수 있도록 data URL 로 넣습니다.
const img = (name) => 'data:image/png;base64,' + fs.readFileSync(path.join(SHOTS, name)).toString('base64');
const font = (w, file) =>
  `@font-face{font-family:Pretendard;font-weight:${w};src:url("file://${path.join(FONTS, file)}")}`;

const obj = (name) => 'data:image/png;base64,' +
  fs.readFileSync(path.join(ROOT, 'assets', 'objects', name + '.png')).toString('base64');

/**
 * 캡처의 일부만 잘라 보여 줍니다. 좌표는 캡처를 찍은 화면 폭([base], 앱 화면은 1440) 기준입니다.
 */
const crop = (name, x, y, w, h, showW, cls = '', base = 1440) => {
  const k = showW / w;
  return `<div class="shot ${cls}" style="width:${showW}px;height:${Math.round(h * k)}px">
    <img src="${img(name)}" style="width:${base * k}px;margin-left:${-x * k}px;margin-top:${-y * k}px"></div>`;
};

/** 그림과 그 아래 설명. 설명이 길어도 그림 폭을 넘지 않게 묶습니다. */
const fig = (shot, w, ...caps) =>
  `<div class="col" style="width:${w}px">${shot}${caps.map((c) => `<p class="cap">${c}</p>`).join('')}</div>`;

const linkRows = [
  ['데모', links.demo], ['코드 저장소', links.repo], ['시연 영상', links.video],
].filter(([, v]) => v).map(([k, v]) => `<tr><th>${k}</th><td><a href="${v}">${v}</a></td></tr>`).join('');

const FAKE = '실제 구글 계정의 드라이브를 점검한 결과입니다. 안에 든 명단은 시연하려고 만든 가짜 명단입니다.';

// 쪽마다 [바탕, 내용]. 바탕은 white, mist, night 가운데 하나입니다.
const pages = [
  // 1. 표지: 앱의 첫 화면과 같은 구도
  ['white', `
   <img class="prop" src="${obj('folder')}" style="left:-58px;top:96px;width:300px">
   <img class="prop" src="${obj('docs')}" style="left:118px;top:468px;width:206px">
   <img class="prop" src="${obj('key')}" style="right:66px;top:60px;width:250px">
   <img class="prop" src="${obj('lock')}" style="right:-74px;top:312px;width:280px">
   <img class="prop" src="${obj('card')}" style="right:196px;top:520px;width:214px">
   <div class="cover">
     <div class="brand">${markSvg(37)}<span class="word">Riscope</span></div>
     <h1>지금 내 계정이 해킹되면<br>개인정보 몇 건이 유출될까요?</h1>
     <p class="lead">대부분은 사고가 난 뒤에야 압니다.<br>Riscope는 구글 드라이브를 점검해 사고가 나기 전에 미리 세어 봅니다.</p>
     <p class="by">개발 트랙 제출 자료, 2026년 12월, 백찬샘</p>
   </div>`],

  // 2. 문제
  ['white', `<h2>몇 건이 유출되는지는<br>사고가 난 뒤에야 압니다</h2>
   <div class="cols">
     <div class="col w56">
       <p>동아리, 센터, 작은 회사는 회원 명단을 구글 드라이브에 올려 두고 여럿이 같이 씁니다. 행사가 끝나도 명단은 그대로 남고, 한번 열어 준 사람도 그대로 볼 수 있습니다.</p>
       <p>담당자 한 사람의 계정이 해킹되면, 그 계정으로 볼 수 있던 명단이 전부 같이 유출됩니다. 그런데 내 계정으로 볼 수 있는 명단이 몇 개인지, 거기에 개인정보가 몇 건 들었는지는 평소에 세어 볼 방법이 마땅치 않습니다.</p>
       <p>이런 곳에는 보안 담당자가 따로 없습니다. Riscope는 보안을 모르는 담당자가 혼자서 확인하고 정리할 수 있게 만들었습니다.</p>
     </div>
     <div class="col w44 facts">
       <p>내 계정으로 볼 수 있는 명단은 <b>몇 개</b>인가요?</p>
       <p>그 안에 개인정보는 <b>몇 건</b> 들어 있나요?</p>
       <p>로그인 없이 <b>누구나</b> 볼 수 있게 열어 둔 파일은 없나요?</p>
     </div>
   </div>
   <img class="prop" src="${obj('docs')}" style="right:150px;bottom:40px;width:176px">`],

  // 3. 해 주는 일
  ['white', `<h2>사고가 나기 전에 세 가지를 알려 줍니다</h2>
   <div class="steps three">
     <div><img src="${obj('calc')}"><h3>얼마나</h3><p>내 계정이 해킹되면 개인정보가 몇 건 유출되는지 셉니다. 파일마다 개인정보가 든 줄 수를 더합니다.</p></div>
     <div><img src="${obj('folder')}"><h3>어디가</h3><p>필요 이상으로 여러 사람에게 열려 있는 파일을 찾습니다. 주소만 알면 로그인 없이 누구나 볼 수 있는 파일이 여기에 듭니다.</p></div>
     <div><img src="${obj('clipboard')}"><h3>무엇을</h3><p>어떤 파일을 지우고 닫아야 피해가 줄어드는지 알려 줍니다. 닫았다고 치고 다시 세어 본 뒤, 할 일을 문서로 정리합니다.</p></div>
   </div>
   <p class="wide">해킹을 완전히 막기는 어렵습니다. 그래서 Riscope는 해킹을 당해도 피해가 커지지 않게 하는 쪽을 봅니다.<br>내 계정으로 볼 수 있는 명단이 적으면, 유출되는 것도 적습니다.</p>`],

  // 4. 점검: 버튼 한 번
  ['mist', `<h2>버튼 한 번으로 내 드라이브를 점검합니다</h2>
   <div class="cols tight">
     ${fig(crop('01-check-sheet.png', 442, 183, 556, 535, 404, 'card'), 404,
       "<b>Riscope에서</b> '드라이브 점검 시작'을 누릅니다.")}
     ${fig(crop('17-scan-page.png', 0, 0, 560, 570, 404, 'card', 560), 404,
       '<b>구글에서</b> 내 계정으로 로그인하고 허용을 누르면, 구글이 내 계정 안에서 점검 프로그램을 돌리고 결과 파일을 내려 줍니다.')}
     <div class="col note stack">
       <h3>결과 파일을 올리면 끝</h3>
       <p>받은 결과 파일을 Riscope에 올립니다. 이 파일은 내 브라우저 안에서만 읽고 서버로 보내지 않습니다.</p>
       <h3>명단의 내용은 가져가지 않습니다</h3>
       <p>시연용 드라이브의 표 안에 다른 데서 안 쓰는 문구와 가짜 전화번호를 적어 두고, 결과 파일에 그 글자가 있는지 검사했습니다. 결과 파일에는 없었습니다.</p>
       <h3>원래 있던 파일은 고치지 않습니다</h3>
       <p>점검 프로그램의 코드는 저장소의 scan 폴더에 공개했습니다.</p>
     </div>
   </div>
   <p class="foot">${FAKE} 파일은 22개였습니다.</p>`],

  // 5. 얼마나
  ['white', `<h2>해킹되면 파일 16개, 개인정보 484건</h2>
   <div class="cols">
     ${fig(crop('03-rehearsal.png', 170, 66, 1100, 828, 600), 600,
       '블록 하나가 파일 하나입니다. 빨간색은 주민등록번호나 상담 기록처럼 유출되면 피해가 큰 파일이고, 높을수록 개인정보가 많이 든 파일입니다.')}
     ${fig(crop('04-breakdown.png', 442, 73, 556, 432, 496, 'card ring'), 496,
       "<b>어림한 숫자가 아닙니다.</b> 파일마다 개인정보가 몇 줄 들었는지 더한 값입니다. 화면에서 '계산 근거'를 누르면 어떤 파일에서 몇 건이 나왔는지 볼 수 있습니다.")}
   </div>
   <p class="foot">${FAKE}</p>`],

  // 6. AI
  ['white', `<h2>어떤 개인정보가 들었는지는 AI가 판단합니다</h2>
   <div class="cols">
     <div class="col w44">${crop('06-file.png', 442, 203, 556, 358, 486, 'card ring')}
       <p class="cap">'상담 기록' 파일을 눌렀을 때의 화면입니다. AI가 표 제목마다 무엇으로 읽었는지, 왜 그렇게 봤는지 적혀 있습니다.</p>
       <p class="cap"><b>AI가 읽는 것은 제목뿐입니다.</b> 점검 결과 파일에 든 파일 이름, 탭 이름, 표의 맨 윗줄 제목만 Claude에게 보냅니다. 명단에 적힌 실제 내용은 결과 파일에 처음부터 없습니다.</p>
     </div>
     <div class="col w56">
       <h3>표 제목은 사람마다 다르게 적습니다</h3>
       <table class="t big">
         <tr><th>표에 적힌 제목</th><th>AI의 판단</th><th>낱말 목록으로 찾으면</th></tr>
         <tr><td>보호자 HP</td><td>연락처</td><td>놓침</td></tr>
         <tr><td>수급 여부</td><td>가정 형편</td><td>놓침</td></tr>
         <tr><td>주민No</td><td>주민등록번호</td><td>놓침</td></tr>
         <tr><td>반 이름</td><td>개인정보 아님</td><td>'이름'으로 잘못 읽음</td></tr>
         <tr><td>은행나무반 인원</td><td>개인정보 아님</td><td>'계좌번호'로 잘못 읽음</td></tr>
       </table>
       <p>정답을 미리 정해 둔 표 제목 37개로 시험했습니다. '전화', '계좌' 같은 낱말이 들었는지 찾는 방식은 <b>16개</b>를 맞혔고, AI는 <b>36개</b>를 맞혔습니다.</p>
       <p class="small">낱말 목록이 틀리기 쉬운 제목을 일부러 많이 넣은 시험이라, 실제 드라이브에서는 차이가 이보다 작습니다. AI가 틀린 하나는 건강 조사표의 '특이사항'입니다.</p>
       <p class="small">AI는 여기 한 곳에만 씁니다. 몇 건인지, 누가 볼 수 있는지는 정해진 계산으로 세기 때문에 같은 결과 파일에서는 언제나 같은 숫자가 나옵니다. 화면 코드와 테스트는 Claude Code로 작성했습니다.</p>
     </div>
   </div>`],

  // 7. 어디가: 누구나 볼 수 있게 열어 둔 파일
  ['white', `<h2>주소만 알면 누구나 보는 파일 6개, 개인정보 182건</h2>
   <div class="cols">
     ${fig(crop('10-play-link.png', 170, 66, 1100, 828, 548), 548,
       '<b>닫기 전.</b> 파일 주소가 단체방에 한 번 퍼졌다고 해 봅니다. 로그인 없이 누구나 파일 6개를 볼 수 있고, 주민등록번호가 든 명단도 그 안에 있습니다.')}
     ${fig(crop('12-play-again.png', 170, 66, 1100, 828, 548), 548,
       '<b>명단 하나를 닫았다고 치고 다시.</b> 주민등록번호 명단은 더 이상 열리지 않고 182건이 148건이 됩니다. 실제로 닫기 전에 효과를 미리 확인합니다.')}
   </div>
   <p class="foot">해킹이 시작되는 '로그인을 다시 하라'는 메일도 훈련용으로 보여 줍니다. 속아서 누르면 훈련이었다고 알리고, 진짜였다면 몇 건이 유출됐을지 알려 줍니다. 실제 메일은 보내지 않습니다.</p>`],

  // 8. 무엇을: 해야 할 일을 적은 문서
  ['mist', `<h2>해야 할 일을 문서로 정리합니다</h2>
   <div class="cols">
     <div class="col">${crop('16-paper.png', 0, 0, 794, 752, 500, 'paper', 794)}</div>
     <div class="col note">
       <p>어떤 파일에 무엇이 들었고 왜 위험한지, 지워야 하는지 닫아야 하는지를 쉬운 말로 적습니다.</p>
       <p>닫아야 하는 파일에는 구글 드라이브에서 어떤 메뉴를 누르면 되는지까지 적습니다. 해킹 자체를 막는 방법(2단계 인증 켜기, 다른 사이트와 같은 비밀번호 바꾸기)도 함께 적습니다.</p>
       ${crop('14-report-close.png', 330, 126, 780, 300, 596, 'card')}
       <p class="cap">PDF로 저장해 담당자끼리 돌려 볼 수 있습니다. Riscope가 드라이브를 직접 바꾸지는 않습니다. 정리는 본인이 합니다.</p>
     </div>
   </div>`],

  // 9. 확인한 것과 아직 없는 것
  ['night', `<h2>확인한 것, 아직 없는 것</h2>
   <div class="cols last">
     <div class="col w33">
       <h3>확인한 것</h3>
       <p>실제 구글 계정에서 점검부터 결과 화면까지 끝까지 돌렸습니다. 시연 영상도 그 결과로 찍었습니다.</p>
       <p>자동 테스트는 앱 ${TESTS.app}건, 점검 프로그램 ${TESTS.scan}건이 모두 통과합니다.</p>
       <p>명단의 내용이 결과 파일에 들어가지 않는지, 표 안에 표시 문구를 심어 두고 검사했습니다.</p>
       <p>예시 데이터의 숫자는 앱과 따로 짠 계산 스크립트와 맞춰 봅니다.</p>
     </div>
     <div class="col w33">
       <h3>숫자가 뜻하는 것</h3>
       <p>"볼 수 있는 범위"를 센 것입니다. 누가 실제로 열어 봤다는 뜻이 아닙니다.</p>
       <p>건수는 표의 줄 수를 더한 것입니다. 같은 사람이 여러 파일에 있으면 여러 번 셉니다.</p>
       <p>위험도는 스스로 점검하기 위한 기준입니다. 법적 판단이 아닙니다.</p>
     </div>
     <div class="col w33">
       <h3>아직 없는 것</h3>
       <p>점검 프로그램은 아직 구글의 심사를 받기 전이라, 처음 허용할 때 '확인되지 않은 앱'이라는 안내가 나옵니다.</p>
       <p>AI 판단은 결과 파일에 따로 붙이는 단계입니다. 붙이지 않은 파일은 낱말 목록과 전화번호나 주민등록번호 같은 숫자 모양으로 판단합니다.</p>
       <p>실제 계정으로는 파일 22개짜리 시연용 드라이브 하나만 돌려 봤습니다.</p>
       <p>데스크톱 화면 전용입니다.</p>
     </div>
   </div>
   <div class="closing">
     <div class="brand">${markSvg(30, '#fff')}<span class="word">Riscope</span></div>
     <p>해킹을 당해도 피해가 커지지 않게<br>미리 확인하고, 미리 정리합니다</p>
   </div>
   ${linkRows
    ? `<div class="linkbox"><table class="t links">${linkRows}</table></div>`
    : `<img class="prop" src="${obj('toggle')}" style="right:92px;bottom:64px;width:230px">`}`],
];

const html = `<!doctype html><html lang="ko"><head><meta charset="utf-8"><style>
${font(400, 'Pretendard-Regular.otf')}${font(500, 'Pretendard-Medium.otf')}
${font(600, 'Pretendard-SemiBold.otf')}${font(700, 'Pretendard-Bold.otf')}
@page{size:1280px 720px;margin:0}
*{box-sizing:border-box}
html,body{margin:0;font-family:Pretendard,sans-serif;color:#000;-webkit-print-color-adjust:exact;word-break:keep-all}
.page{width:1280px;height:720px;padding:60px 72px 0;position:relative;overflow:hidden;page-break-after:always;background:#fff}
.page:last-child{page-break-after:auto}
.page.mist{background:#F5F5F7}
.page.night{background:#000;color:#fff}
.no{position:absolute;right:72px;bottom:28px;font-size:12px;color:#8E8E93}
h1{font-size:64px;line-height:1.18;letter-spacing:-2px;margin:0 0 24px;font-weight:700}
h2{font-size:38px;line-height:1.26;letter-spacing:-1.1px;margin:0 0 32px;font-weight:700}
h3{font-size:18px;letter-spacing:-.3px;margin:0 0 10px;font-weight:600}
p{font-size:16px;line-height:1.7;letter-spacing:-.15px;margin:0 0 14px;color:#48484A}
.night p{color:rgba(255,255,255,.72)}
p.small,p.foot{font-size:12.5px;color:#6E6E73;line-height:1.6}
p.foot{position:absolute;left:72px;bottom:28px;margin:0;max-width:900px}
p.list{line-height:2}
p.wide{max-width:980px;font-size:18px;margin-top:34px}
b{font-weight:700;color:#000}
.night b{color:#fff}
.cols{display:flex;gap:40px;align-items:flex-start}
.col{flex:0 0 auto}.w56{width:610px}.w44{width:486px}.w33{width:340px}
.note{flex:1 1 0;min-width:0}.note p{font-size:15.5px}
.shot{overflow:hidden;border-radius:24px;background:#DCD8CF}
.shot img{display:block}
.shot.card{border-radius:26px;background:#fff}
.shot.ring{box-shadow:0 0 0 1px rgba(0,0,0,.1)}
.shot.bare{border-radius:0;background:#000}
.prop{position:absolute}
.cover{position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center;padding-bottom:20px}
${wordCss}
.brand{display:flex;align-items:center;gap:9px;font-size:31px;margin-bottom:32px}
.lead{font-size:19px;line-height:1.7;color:#6E6E73;margin:0}
.by{position:absolute;bottom:34px;left:0;right:0;font-size:13px;color:#8E8E93;margin:0}
.facts p{font-size:21px;line-height:1.5;letter-spacing:-.4px;font-weight:500;color:#000;margin:0;padding:20px 0 22px;border-top:1px solid rgba(0,0,0,.12)}
.facts p:first-child{border-top:1.5px solid #000}
.steps{display:flex;border-top:1.5px solid #000}
.steps div{flex:1;padding:24px 26px 6px 0;margin-right:26px;border-right:1px solid rgba(0,0,0,.12)}
.steps div:last-child{border-right:0;margin-right:0;padding-right:0}
.steps img{display:block;height:104px;margin:0 0 16px -6px}
.steps h3{font-size:24px;letter-spacing:-.5px;margin-bottom:12px}
.steps p{font-size:15.5px}
.stack h3{margin-top:22px}.stack h3:first-child{margin-top:0}.stack p{font-size:15px;margin-bottom:0}
table.t{border-collapse:collapse;width:100%;margin-bottom:12px;border-top:1.5px solid #000}
.t th,.t td{font-size:13.5px;line-height:1.5;text-align:left;padding:10px 12px 10px 0;border-bottom:1px solid rgba(0,0,0,.12);vertical-align:top}
.t th{font-size:12.5px;color:#6E6E73;font-weight:600}
.t .r{text-align:right;font-variant-numeric:tabular-nums;white-space:nowrap}
.night table.t{border-top-color:#fff}
.night .t th,.night .t td{border-bottom-color:rgba(255,255,255,.18);color:#fff}
.night .t th{color:rgba(255,255,255,.6)}
.t.links{margin-top:22px}.t.links td{word-break:break-all}
.night h2{margin-bottom:26px}
.pair{gap:56px}.pair>p{flex:1 1 0}
p.cap{margin:14px 0 0;font-size:15.5px}
.under{margin-top:26px;padding-top:22px;border-top:1px solid rgba(255,255,255,.18)}
.last h3{font-size:21px;margin-bottom:16px;padding-top:20px;border-top:1.5px solid #fff}
.last p{font-size:15.5px;line-height:1.65;margin-bottom:13px}
.cols.tight{gap:32px}
.shot.paper{border-radius:5px;background:#fff;box-shadow:0 14px 44px rgba(0,0,0,.14)}
.t.big th,.t.big td{font-size:15px;padding:11px 14px 11px 0}
.t.big th{font-size:13px}
.t.big{margin-bottom:18px}
.col>p.cap+p.cap{margin-top:10px}
.note .shot{margin-top:20px}
.steps.three img{height:128px;margin-bottom:20px}
.steps.three div{padding-top:30px;padding-bottom:22px}
.steps.three h3{font-size:27px}
.steps.three p{font-size:16.5px}
.steps.three+p.wide{margin-top:44px;font-size:19px}
.facts p{font-size:23px;padding:24px 0 26px}
a{color:inherit;text-decoration:none}
.linkbox{position:absolute;right:72px;bottom:62px;width:548px}
.linkbox .t.links{margin:0}
.linkbox .t th{white-space:nowrap;width:104px;font-size:13px;padding:12px 12px 12px 0}
.linkbox .t td{white-space:nowrap;word-break:normal;font-size:14.5px;padding:12px 0}
.closing{position:absolute;left:72px;bottom:62px}
.closing .brand{font-size:25px;gap:8px;margin-bottom:18px}
.closing p{font-size:31px;line-height:1.42;letter-spacing:-.8px;font-weight:600;color:#fff;margin:0}
</style></head><body>
${pages.map(([bg, p], i) => `<section class="page ${bg}">${p}${i ? `<div class="no">Riscope ${i + 1}</div>` : ''}</section>`).join('\n')}
</body></html>`;

(async () => {
  fs.mkdirSync(path.dirname(OUT), { recursive: true });
  const tmp = path.join(ROOT, 'docs', '.intro.html');
  fs.writeFileSync(tmp, html);
  const { browser, page } = await launch({ width: 1280, height: 720 });
  await page.goto('file://' + tmp, { waitUntil: 'networkidle0' });
  await page.evaluate(() => document.fonts.ready);
  // PDF 용량을 낮춥니다. 소품은 보이는 폭의 2배로 줄이고, 캡처는 보이는 부분만 잘라 2.5배로 그립니다.
  await page.evaluate(async () => {
    const draw = (im, sx, sy, sw, sh, w, type, q) => {
      const c = document.createElement('canvas');
      c.width = Math.round(w);
      c.height = Math.round(w * sh / sw);
      const g = c.getContext('2d');
      g.imageSmoothingQuality = 'high';
      g.drawImage(im, sx, sy, sw, sh, 0, 0, c.width, c.height);
      return c.toDataURL(type, q);
    };
    for (const im of document.querySelectorAll('img.prop, .steps img')) {
      await im.decode();
      const w = im.getBoundingClientRect().width * 2;
      if (w >= im.naturalWidth) continue;
      im.src = draw(im, 0, 0, im.naturalWidth, im.naturalHeight, w, 'image/png');
      await im.decode();
    }
    for (const box of document.querySelectorAll('.shot')) {
      const im = box.querySelector('img');
      await im.decode();
      const b = box.getBoundingClientRect(), r = im.getBoundingClientRect();
      const k = im.naturalWidth / r.width;
      im.src = draw(im, (b.left - r.left) * k, (b.top - r.top) * k, b.width * k, b.height * k,
        Math.min(b.width * 2.5, b.width * k), 'image/jpeg', 0.93);
      im.style.cssText = 'width:100%;height:100%';
      await im.decode();
    }
  });
  await page.pdf({ path: OUT, width: '1280px', height: '720px', printBackground: true });
  if (process.argv.includes('--png')) {
    const n = await page.$$eval('.page', (els) => els.length);
    for (let i = 0; i < n; i++) {
      const el = (await page.$$('.page'))[i];
      await el.screenshot({ path: path.join(ROOT, 'docs', `.intro-${i + 1}.png`) });
    }
  }
  await browser.close();
  fs.unlinkSync(tmp);
  console.log(OUT, (fs.statSync(OUT).size / 1e6).toFixed(1) + 'MB');
})().catch((e) => { console.error(e); process.exit(1); });
