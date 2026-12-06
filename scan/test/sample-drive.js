// 시험에 쓰는 작은 드라이브. 꾸며 낸 축제 운영위원회입니다.
const { SHEET, FOLDER } = require('./fake-drive.js');

const me = 'lead@festa.example.org';
const owner = { id: 'u-lead', type: 'user', role: 'owner', emailAddress: 'Lead@festa.example.org', displayName: '김하늘' };
const vendor = { id: 'u-vendor', type: 'user', role: 'writer', emailAddress: 'editor@vendor.example.com', displayName: '스튜디오 온' };
const link = { id: 'anyoneWithLink', type: 'anyone', role: 'reader', allowFileDiscovery: false };

/** 표본 행을 만듭니다. 값은 결과에 남으면 안 되는 것들입니다. */
const people = (n) => Array.from({ length: n }, (_, i) => [
  '2026. 5. 1', `참가자${i}`, `010-1234-${String(1000 + i)}`, `guardian${i}@mail.example`, i % 2 ? `90010${i % 10}-1234567` : '']);

const files = () => [
  { id: 'folder1', name: '2026 봄축제', mimeType: FOLDER, modified: '2026-05-01T00:00:00Z', permissions: [owner, vendor] },
  { id: 's1', name: '참가 신청 응답', mimeType: SHEET, modified: '2026-05-20T00:00:00Z', parent: 'folder1',
    permissions: [owner, link, vendor,
      { id: 'u-temp', type: 'user', role: 'reader', emailAddress: 'temp@festa.example.org', expirationTime: '2026-12-31T00:00:00Z' }],
    tabs: [
      { title: '응답', rows: [[], ['타임스탬프', '이름', '연락처', ' 보호자 메일 ', '비고'], ...people(40), [], ['', '끝']] },
      { title: "정산'메모", hidden: true, rows: [['항목', '금액'], ['', '', '', '합계']] },
    ] },
  { id: 'x1', name: '바로가기', mimeType: 'application/vnd.google-apps.shortcut' },
  { id: 'sd1', name: '공유 드라이브 문서', mimeType: 'application/vnd.google-apps.document', driveId: 'D1',
    drivePermissions: [
      { id: 'g-staff', type: 'group', role: 'writer', emailAddress: 'Staff@festa.example.org' },
      { id: 'u-old', type: 'user', role: 'reader', emailAddress: 'old@vendor.example.com', deleted: true }] },
  { id: 's2', name: '남의 시트', mimeType: SHEET, modified: '2026-01-01T00:00:00Z', canShare: false, owner: 'other@festa.example.org' },
  { id: 'c1', name: '명단.csv', mimeType: 'text/csv', modified: '2026-03-01T00:00:00Z', permissions: [owner],
    csv: '﻿"이름, 성",학번,"메모 ""비밀"""\r\n김,2026001,"줄\n바꿈"\r\n이,2026002,\r\n' },
  { id: 'e1', name: '정산.xlsx', mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', permissions: [owner] },
  { id: 'p1', name: '포스터.png', mimeType: 'image/png', parent: 'folder1', permissions: [owner, vendor] },
];

module.exports = { me, owner, vendor, link, files };
