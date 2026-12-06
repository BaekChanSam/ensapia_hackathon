// 가짜 드라이브로 스캔을 돌려 앱 테스트가 읽는 결과 파일을 만듭니다.
// 스크립트와 앱이 같은 파일 형식을 쓰는지 확인하는 용도입니다.
// 실행: node scan/test/make-fixture.js
const fs = require('node:fs');
const path = require('node:path');
const scan = require('../riscope-scan.js');
const { fakeDrive, fakeClock } = require('./fake-drive.js');
const sample = require('./sample-drive.js');

const drive = fakeDrive({ me: sample.me, name: '김하늘', files: sample.files() });
const result = scan.runScan(drive, fakeClock(), scan.RISCOPE_LIMITS).result;
const out = path.join(__dirname, '..', '..', 'test', 'fixtures', 'scan_sample.json');
fs.writeFileSync(out, JSON.stringify(result, null, 2) + '\n');
console.log(path.relative(process.cwd(), out));
