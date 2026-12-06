// 스캔 스크립트를 시험하는 가짜 구글 드라이브.
// 스크립트가 부르는 Drive·Sheets 주소에, 실제 구글과 같은 모양으로 답합니다.
// scan.test.js, make-fixture.js, example/make-example.js 가 같이 씁니다.

const SHEET = 'application/vnd.google-apps.spreadsheet';
const FOLDER = 'application/vnd.google-apps.folder';
const ok = (body) => ({ code: 200, text: JSON.stringify(body) });

/**
 * @param opt.me        스캔하는 계정의 이메일
 * @param opt.files     [{id, name, mimeType, modified, parent, permissions, canShare, driveId,
 *                        drivePermissions, tabs: [{title, hidden, frozen, chart, rows}], csv}]
 * @param opt.pageSize  목록 한 쪽의 파일 수
 */
function fakeDrive(opt) {
  const files = opt.files;
  const byId = Object.fromEntries(files.map((f) => [f.id, f]));
  const saved = opt.saved || []; // 스크립트가 올린 파일: {id, name, body, trashed}
  const calls = [];
  const faults = []; // {re, res, times}: 주소가 맞으면 정해 둔 답을 times 번 돌려줍니다
  let made = 0;

  const listed = (f) => {
    const o = { id: f.id, name: f.name, mimeType: f.mimeType, modifiedTime: f.modified || undefined,
      createdTime: f.created || '2024-03-01T09:00:00Z', webViewLink: `https://drive.google.com/open?id=${f.id}`,
      owners: [{ emailAddress: f.owner || opt.me }], capabilities: { canShare: f.canShare !== false } };
    if (f.parent) o.parents = [f.parent];
    if (f.driveId) o.driveId = f.driveId;
    else if (f.canShare !== false) o.permissions = f.permissions || [];
    if (f.csv !== undefined) o.size = String(Buffer.byteLength(f.csv));
    return o;
  };

  /** Sheets 는 뒤쪽의 빈 칸과 빈 행을 빼고 돌려줍니다. */
  const trimmed = (rows) => {
    const out = rows.map((r) => { const c = r.slice(); while (c.length && String(c[c.length - 1]) === '') c.pop(); return c; });
    while (out.length && !out[out.length - 1].length) out.pop();
    return out;
  };
  const column = (letters) => [...letters].reduce((n, c) => n * 26 + c.charCodeAt(0) - 64, 0) - 1;
  const range = (file, spec) => {
    const m = spec.match(/^'(.*)'!(.+)$/);
    const tab = file.tabs.find((t) => t.title === m[1].replace(/''/g, "'"));
    if (tab.chart) return null; // 차트만 있는 탭에는 값을 물을 수 없습니다
    const cols = m[2].match(/^([A-Z]+):([A-Z]+)$/);
    const rows = cols ? tab.rows.map((r) => r.slice(column(cols[1]), column(cols[2]) + 1))
      : tab.rows.slice(0, Number(m[2].split(':')[1]));
    return { values: trimmed(rows) };
  };

  function handle(r) {
    for (const f of faults) if (f.times > 0 && f.re.test(r.url)) { f.times--; return f.res; }
    const u = new URL(r.url);
    const p = u.pathname;
    const method = (r.method || 'get').toLowerCase();
    let m;
    if (p === '/drive/v3/about') return ok({ user: { emailAddress: opt.me, displayName: opt.name || '' } });

    if (p === '/drive/v3/files' && (u.searchParams.get('q') || '').includes('name')) {
      const q = u.searchParams.get('q');
      let list = saved.filter((s) => !s.trashed);
      if ((m = q.match(/name='([^']+)'/))) list = list.filter((s) => s.name === m[1]);
      if ((m = q.match(/name contains '([^']+)'/))) list = list.filter((s) => s.name.includes(m[1]));
      if ((m = q.match(/name != '([^']+)'/))) list = list.filter((s) => s.name !== m[1]);
      return ok({ files: list.slice().reverse().map((s) => ({ id: s.id, name: s.name })) });
    }
    if (p === '/drive/v3/files') {
      const all = files.map(listed).concat(saved.filter((s) => !s.trashed)
        .map((s) => ({ id: s.id, name: s.name, mimeType: 'application/json', capabilities: { canShare: true }, permissions: [] })));
      const size = opt.pageSize || 1000;
      const token = u.searchParams.get('pageToken');
      if (token && opt.expiredTokens && opt.expiredTokens.delete(token)) return { code: 400, text: 'Invalid page token' };
      const start = Number(token || 0);
      const next = start + size < all.length ? String(start + size) : undefined;
      return ok({ files: all.slice(start, start + size), nextPageToken: next });
    }
    if ((m = p.match(/^\/drive\/v3\/files\/([^/]+)\/permissions$/))) {
      const f = byId[m[1]];
      return f.drivePermissions ? ok({ permissions: f.drivePermissions }) : { code: 403, text: 'forbidden' };
    }
    if ((m = p.match(/^\/drive\/v3\/files\/([^/]+)$/)) && method === 'patch') {
      const s = saved.find((x) => x.id === m[1]);
      if (s && JSON.parse(r.payload).trashed) s.trashed = true;
      return ok({ id: m[1] });
    }
    if ((m = p.match(/^\/drive\/v3\/files\/([^/]+)$/)) && u.searchParams.get('alt') === 'media') {
      const s = saved.find((x) => x.id === m[1]);
      if (s) return { code: 200, text: s.body };
      const f = byId[m[1]];
      if (!f || f.csv === undefined) return { code: 404, text: 'not found' };
      const bytes = Buffer.from(f.csv);
      const end = Number(((r.headers || {}).Range || '').split('-')[1] || bytes.length - 1);
      const cut = end + 1 < bytes.length;
      return { code: cut ? 206 : 200, text: bytes.subarray(0, end + 1).toString('utf8') };
    }
    if (p === '/upload/drive/v3/files' && method === 'post') {
      const boundary = r.contentType.split('boundary=')[1];
      const parts = r.payload.split('--' + boundary);
      const name = JSON.parse(parts[1].split('\r\n\r\n')[1]).name;
      const s = { id: 'saved' + ++made, name, body: parts[2].split('\r\n\r\n')[1].replace(/\r\n$/, '') };
      saved.push(s);
      return ok({ id: s.id, name, webViewLink: `https://drive.google.com/open?id=${s.id}` });
    }
    if ((m = p.match(/^\/upload\/drive\/v3\/files\/([^/]+)$/)) && method === 'patch') {
      const s = saved.find((x) => x.id === m[1]);
      s.body = r.payload;
      return ok({ id: s.id, name: s.name, webViewLink: `https://drive.google.com/open?id=${s.id}` });
    }
    if ((m = p.match(/^\/v4\/spreadsheets\/([^/]+)$/))) {
      const f = byId[m[1]];
      if (!f.tabs) return { code: 403, text: 'forbidden' };
      return ok({ sheets: f.tabs.map((t) => ({ properties: { title: t.title, sheetType: t.chart ? 'OBJECT' : 'GRID',
        ...(t.hidden ? { hidden: true } : {}),
        ...(t.frozen ? { gridProperties: { frozenRowCount: t.frozen } } : {}) } })) });
    }
    if ((m = p.match(/^\/v4\/spreadsheets\/([^/]+)\/values:batchGet$/))) {
      const f = byId[m[1]];
      const got = u.searchParams.getAll('ranges').map((spec) => range(f, spec));
      if (got.includes(null)) return { code: 400, text: 'Unable to parse range' };
      return ok({ valueRanges: got });
    }
    throw new Error('가짜 드라이브가 모르는 요청: ' + method + ' ' + r.url);
  }

  return {
    calls, saved, files,
    /** 주소가 [re] 에 맞는 요청에 [res] 를 [times] 번 돌려줍니다. */
    fail(re, res, times = 1) { faults.push({ re, res, times }); },
    all(requests) { return requests.map((r) => { calls.push(r); return handle(r); }); },
  };
}

/** now() 를 부를 때마다 [step] 밀리초씩 가는 시계. 잠든 시간은 slept 에 쌓입니다. */
function fakeClock(step = 0, start = Date.UTC(2026, 11, 6, 6, 0, 0)) {
  let t = start;
  const clock = { slept: [], now: () => (t += step), sleep: (ms) => { clock.slept.push(ms); t += ms; }, set: (v) => { t = v; } };
  return clock;
}

module.exports = { fakeDrive, fakeClock, ok, SHEET, FOLDER };
