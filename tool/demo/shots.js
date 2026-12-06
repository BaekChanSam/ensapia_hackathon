// 소개 자료와 README 에 넣을 화면 캡처를 docs/screenshots 에 만듭니다.
// 실행: (프로젝트 루트에서) flutter build web --release --no-web-resources-cdn
//       cd tool/demo && npm install && node shots.js
const fs = require('fs');
const path = require('path');
const { ROOT, serve, launch, open, locate, sleep, wheel } = require('./lib');

const OUT = path.join(ROOT, 'docs', 'screenshots');

(async () => {
  fs.rmSync(OUT, { recursive: true, force: true });
  fs.mkdirSync(OUT, { recursive: true });
  const server = await serve();
  const { browser, page } = await launch({ width: 1440, height: 900, scale: 2 });
  const shot = async (name) => {
    // 3D 그림이 뜨고 숫자와 블록의 움직임이 끝날 때까지 기다립니다.
    await sleep(1400);
    await page.screenshot({ path: path.join(OUT, name) });
    console.log(name);
  };
  const click = async (text, opt) => {
    const b = await locate(page, text, opt);
    await page.mouse.click(b.cx, b.cy);
    // 말풍선이 마우스 밑의 블록으로 바뀌지 않게 빈 자리로 옮겨 둡니다.
    await page.mouse.move(8, 400);
    await sleep(700);
  };

  // 1. 첫 화면
  await open(page, `${server.url}/`);
  await shot('01-hero.png');

  // 2~3. 노출이 가장 큰 계정의 리허설, 계정 고르기
  await open(page, `${server.url}/?section=rehearsal`);
  await shot('02-rehearsal.png');
  await click('계정 바꾸기', { exact: false });
  await shot('03-accounts.png');
  await click('취소');

  // 4. 계산 근거
  await click('계산 근거');
  await shot('04-breakdown.png');
  await click('완료');

  // 5~6. 정리 후보를 회수한 뒤, 그 아래의 목록
  await click('정리 후보 3건 모두 회수');
  await shot('05-cleanup.png');
  await wheel(page, 640);
  await shot('06-lists.png');

  // 7~8. 영상 외주 업체 계정: 회수 전과 후
  await open(page, `${server.url}/?account=a11`);
  await shot('07-vendor.png');
  await click('정리 후보 3건 모두 회수');
  await shot('08-vendor-cleanup.png');

  // 9~10. 훈련 메일과 결과
  await open(page, `${server.url}/?account=a11&section=training`);
  await shot('09-training-mail.png');
  await click('계정 다시 확인하기');
  await shot('10-training-result.png');

  // 11~13. 조직 전체: 회수 전, 후, 그 아래의 목록
  await open(page, `${server.url}/?section=org`);
  await shot('11-org.png');
  await open(page, `${server.url}/?section=org&cleanup=1`);
  await shot('12-org-cleanup.png');
  await wheel(page, 760);
  await shot('13-org-lists.png');

  // 14~15. 계산 기준, 자료 40개의 분류
  await open(page, `${server.url}/?section=basis`);
  await shot('14-basis.png');
  await click('개인정보 종류는 누가 분류했나요?');
  await click('자료 40개의 분류 보기');
  await shot('15-classification.png');

  // 16. 리포트
  await open(page, `${server.url}/?account=a11&cleanup=1&section=report&mail=clicked`);
  await shot('16-report.png');

  await browser.close();
  server.close();
})().catch((e) => { console.error(e); process.exit(1); });
