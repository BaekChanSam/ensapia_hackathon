// 가상의 작은 학원 드라이브를 스캔 스크립트에 그대로 통과시켜 예시 스캔 파일을 만듭니다.
// 앱의 "예시 스캔 파일로 보기"와 시연 영상이 이 파일을 씁니다. 사람도 학원도 모두 꾸며 낸 것입니다.
// 지난주에 한 번, 오늘 한 번 스캔한 것으로 해서 "지난 스캔 이후 달라진 것"도 들어갑니다.
// 실행: node scan/example/make-example.js
const fs = require('node:fs');
const path = require('node:path');
const scan = require('../riscope-scan.js');
const { fakeDrive, fakeClock, SHEET, FOLDER } = require('../test/fake-drive.js');

const D = 'saebom.example';
const me = `director@${D}`;
const teacher1 = `teacher1@${D}`;
const teachers = `teachers@${D}`;
const tax = 'kim@taxoffice.example.com';
const leftTeacher = 'jiwoo.park1990@gmail.com';
const designer = 'studio.hana@gmail.com';
const driver = 'driver.lee@gmail.com';
const NAMES = { [me]: '새봄수학 원장', [teacher1]: '박서연', [tax]: '김 세무사', [leftTeacher]: '박지우', [designer]: '스튜디오 하나', [driver]: '이 기사' };

const owner = { id: 'u:' + me, type: 'user', role: 'owner', emailAddress: me, displayName: NAMES[me] };
const u = (email, role = 'reader', extra = {}) => ({ id: 'u:' + email, type: 'user', role, emailAddress: email, displayName: NAMES[email], ...extra });
const g = (email, role = 'reader') => ({ id: 'g:' + email, type: 'group', role, emailAddress: email, displayName: '강사 전체' });
const link = (role = 'reader') => ({ id: 'anyoneWithLink', type: 'anyone', role, allowFileDiscovery: false });
const domain = (role = 'reader') => ({ id: 'd:' + D, type: 'domain', role, domain: D, allowFileDiscovery: false });

/** 열 이름에 어울리는 꾸며 낸 값. 스캔 결과에는 남지 않습니다. */
function value(column, i) {
  if (/주민/.test(column)) return `90${String((i % 12) + 1).padStart(2, '0')}15-2${String(100000 + i)}`;
  if (/연락처|휴대폰/.test(column)) return `010-55${String(10 + (i % 80))}-${String(1000 + i)}`;
  if (/계좌/.test(column)) return `110-${String(200 + (i % 700))}-${String(100000 + i)}`;
  if (/메모/.test(column)) return i % 3 ? `주민 8${i % 10}0412-1${String(200000 + i)}` : '';
  if (/이름|성명|보호자명/.test(column)) return `학생${i}`;
  if (/주소/.test(column)) return `성남시 수정구 ${i}길`;
  return `값${i}`;
}
const tab = (title, columns, n) => ({ title, rows: [columns, ...Array.from({ length: n }, (_, i) => columns.map((c) => value(c, i)))] });
const sheet = (id, name, modified, parent, permissions, tabs) =>
  ({ id, name, mimeType: SHEET, modified: modified + 'T09:00:00Z', parent, permissions, tabs });
const other = (id, name, mimeType, modified, parent, permissions, extra = {}) =>
  ({ id, name, mimeType, modified: modified + 'T09:00:00Z', parent, permissions, ...extra });

/** 오늘의 드라이브. */
const today = () => [
  other('fo1', '원생 관리', FOLDER, '2026-11-30', null, [owner, domain()]),
  other('fo2', '강사 자료', FOLDER, '2025-03-02', null, [owner, u(leftTeacher, 'writer')]),
  other('fo3', '수업 자료', FOLDER, '2026-11-30', null, [owner, g(teachers, 'writer')]),
  other('fo4', '원생 사진', FOLDER, '2026-06-15', null, [owner, u(designer, 'writer')]),

  sheet('f01', '2026 원생 명단', '2026-11-28', 'fo1', [owner, domain(), link(), u(designer)],
    [tab('재원생', ['이름', '학년', '학교', '학부모 연락처', '주소'], 186)]),
  sheet('f02', '상담 기록', '2026-11-30', 'fo1', [owner, domain(), g(teachers, 'writer')],
    [tab('상담', ['상담일', '이름', '보호자명', '상담 내용', '건강 특이사항(알레르기 등)'], 94)]),
  sheet('f03', '수강료 납부 내역', '2026-11-25', null, [owner, u(tax, 'writer'), u(teacher1)],
    [tab('11월', ['이름', '학부모 연락처', '입금 계좌', '금액', '납부일'], 171), tab('10월', ['이름', '입금 계좌', '금액'], 168)]),
  sheet('f04', '겨울방학 특강 신청 (응답)', '2026-12-02', null, [owner, link(), g(teachers)],
    [tab('설문지 응답 시트1', ['타임스탬프', '학생 이름', '학년', '학부모 휴대폰', '희망 반'], 63)]),
  sheet('f05', '강사 인사 기록', '2025-02-10', 'fo2', [owner, u(leftTeacher, 'writer'), u(tax)],
    [tab('강사', ['성명', '주민등록번호', '주소', '급여 계좌', '입사일'], 9)]),
  sheet('f06', '차량 운행 명단', '2026-11-20', null, [owner, g(teachers), u(driver, 'reader', { expirationTime: '2026-12-31T15:00:00Z' })],
    [tab('노선', ['학생 이름', '탑승 위치', '학부모 연락처'], 48)]),
  sheet('f07', '2024 여름 캠프 참가자', '2024-08-30', null, [owner, link(), u(designer, 'writer')],
    [tab('참가자', ['이름', '생년월일', '보호자 연락처', '복용 중인 약'], 41)]),
  sheet('f08', '모의고사 성적', '2026-11-18', 'fo3', [owner, g(teachers, 'writer')],
    [tab('11월', ['이름', '학년', '수학', '석차'], 152)]),
  sheet('f09', '시간표', '2026-11-29', 'fo1', [owner, domain()], [tab('겨울', ['요일', '교시', '반', '강사'], 40)]),
  sheet('f10', '교재 재고', '2026-10-02', 'fo3', [owner, g(teachers, 'writer')], [tab('재고', ['교재명', '수량', '단가'], 35)]),
  // 열 이름만 보면 평범한 메모지만, 값을 보면 주민등록번호가 적혀 있습니다.
  sheet('f19', '강사 계약 메모', '2025-03-05', 'fo2', [owner, u(leftTeacher, 'writer')],
    [tab('계약', ['성명', '계약 기간', '메모'], 9)]),

  other('f11', '학부모 단톡방 안내문', 'application/vnd.google-apps.document', '2026-09-01', null, [owner, link()]),
  other('f12', '강사 신분증 사본', 'application/pdf', '2025-03-02', 'fo2', [owner, u(leftTeacher, 'writer'), u(tax)]),
  other('f13', '설명회 포스터', 'image/png', '2026-11-01', 'fo4', [owner, link(), u(designer, 'writer')]),
  other('f16', '학원 운영 매뉴얼', 'application/vnd.google-apps.document', '2026-03-10', 'fo1', [owner, domain()]),
  other('f17', '퇴원생 명단.xlsx', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', '2025-12-30', null, [owner, u(leftTeacher)]),
  other('f18', '보충수업 출석.csv', 'text/csv', '2026-11-27', 'fo3', [owner, g(teachers, 'writer')],
    { csv: '날짜,학생 이름,출석\n' + Array.from({ length: 220 }, (_, i) => `2026-11-27,학생${i},O\n`).join('') }),
];

/** 지난주의 드라이브: 특강 신청서가 아직 없고, 캠프 명단은 디자이너에게 열리기 전이며, 세무사는 보기 권한이었습니다. */
function lastWeek() {
  const files = today().filter((f) => f.id !== 'f04');
  const of = (id) => files.find((f) => f.id === id);
  of('f07').permissions = of('f07').permissions.filter((p) => p.emailAddress !== designer);
  of('f03').permissions = of('f03').permissions.map((p) => (p.emailAddress === tax ? { ...p, role: 'reader' } : p));
  of('f06').permissions.push(u(tax));
  return files;
}

const L = scan.RISCOPE_LIMITS;
const drive = fakeDrive({ me, name: NAMES[me], files: lastWeek() });
scan.scanOnce(drive, fakeClock(0, Date.UTC(2026, 10, 29, 5, 0, 0)), L);
drive.files.splice(0, drive.files.length, ...today());
const now = scan.scanOnce(fakeDrive({ me, name: NAMES[me], files: today(), saved: drive.saved }), fakeClock(0, Date.UTC(2026, 11, 6, 5, 0, 0)), L);

const out = path.join(__dirname, '..', '..', 'assets', 'data', 'scan_example.json');
fs.writeFileSync(out, JSON.stringify(now.result, null, 1) + '\n');
console.log(path.relative(process.cwd(), out));
console.log(now.message.split('\n')[0]);
