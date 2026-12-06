// 소개 PDF(submission/Riscope_소개서.pdf)를 만듭니다.
// 화면 캡처는 docs/screenshots 에서, 링크는 docs/links.json 에서 읽습니다.
// 실행: cd tool/demo && node shots.js && node pdf.js
const fs = require('fs');
const path = require('path');
const { ROOT, launch, markSvg, wordCss } = require('./lib');

const SHOTS = path.join(ROOT, 'docs', 'screenshots');
const FONTS = path.join(ROOT, 'assets', 'fonts');
const OUT = path.join(ROOT, 'submission', 'Riscope_소개서.pdf');
const links = JSON.parse(fs.readFileSync(path.join(ROOT, 'docs', 'links.json'), 'utf8'));

// 그림은 쪽에 넣은 뒤 보이는 부분만, 보이는 크기에 맞춰 다시 그립니다.
// 캔버스에서 읽을 수 있도록 data URL 로 넣습니다.
const img = (name) => 'data:image/png;base64,' + fs.readFileSync(path.join(SHOTS, name)).toString('base64');
const font = (w, file) =>
  `@font-face{font-family:Pretendard;font-weight:${w};src:url("file://${path.join(FONTS, file)}")}`;

const obj = (name) => 'data:image/png;base64,' +
  fs.readFileSync(path.join(ROOT, 'assets', 'objects', name + '.png')).toString('base64');

/** 캡처의 일부만 잘라 보여 줍니다. 좌표는 1440x900 기준입니다. */
const crop = (name, x, y, w, h, showW, cls = '') => {
  const k = showW / w;
  return `<div class="shot ${cls}" style="width:${showW}px;height:${Math.round(h * k)}px">
    <img src="${img(name)}" style="width:${1440 * k}px;margin-left:${-x * k}px;margin-top:${-y * k}px"></div>`;
};

const linkRows = [
  ['데모', links.demo], ['코드 저장소', links.repo], ['시연 영상', links.video],
].filter(([, v]) => v).map(([k, v]) => `<tr><th>${k}</th><td>${v}</td></tr>`).join('');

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
     <h1>계정 하나가 탈취되면<br>어디까지 열릴까요</h1>
     <p class="lead">어떤 자료가 열리는지, 권한을 정리하면 그 범위가<br>얼마나 줄어드는지를 사고가 나기 전에 계산하는<br>데이터 유출 리허설입니다.</p>
     <p class="by">개발 트랙 제출 자료, 2026년 12월, 백찬샘</p>
   </div>`],

  // 2. 문제
  ['white', `<h2>행사는 5월 22일에 끝났습니다.<br>12월에도 권한은 그대로입니다.</h2>
   <div class="cols">
     <div class="col w56">
       <p>봄축제 운영위원회는 축제를 준비하면서 참가 신청자 명단, 보험 가입 명단, 현장 사진을 서로에게, 그리고 외주 업체에 열어 주었습니다. 축제가 끝난 뒤 그 권한을 거둔 사람은 없습니다.</p>
       <p>이런 조직에는 보안 담당자가 없습니다. 그래서 "우리 계정 하나가 탈취되면 어디까지 열리는가"라는 질문에 답할 사람도, 도구도 없습니다.</p>
       <p>모의 피싱 훈련은 누가 링크를 눌렀는지에서 끝나고, 권한 분석 도구는 큰 기업을 대상으로 합니다. 그 사이에 있는 작은 조직이 Riscope의 대상입니다.</p>
     </div>
     <div class="col w44 facts">
       <p>행사가 끝난 지 <b>195일</b>이 지났습니다.</p>
       <p>일이 끝났는데 남아 있는 권한이 전체 69건 중 <b>16건</b>입니다.</p>
       <p>납품을 마친 영상 외주 업체 계정으로 지금도 개인정보 레코드 <b>2,090건</b>이 열립니다.</p>
     </div>
   </div>
   <img class="prop" src="${obj('calendar')}" style="right:176px;bottom:50px;width:204px">
   <p class="foot">한빛대학교 봄축제 운영위원회는 꾸며 낸 조직입니다. 이 자료의 모든 숫자는 데모에 들어 있는 가상 데이터에서 나왔습니다.</p>`],

  // 3. 해결
  ['white', `<h2>리허설 한 번은 네 단계입니다</h2>
   <div class="steps">
     <div><img src="${obj('folder')}"><h3>노출 범위</h3><p>계정 하나를 골라 그 계정으로 열리는 자료, 개인정보 종류, 민감 등급을 봅니다. 숫자마다 계산 근거가 붙어 있습니다.</p></div>
     <div><img src="${obj('toggle')}"><h3>권한 정리</h3><p>오래된 권한을 꺼 봅니다. 같은 사고 가정에서 범위가 얼마나 줄어드는지 바로 다시 계산합니다.</p></div>
     <div><img src="${obj('mail')}"><h3>훈련 메일</h3><p>직원이 가짜 공유 알림 메일을 받습니다. 링크를 누르든 신고하든, 그 계정으로 열리는 범위를 바로 보여 줍니다.</p></div>
     <div><img src="${obj('clipboard')}"><h3>리포트</h3><p>정리 전과 후를 한 장으로 모읍니다. 글자로 복사해 메신저나 메일에 붙일 수 있습니다.</p></div>
   </div>
   <p class="wide">직원이 훈련을 잘 마쳐도 과도한 권한은 그대로 남습니다. 반대로 직원이 같은 실수를 해도 권한이 정리돼 있으면 열리는 범위는 작습니다. 그래서 직원의 선택과 관리자의 권한 정리를 한 장의 화면에 이어 붙였습니다.</p>`],

  // 4. 노출 범위
  ['white', `<h2>외주 업체 계정 하나로 열리는 자료 4개,<br>개인정보 2,090건</h2>
   <div class="cols">
     <div class="col">${crop('07-vendor.png', 170, 66, 1100, 834, 664)}</div>
     <div class="col note">
       <p>제목 문장 안의 계정 이름을 눌러, 탈취됐다고 볼 계정을 고릅니다.</p>
       <p>자료 40개가 블록 하나씩입니다. 이 계정으로 열리는 블록에만 색이 들어옵니다. 색은 민감 등급이고 높이는 레코드 수입니다.</p>
       <p>이 계정은 외부 협력 그룹 권한 2건과 개인 권한 2건으로 자료 4개에 닿습니다.</p>
       <p>계산 근거를 누르면 더한 식이 나옵니다.<br><b>1,240 + 820 + 15 + 15 = 2,090건</b></p>
     </div>
   </div>
   <img class="prop" src="${obj('card')}" style="right:92px;bottom:52px;width:176px">`],

  // 5. 권한 정리
  ['white', `<h2>남은 권한 3건을 회수하면<br>2,090건이 15건이 됩니다</h2>
   <div class="cols">
     <div class="col">${crop('08-vendor-cleanup.png', 170, 66, 1100, 834, 664)}</div>
     <div class="col note">
       <p>회수한 권한은 세 건입니다.</p>
       <p class="list">참가 신청자 명단 (문자 발송 대행 때 공유)<br>현장 사진 원본 (하이라이트 영상 제작용)<br>홍보 영상 원본 (편집용 원본 전달)</p>
       <p>작업 폴더 하나만 남고, 닫힌 블록은 색이 빠져 회색으로 돌아갑니다.</p>
       <p>권한 하나를 꺼도 다른 길이 남아 있으면 자료는 계속 열립니다. 그때는 어느 길이 남았는지 알려 줍니다.</p>
     </div>
   </div>
   <img class="prop" src="${obj('key')}" style="right:96px;bottom:50px;width:184px">`],

  // 6. 훈련 메일
  ['mist', `<h2>훈련 메일: 눌렀다는 사실보다<br>열리는 범위를 보여 줍니다</h2>
   <div class="cols">
     <div class="col">${crop('09-training-mail.png', 670, 134, 606, 452, 392, 'card')}</div>
     <div class="col">${crop('10-training-result.png', 670, 134, 606, 452, 392, 'card')}</div>
     <div class="col note">
       <p>영상 외주 업체 계정에 "접근 권한이 오늘 만료됩니다"라는 메일이 옵니다.</p>
       <p>버튼을 누르면 훈련이었다고 알리고, 같은 메일로 계정이 실제로 탈취될 때 열리는 자료 4개와 개인정보 2,090건을 보여 줍니다.</p>
       <p>신고를 골라도 같은 범위를 보여 줍니다. 훈련을 잘 마쳐도 계정에 붙은 권한은 그대로이기 때문입니다.</p>
       <p>화면 안에서만 동작합니다. 실제 메일을 보내지 않고 선택을 밖으로 전송하지 않습니다.</p>
     </div>
   </div>
   <img class="prop" src="${obj('mail')}" style="left:372px;top:444px;width:224px">`],

  // 7. 조직 전체: 정리 전과 후를 나란히
  ['night', `<h2>계정 12개를 하나씩 탈취됐다고 보고<br>같은 계산을 돌립니다</h2>
   <div class="cols pair">
     <div class="col">${crop('11-org.png', 250, 372, 920, 460, 540, 'bare')}
       <p class="cap"><b>정리 전.</b> 계정 하나가 탈취되면 평균 3,610건이 열립니다.</p></div>
     <div class="col">${crop('12-org-cleanup.png', 250, 399, 920, 460, 540, 'bare')}
       <p class="cap"><b>정리 후보 16건을 모두 회수한 뒤.</b> 평균 1,231건으로 줄어듭니다.</p></div>
   </div>
   <div class="cols pair under">
     <p>블록 하나가 자료 하나입니다. 더 많은 계정이 열 수 있는 자료일수록 밝습니다. 권한을 회수하면 그 자료에 닿는 계정이 줄어 블록이 어두워집니다.</p>
     <p>먼저 회수할 권한 1번은 참가 신청자 명단을 전체 운영위원 그룹에 연 권한입니다. 이 한 건을 회수하면 계정 10개에서 명단이 닫힙니다.</p>
   </div>
   <img class="prop" src="${obj('lock')}" style="right:78px;top:30px;width:132px">`],

  // 8. AI
  ['white', `<h2>AI를 쓴 곳과 쓰지 않은 곳</h2>
   <div class="cols">
     <div class="col w56 stack">
       <h3>AI가 한 일</h3>
       <p>자료 40개의 열 이름을 Claude가 미리 읽고 개인정보 종류와 근거 문장을 적었습니다. "알레르기 여부"를 건강 정보로, "사업자등록번호"를 개인정보가 아닌 법인 정보로 가른 것이 그 예입니다. 화면 코드와 검산 스크립트는 Claude Code로 작성했습니다.</p>
       <h3>규칙이 한 일</h3>
       <p>민감 등급, 노출 범위, 정리 우선순위는 고정된 규칙과 집합 계산으로 냅니다. 앱은 실행 중에 AI를 부르지 않습니다. 같은 권한 표에서는 언제나 같은 숫자가 나오고, API 키가 필요 없으며, 자료가 밖으로 나가지 않습니다.</p>
       <h3>둘을 맞춰 보는 장치</h3>
       <p>같은 열 이름에서 낱말 21개를 찾는 키워드 규칙으로 AI 분류를 한 번 더 확인합니다. 지금 데이터에서는 40개가 모두 일치합니다. 둘이 다른 자료는 "검토 필요"로 표시해 사람이 보게 합니다.</p>
     </div>
     <div class="col">${crop('15-classification.png', 400, 66, 640, 700, 470, 'card ring')}</div>
   </div>
   <img class="prop" src="${obj('lens')}" style="left:560px;bottom:22px;width:216px">`],

  // 9. 검증
  ['white', `<h2>숫자는 세 가지 방법으로 맞춰 봤습니다</h2>
   <div class="cols">
     <div class="col w56">
       <table class="t">
         <tr><th>계정</th><th>고른 이유</th><th class="r">스크립트</th><th class="r">앱</th><th class="r">정리 후</th></tr>
         <tr><td>김하늘, 위원장</td><td>권한이 가장 넓은 임원</td><td class="r">22</td><td class="r">22</td><td class="r">20 / 20</td></tr>
         <tr><td>송태민, 전년도 위원장</td><td>임기 뒤 권한이 남은 계정</td><td class="r">15</td><td class="r">15</td><td class="r">10 / 10</td></tr>
         <tr><td>스튜디오 온, 외주 업체</td><td>그룹과 개인 권한이 섞인 외부 계정</td><td class="r">4</td><td class="r">4</td><td class="r">1 / 1</td></tr>
       </table>
       <p class="small">열 수 있는 자료 수. "스크립트"는 앱과 별개로 짠 Python 계산, "앱"은 화면이 쓰는 Dart 계산입니다.</p>
       <p><b>별도 스크립트.</b> 노출 범위, 조직 평균, 정리 우선순위 16건을 Python으로 따로 계산해 앱 결과와 대조합니다.</p>
       <p><b>손 검산.</b> 김하늘과 스튜디오 온 두 계정은 권한 표를 한 줄씩 따라가 직접 더했습니다.</p>
       <p><b>자동 테스트 ${links.tests || 39}건.</b> 계산 19건과 화면 흐름 20건이 모두 통과합니다.</p>
     </div>
     <div class="col w44">
       <table class="t">
         <tr><th></th><th>말하는 것</th><th>말하지 않는 것</th></tr>
         <tr><td>노출 범위</td><td>권한 표에서 확인되는 자료와 건수</td><td>실제 열람이나 반출이 있었다</td></tr>
         <tr><td>훈련 메일</td><td>그 상황에서 링크를 골랐다</td><td>계정이 탈취됐다</td></tr>
         <tr><td>권한 회수</td><td>같은 가정에서 줄어든 범위</td><td>사고가 예방됐다</td></tr>
         <tr><td>레코드 수</td><td>자료의 행 수 합계</td><td>피해자 수</td></tr>
         <tr><td>민감 등급</td><td>자체 점검 기준</td><td>법적 판단</td></tr>
       </table>
       <p class="small">Python과 Dart 계산은 같은 규칙을 보고 만들었습니다. 규칙 자체가 틀리면 둘이 같은 숫자를 낼 수 있어 손 검산을 따로 했습니다.</p>
     </div>
   </div>
   <img class="prop" src="${obj('calc')}" style="right:96px;bottom:44px;width:156px">`],

  // 10. 구성과 한계
  ['night', `<h2>지금 있는 것과 아직 없는 것</h2>
   <div class="cols last">
     <div class="col w33">
       <h3>지금 있는 것</h3>
       <p class="list">Flutter Web 앱 하나, 외부 패키지 없음<br>가상 조직 데이터: 계정 12, 자료 40, 권한 69<br>한 장으로 이어지는 화면: 리허설, 훈련 메일, 조직 전체, 계산 기준, 리포트<br>Blender로 만든 3D 블록 무대 위에 권한 상태를 겹쳐 그리는 화면<br>자동 테스트 39건</p>
     </div>
     <div class="col w33">
       <h3>아직 없는 것</h3>
       <p class="list">Google Workspace 같은 실제 권한 표 연동<br>실제 훈련 메일 발송과 선택 기록<br>올린 문서를 그 자리에서 분류하는 기능<br>그룹에서 사람을 빼는 방식의 정리<br>휴대폰 화면 (지금은 데스크톱 전용)</p>
     </div>
     <div class="col w33">
       <h3>다음에 할 일</h3>
       <p>교내 조직 한 곳의 승인을 받아 실제 권한 표로 같은 계산을 돌려 보는 것입니다.</p>
       ${linkRows ? `<table class="t links">${linkRows}</table>` : ''}
     </div>
   </div>
   <img class="prop" src="${obj('toggle')}" style="right:84px;bottom:56px;width:250px">
   <img class="prop" src="${obj('sheet')}" style="right:352px;bottom:34px;width:170px">`],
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
.last h3{font-size:21px;margin-bottom:14px;padding-top:20px;border-top:1.5px solid #fff}
.last p{font-size:17px}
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
