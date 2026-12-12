/**
 * Riscope 드라이브 스캔 (Google Apps Script)
 *
 * 내 구글 드라이브의 공유 현황을 읽어 riscope-scan-날짜.json 파일 하나로 내 드라이브에 저장합니다.
 * 그 파일을 Riscope 화면에 올리면 내 조직 데이터로 노출 범위를 계산합니다.
 *
 * 결과 파일에 남는 것
 *   - 파일 이름, 종류, 날짜, 소유자, 들어 있는 폴더
 *   - 누구에게 어떤 권한으로 공유했는지, 그 권한이 어느 폴더에서 내려왔는지, 만료일
 *   - 시트와 CSV 의 열 이름과 행 수
 *   - 열마다 "값의 모양이 주민등록번호·전화번호·이메일·계좌번호인 행이 몇 개였는지" (숫자만)
 *   - 지난번 스캔과 비교해 새로 생긴 공유와 없어진 공유
 *
 * 남지 않는 것: 셀 값. 값의 모양을 보려고 시트마다 앞쪽 20행 남짓을 읽지만, 읽은 값은
 * 이 스크립트 안에서 개수만 세고 버립니다. 결과 파일은 내 드라이브 밖으로 보내지 않습니다.
 *
 * 드라이브와 시트는 읽기 전용 권한으로만 엽니다. 쓰는 곳은 이 스크립트가 만든 파일
 * (결과 파일, 이어 읽기용 진행 파일)뿐입니다 (drive.file 권한).
 *
 * 실행하는 방법은 두 가지입니다. 자세한 순서는 scan/README.md 에 있습니다.
 *   1) 웹 앱으로 배포해 주소를 엽니다. 구글의 허용 화면을 지나면 바로 점검하고 결과 파일을 내려 줍니다.
 *      Riscope 의 "내 드라이브로 해 보기"가 이 주소를 엽니다.
 *   2) script.google.com 의 코드 화면에서 scan 을 실행합니다.
 * 한 번에 다 읽지 못하면(구글의 실행 시간 제한 6분) 이어서 읽습니다. 웹 앱은 알아서 이어 읽고,
 * 코드 화면에서는 scan 을 다시 실행합니다.
 */

var RISCOPE_LIMITS = {
  maxFiles: 20000, // 목록에 올릴 파일 수 상한
  maxTables: 1500, // 열 이름을 읽을 시트·CSV 파일 수 상한 (최근에 고친 것부터)
  maxTabs: 20, // 시트 하나에서 읽을 탭 수
  timeBudgetMs: 4.5 * 60 * 1000, // 한 번 실행에서 쓰는 시간. 넘으면 저장하고 멈춥니다
  sampleRows: 20, // 값의 모양을 볼 행 수
  csvBytes: 16384, // CSV 는 앞부분만 받습니다
  maxColumns: 80,
  batch: 10, // 한 번에 같이 보내는 요청 수
  retries: 3, // 구글이 "잠시 뒤 다시" 라고 답할 때 다시 보내는 횟수
  progressMaxAgeMs: 24 * 60 * 60 * 1000, // 이보다 오래된 진행 파일은 버리고 처음부터 읽습니다
  urlMax: 1900, // 요청 주소의 길이 상한. Apps Script 는 2KB 를 넘는 주소를 보내지 못합니다
  sheetReadsPerMinute: 56, // 시트 읽기는 한 사람이 1분에 60번까지입니다. 그보다 조금 적게 보냅니다
  quotaWaitMs: 20000, // 구글이 요청이 너무 많다고 하면 이만큼 쉬었다가 다시 읽습니다
  maxHolds: 30, // 한 파일을 이만큼 미뤄도 안 되면 읽지 못한 것으로 적습니다
};

var DRIVE = 'https://www.googleapis.com/drive/v3';
var UPLOAD = 'https://www.googleapis.com/upload/drive/v3';
var SHEETS = 'https://sheets.googleapis.com/v4/spreadsheets';
var PROGRESS_NAME = 'riscope-scan-progress.json';
var RESULT_NAME = /^riscope-scan-\d{8}-\d{4}\.json$/;

var KIND_BY_MIME = {
  'application/vnd.google-apps.spreadsheet': 'sheet',
  'application/vnd.google-apps.document': 'doc',
  'application/vnd.google-apps.form': 'form',
  'application/vnd.google-apps.presentation': 'slides',
  'application/vnd.google-apps.folder': 'folder',
  'text/csv': 'csv',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet': 'excel',
  'application/vnd.ms-excel': 'excel',
  'application/pdf': 'pdf',
};

/** 구글 계정이 흔히 쓰는 개인 메일 도메인. 이 도메인이면 "조직 도메인"이 없다고 봅니다. */
var CONSUMER_DOMAINS = ['gmail.com', 'googlemail.com'];

// ---------------------------------------------------------------------------
// Apps Script 에서 실행하는 함수
// ---------------------------------------------------------------------------

/** 스캔을 실행합니다. 다 읽지 못했으면 다시 실행할 때 이어서 읽습니다. */
function scan() {
  var out = scanOnce(appsScriptHttp_(), appsScriptClock_(), RISCOPE_LIMITS);
  console.log(out.message);
}

/** 읽던 것을 버리고 다음 scan 이 처음부터 읽게 합니다. */
function restart() {
  var http = appsScriptHttp_();
  var progress = loadProgress(http);
  if (progress) trashFile(http, progress.id);
  console.log(progress ? '읽던 기록을 지웠습니다. scan 을 실행하면 처음부터 읽습니다.' : '읽던 기록이 없습니다.');
}

// ---------------------------------------------------------------------------
// 웹 앱: 코드 화면을 열지 않고 주소 하나로 점검합니다
// ---------------------------------------------------------------------------

/**
 * 웹 앱 주소를 열면 나오는 화면. 열자마자 점검을 시작하고, 끝나면 결과 파일을 내려 줍니다.
 * "웹 앱에 액세스하는 사용자"로 실행하도록 배포하므로, 주소를 연 사람 자신의 드라이브를 읽습니다.
 */
function doGet() {
  return HtmlService.createHtmlOutput(webPage())
    .setTitle('Riscope 드라이브 점검')
    .addMetaTag('viewport', 'width=device-width, initial-scale=1');
}

/** 웹 화면이 부르는 함수. */
function scanFromWeb() {
  return webScan(appsScriptHttp_(), appsScriptClock_(), webLimits(RISCOPE_LIMITS));
}

/** 웹 화면에서는 진행 상황을 자주 보여 주려고 한 번에 쓰는 시간을 짧게 잡습니다. 덜 읽었으면 화면이 다시 부릅니다. */
function webLimits(limits) {
  var out = {};
  for (var k in limits) out[k] = limits[k];
  out.timeBudgetMs = Math.min(limits.timeBudgetMs, 40 * 1000);
  return out;
}

/**
 * 한 번 점검하고 화면에 보여 줄 것만 돌려줍니다.
 * text 는 내 드라이브에 저장한 결과 파일과 같은 글입니다. 브라우저가 이것을 파일로 내려받습니다.
 */
function webScan(http, clock, limits) {
  var out = scanOnce(http, clock, limits);
  if (!out.done) return { done: false, progress: out.progress };
  return { done: true, name: out.saved.name, link: out.saved.link,
    summary: summaryText(out.result), text: asciiJson(out.result) };
}

/** 웹 앱 화면. 바깥 파일을 부르지 않도록 모양과 동작을 모두 이 글 안에 넣습니다. */
function webPage() {
  return [
    '<!doctype html><html lang="ko"><head><meta charset="utf-8"><base target="_blank">',
    '<meta name="viewport" content="width=device-width, initial-scale=1">',
    '<style>',
    '*{box-sizing:border-box}html,body{margin:0}',
    'body{font-family:-apple-system,BlinkMacSystemFont,"Apple SD Gothic Neo","Malgun Gothic","Segoe UI",sans-serif;',
    'color:#000;background:#fff;word-break:keep-all;-webkit-font-smoothing:antialiased}',
    'main{max-width:660px;margin:0 auto;padding:64px 28px 56px}',
    '.brand{display:flex;align-items:center;gap:9px;font-weight:700;font-size:21px;letter-spacing:-.4px;margin-bottom:52px}',
    'h1{font-size:40px;line-height:1.22;letter-spacing:-1.4px;margin:0 0 16px;font-weight:700}',
    'p{font-size:17px;line-height:1.6;letter-spacing:-.2px;color:#6e6e73;margin:0 0 12px}',
    'p.lead{color:#000;font-weight:600}',
    'p a{color:#000}',
    '.bar{height:4px;border-radius:2px;background:#e8e8ed;overflow:hidden;margin:30px 0 28px}',
    '.bar i{display:block;height:100%;width:36%;border-radius:2px;background:#000;animation:run 1.3s ease-in-out infinite}',
    '@keyframes run{0%{transform:translateX(-100%)}100%{transform:translateX(280%)}}',
    '@media (prefers-reduced-motion:reduce){.bar i{animation:none;width:100%;opacity:.35}}',
    '.actions{display:flex;flex-wrap:wrap;gap:10px;margin:28px 0 26px}',
    '.btn{display:inline-flex;align-items:center;height:48px;padding:0 24px;border-radius:999px;background:#000;color:#fff;',
    'font-family:inherit;font-size:16px;font-weight:600;line-height:1;text-decoration:none;border:0;cursor:pointer}',
    '.btn:focus-visible,p a:focus-visible{outline:3px solid #0a84ff;outline-offset:2px}',
    'dl{margin:0;border-top:1px solid #e8e8ed}',
    'dl div{display:flex;gap:18px;padding:13px 0;border-bottom:1px solid #e8e8ed;font-size:15.5px;line-height:1.5}',
    'dt{flex:0 0 128px;color:#6e6e73}dd{margin:0}',
    '[hidden]{display:none!important}',
    '</style></head><body><main>',
    '<div class="brand"><svg width="26" height="26" viewBox="0 0 100 100" aria-hidden="true"><path d="M47 4 C58 4 65 10 65 19 C65 30 53 33 50 42 C48 50 53 57 62 56 C71 55 75 45 85 45 C92 45 96 50 96 55 C94 79 75 96 50 96 C25 96 4 76 4 50 C4 25 22 4 47 4 Z"/></svg>Riscope</div>',
    '<section id="working">',
    '<h1>드라이브를<br>점검하고 있습니다</h1>',
    '<p id="progress" aria-live="polite">파일이 많으면 몇 분 걸릴 수 있습니다. 이 창을 닫지 말고 기다려 주세요.</p>',
    '<div class="bar"><i></i></div>',
    '<dl>',
    '<div><dt>보는 것</dt><dd>파일 이름, 그 파일을 누가 볼 수 있는지, 표의 맨 윗줄 제목</dd></div>',
    '<div><dt>가져가지 않는 것</dt><dd>표에 적힌 실제 내용. 명단 속 이름과 전화번호는 결과에 들어가지 않습니다</dd></div>',
    '<div><dt>바꾸는 것</dt><dd>없습니다. 원래 있던 파일은 읽기만 하고, 결과 파일 하나만 내 드라이브에 새로 만듭니다</dd></div>',
    '</dl>',
    '</section>',
    '<section id="done" hidden>',
    '<h1>점검이 끝났습니다</h1>',
    '<p class="lead" id="summary"></p>',
    '<p>결과 파일을 받아 Riscope 화면의 "받은 결과 파일 올리기"에 올리면 결과를 볼 수 있습니다.</p>',
    '<div class="actions"><button class="btn" id="get" type="button">결과 파일 받기</button></div>',
    '<p>파일 이름은 <span id="name"></span> 입니다. 받아지지 않으면 <a id="drive" href="#">내 드라이브에 저장된 결과 파일</a>을 열어 내려받으세요. ',
    '결과 파일은 내 드라이브와 내 컴퓨터에만 있고, 다른 곳으로 보내지 않습니다.</p>',
    '</section>',
    '<section id="failed" hidden>',
    '<h1>점검하지 못했습니다</h1>',
    '<p id="why"></p>',
    '<div class="actions"><button class="btn" id="retry" type="button">다시 시도</button></div>',
    '</section>',
    '</main><script>',
    'var result=null;',
    'function el(id){return document.getElementById(id);}',
    'function show(id){["working","done","failed"].forEach(function(s){el(s).hidden=s!==id;});}',
    'function download(){if(!result)return;var a=document.createElement("a");',
    'a.href=URL.createObjectURL(new Blob([result.text],{type:"application/json"}));a.download=result.name;',
    'document.body.appendChild(a);a.click();a.remove();}',
    'function fail(err){el("why").textContent=(err&&err.message)||String(err);show("failed");}',
    'function step(out){if(!out.done){el("progress").textContent=out.progress+" 이어서 읽고 있습니다.";call();return;}',
    'result=out;el("summary").textContent=out.summary;el("name").textContent=out.name;el("drive").href=out.link;',
    'show("done");download();}',
    'function call(){google.script.run.withSuccessHandler(step).withFailureHandler(fail).scanFromWeb();}',
    'el("get").onclick=download;',
    'el("retry").onclick=function(){show("working");call();};',
    'call();',
    '</script></body></html>',
  ].join('\n');
}

function appsScriptClock_() {
  return {
    now: function () { return Date.now(); },
    sleep: function (ms) { Utilities.sleep(ms); },
  };
}

function appsScriptHttp_() {
  var token = ScriptApp.getOAuthToken();
  function wrap(r) {
    var h = { Authorization: 'Bearer ' + token };
    for (var k in r.headers || {}) h[k] = r.headers[k];
    var o = { url: r.url, method: r.method || 'get', headers: h, muteHttpExceptions: true };
    if (r.payload !== undefined) { o.payload = r.payload; o.contentType = r.contentType; }
    return o;
  }
  // as(문자셋): 같은 답을 다른 문자셋으로 다시 읽습니다. 엑셀이 저장한 CSV(CP949)를 읽을 때 씁니다.
  function read(res) {
    return { code: res.getResponseCode(), text: res.getContentText('UTF-8'),
      as: function (charset) { return res.getContentText(charset); } };
  }
  return {
    all: function (requests) {
      if (!requests.length) return [];
      try {
        return UrlFetchApp.fetchAll(requests.map(wrap)).map(read);
      } catch (e) {
        // 묶음 가운데 하나라도 보내지 못하면(연결이 끊겼다, 주소가 너무 길다) 묶음 전체가 오류로 끝납니다.
        // 읽기 요청이면 하나씩 다시 보내 실패한 것만 가려냅니다. code 0 은 구글에 닿지 못했다는 뜻입니다.
        if (requests.some(function (r) { return r.method && r.method !== 'get'; })) throw e;
        return requests.map(function (r) {
          try {
            var o = wrap(r);
            var url = o.url;
            delete o.url;
            return read(UrlFetchApp.fetch(url, o));
          } catch (err) {
            return { code: 0, text: String((err && err.message) || err) };
          }
        });
      }
    },
  };
}

// ---------------------------------------------------------------------------
// 여기부터는 구글을 http.all 로만 부릅니다. 이 컴퓨터에서 가짜 드라이브로 시험합니다.
// ---------------------------------------------------------------------------

/**
 * 한 번 실행합니다: 진행 파일이 있으면 이어 읽고, 다 읽었으면 지난 스캔과 비교해 결과를 저장합니다.
 * @return {{done: boolean, message: string, result: Object|null, saved: Object|null}}
 */
function scanOnce(http, clock, limits) {
  var progress = loadProgress(http);
  if (progress && clock.now() - Date.parse(progress.state.startedAt) > limits.progressMaxAgeMs) {
    trashFile(http, progress.id); // 하루 넘게 묵은 기록은 그 사이 공유가 바뀌었을 수 있어 버립니다
    progress = null;
  }
  var out = runScan(http, clock, limits, progress && progress.state);
  if (!out.done) {
    saveJson(http, PROGRESS_NAME, out.state, progress && progress.id);
    return { done: false, result: null, saved: null, progress: progressText(out.state),
      message: progressText(out.state) + ' scan 을 다시 실행하면 이어서 읽습니다.' };
  }
  var previous = loadPrevious(http);
  out.result.since = previous ? diffScans(previous, out.result) : null;
  var stamp = out.result.scannedAt.replace(/[-:]/g, '').replace('T', '-').slice(0, 13);
  var saved = saveJson(http, 'riscope-scan-' + stamp + '.json', out.result, null);
  if (progress) trashFile(http, progress.id);
  return { done: true, result: out.result, saved: saved,
    message: summaryText(out.result) + '\n결과 파일: ' + saved.name + '\n열기: ' + saved.link +
      '\n이 파일을 내려받아 Riscope 화면의 "내 드라이브로 해 보기"에 올리세요.' };
}

/**
 * 스캔 본체. 시간이 모자라면 읽은 데까지를 state 로 돌려주고, 다음에 그 state 를 주면 이어 읽습니다.
 *
 * @param http  { all(requests) -> [{code, text}] }  요청 여러 개를 한꺼번에 보냅니다
 * @param clock { now() -> ms, sleep(ms) }
 * @param limits RISCOPE_LIMITS
 * @param state 지난 실행이 남긴 진행 상태. 처음이면 비워 둡니다
 * @return {{done: boolean, state: Object, result: Object|null}}
 */
function runScan(http, clock, limits, state) {
  var started = clock.now();
  state = state || { format: 'riscope-scan-progress', version: 2, startedAt: new Date(started).toISOString(),
    runs: 0, phase: 'start', pageToken: '', scanner: null, files: [], notes: [] };
  state.runs++;
  var outOfTime = function () { return clock.now() - started > limits.timeBudgetMs; };
  var sent = []; // 최근 1분 동안 보낸 시트 읽기 요청: {at, n}
  var get = function (requests) {
    var n = requests.filter(function (r) { return r.url.indexOf(SHEETS) === 0; }).length;
    if (n) sent.push({ at: clock.now(), n: n });
    return fetchAll(http, clock, limits, requests);
  };
  var sentLately = function () {
    var now = clock.now();
    sent = sent.filter(function (e) { return now - e.at < 60000; });
    return sent.reduce(function (sum, e) { return sum + e.n; }, 0);
  };
  var pause = function () { return { done: false, state: state, result: null }; };
  var note = function (text) { if (state.notes.indexOf(text) < 0) state.notes.push(text); };

  // 1. 누가 스캔하는지. 이 계정의 도메인이 "조직 안"의 기준이 됩니다.
  if (state.phase === 'start') {
    var about = json_(get([{ url: DRIVE + '/about?fields=user(emailAddress,displayName)' }])[0], 'about');
    var email = ((about.user && about.user.emailAddress) || '').toLowerCase();
    var domain = email.split('@')[1] || '';
    state.scanner = { email: email, name: (about.user && about.user.displayName) || '',
      domain: CONSUMER_DOMAINS.indexOf(domain) >= 0 ? null : domain };
    state.phase = 'list';
  }

  // 2. 파일 목록. 공유 드라이브 파일까지 포함하고, 휴지통은 뺍니다.
  if (state.phase === 'list') {
    for (;;) {
      if (outOfTime()) return pause();
      var res = get([{ url: listUrl_(state.pageToken) }])[0];
      if (res.code === 400 && state.pageToken && !state.relisted) {
        // 이어 읽기 표가 만료됐습니다. 목록만 처음부터 다시 읽습니다.
        state.files = [];
        state.pageToken = '';
        state.relisted = true;
        continue;
      }
      var page = json_(res, 'files.list');
      if (page.incompleteSearch) note('구글이 일부 공유 드라이브를 목록에서 빼고 돌려주었습니다.');
      (page.files || []).forEach(function (f) {
        if (f.mimeType === 'application/vnd.google-apps.shortcut') return; // 바로가기는 원본이 따로 잡힙니다
        if (f.mimeType === 'application/json' && /^riscope-scan-/.test(f.name)) return; // 이 스크립트가 만든 파일
        if (state.files.length < limits.maxFiles) state.files.push(fileEntry_(f));
      });
      state.pageToken = page.nextPageToken || '';
      if (!state.pageToken) break;
      if (state.files.length >= limits.maxFiles) {
        state.capped = true;
        note('파일이 ' + limits.maxFiles + '개를 넘어 그 뒤는 읽지 않았습니다.');
        break;
      }
    }
    state.pageToken = '';
    state.phase = 'shared';
  }

  // 3. 공유 드라이브 파일은 목록에 공유 정보가 안 실려 오므로 따로 묻습니다.
  if (state.phase === 'shared') {
    var need = state.files.filter(function (f) { return f._drive && f._canShare && !f._p; });
    var groups = chunks_(need, limits.batch);
    for (var i = 0; i < groups.length; i++) {
      if (outOfTime()) return pause();
      var answers = get(groups[i].map(function (f) {
        return { url: DRIVE + '/files/' + f.id + '/permissions?supportsAllDrives=true&pageSize=100&fields=' +
          encodeURIComponent('permissions(' + PERMISSION_FIELDS + ')') };
      }));
      groups[i].forEach(function (f, k) {
        f._p = true;
        // 묻지 못했으면 "공유 없음"이 아니라 "공유 현황을 모름"입니다.
        if (answers[k].code !== 200) { f.sharingVisible = false; return; }
        f.permissions = cleanPermissions(JSON.parse(answers[k].text).permissions || []);
        f.sharingVisible = true;
      });
    }
    state.phase = 'tables';
  }

  // 4. 시트와 CSV 의 열 이름, 행 수, 값의 모양. 최근에 고친 파일부터 읽습니다.
  if (state.phase === 'tables') {
    if (!state.picked) {
      var tabular = state.files.filter(function (f) { return f.kind === 'sheet' || f.kind === 'csv'; })
        .sort(function (a, b) { return (b.modified || '').localeCompare(a.modified || ''); });
      tabular.forEach(function (f, k) {
        if (k < limits.maxTables) f._t = true; else f.tablesNote = 'limit';
      });
      if (tabular.length > limits.maxTables) {
        state.capped = true;
        note('시트·CSV 가 ' + limits.maxTables + '개를 넘어 최근에 고친 것부터 ' + limits.maxTables + '개만 열 이름을 읽었습니다.');
      }
      state.files.forEach(function (f) { if (f.kind === 'excel') f.tablesNote = 'unsupported'; });
      state.picked = true;
    }
    var waiting = function () { return state.files.filter(function (f) { return f._t; }); };
    var perMinute = limits.sheetReadsPerMinute || 56;
    var maxHolds = limits.maxHolds || 30;
    for (var left = waiting(); left.length; left = waiting()) {
      if (outOfTime()) return pause();
      // 시트 하나에 읽기 요청이 두 번 듭니다(탭 이름, 값). 구글의 한도(1분에 60번)를 넘지 않을 만큼만 묶어 보내고,
      // 자리가 없으면 1분 전에 보낸 요청이 한도에서 빠질 때까지 쉽니다.
      var group = [];
      var cost = 0;
      var room = perMinute - sentLately();
      for (var g = 0; g < left.length && group.length < limits.batch; g++) {
        var c = left[g].kind === 'sheet' ? (left[g]._tabs ? 1 : 2) : 0;
        if (group.length && cost + c > room) break;
        group.push(left[g]);
        cost += c;
      }
      if (cost > room && sent.length) {
        var rest = sent[0].at + 60000 - clock.now() + 500;
        state.slow = true;
        if (clock.now() + rest - started > limits.timeBudgetMs) return pause();
        clock.sleep(rest);
        continue;
      }
      var held = readTables_(get, limits, group);
      group.forEach(function (f) {
        if (held.indexOf(f) < 0) { delete f._t; delete f._held; delete f._tabs; return; }
        // 구글이 요청이 너무 많다고 한 파일은 실패로 적지 않고 남겨 두었다가 다시 읽습니다.
        f._held = (f._held || 0) + 1;
        if (f._held <= maxHolds) return;
        delete f._t;
        delete f._held;
        delete f._tabs;
        f.tables = null;
        f.tablesNote = 'error';
        state.capped = true;
        note('구글의 요청 한도에 걸려 일부 시트·CSV 의 열 이름을 읽지 못했습니다.');
      });
      if (held.length) {
        state.slow = true;
        if (outOfTime()) return pause();
        clock.sleep(limits.quotaWaitMs || 20000);
      }
    }
    state.phase = 'done';
  }

  return { done: true, state: state, result: finalize_(state, clock.now()) };
}

var PERMISSION_FIELDS = 'id,type,role,emailAddress,domain,displayName,allowFileDiscovery,expirationTime,deleted';

function listUrl_(pageToken) {
  var fields = 'nextPageToken,incompleteSearch,files(id,name,mimeType,webViewLink,createdTime,modifiedTime,size,' +
    'parents,driveId,owners(emailAddress),capabilities(canShare),permissions(' + PERMISSION_FIELDS + '))';
  return DRIVE + '/files?pageSize=1000&q=' + encodeURIComponent('trashed=false') +
    '&corpora=allDrives&includeItemsFromAllDrives=true&supportsAllDrives=true' +
    '&fields=' + encodeURIComponent(fields) + (pageToken ? '&pageToken=' + encodeURIComponent(pageToken) : '');
}

/** 목록의 한 줄을 결과에 담을 모양으로 바꿉니다. 밑줄로 시작하는 칸은 읽는 동안에만 씁니다. */
function fileEntry_(f) {
  var canShare = !!(f.capabilities && f.capabilities.canShare);
  return {
    id: f.id,
    name: f.name,
    kind: KIND_BY_MIME[f.mimeType] || kindFromMime_(f.mimeType),
    mimeType: f.mimeType,
    link: f.webViewLink || null,
    owner: (f.owners && f.owners[0] && f.owners[0].emailAddress) || null,
    created: f.createdTime || null,
    modified: f.modifiedTime || null,
    parent: (f.parents && f.parents[0]) || null,
    sharedDrive: !!f.driveId,
    // 공유 목록은 내가 공유할 수 있는 파일에서만 보입니다. 아니면 비어 있어도 "공유 없음"이 아닙니다.
    sharingVisible: !!(f.permissions || canShare),
    permissions: cleanPermissions(f.permissions || []),
    tables: null,
    tablesNote: null,
    _drive: !!f.driveId && !f.permissions,
    _canShare: canShare,
    _size: Number(f.size) || 0,
  };
}

/** 지워진 공유는 빼고, Riscope 가 쓰는 칸만 남깁니다. */
function cleanPermissions(list) {
  return list.filter(function (p) { return !p.deleted; }).map(function (p) {
    var o = { id: p.id || null, type: p.type, role: p.role };
    if (p.emailAddress) o.email = p.emailAddress.toLowerCase();
    if (p.domain) o.domain = p.domain.toLowerCase();
    if (p.displayName && p.type !== 'anyone') o.name = p.displayName;
    if (p.type === 'anyone' || p.type === 'domain') o.discoverable = !!p.allowFileDiscovery;
    if (p.expirationTime) o.expires = p.expirationTime;
    return o;
  });
}

/**
 * 시트와 CSV 한 묶음을 읽어 f.tables 를 채웁니다.
 * @return 구글이 "요청이 너무 많다"고 해서 이번에 읽지 못한 파일. 잠시 뒤 다시 읽어야 합니다.
 */
function readTables_(get, limits, group) {
  var held = [];
  var hold = function (f) { if (held.indexOf(f) < 0) held.push(f); };
  var sheets = group.filter(function (f) { return f.kind === 'sheet'; });
  var csvs = group.filter(function (f) { return f.kind === 'csv'; });

  // 시트: 탭 이름을 받은 뒤, 탭마다 앞쪽 몇 행(열 이름과 값의 모양)과 앞 세 열(행 수)만 받습니다.
  // 탭 이름은 받았는데 값을 받다가 미뤄진 파일은 탭 이름(f._tabs)을 다시 묻지 않습니다.
  var unnamed = sheets.filter(function (f) { return !f._tabs; });
  var metas = get(unnamed.map(function (f) {
    return { url: SHEETS + '/' + f.id + '?fields=' +
      encodeURIComponent('sheets.properties(title,hidden,sheetType,gridProperties(frozenRowCount))') };
  }));
  unnamed.forEach(function (f, i) {
    if (throttled_(metas[i])) { hold(f); return; }
    if (metas[i].code !== 200) { f.tablesNote = 'error'; return; }
    // 차트만 있는 탭에는 값이 없습니다. 값을 달라고 하면 파일 전체가 오류가 되므로 뺍니다.
    var tabs = (JSON.parse(metas[i].text).sheets || []).map(function (s) { return s.properties; })
      .filter(function (t) { return !t.sheetType || t.sheetType === 'GRID'; });
    if (tabs.length > limits.maxTabs) f.tablesNote = 'tabs';
    f._tabs = tabs.slice(0, limits.maxTabs);
  });
  var withTabs = [];
  sheets.forEach(function (f) {
    if (!f._tabs) return;
    if (!f._tabs.length) { f.tables = []; return; }
    withTabs.push({ file: f, tabs: f._tabs });
  });
  var head = '1:' + (limits.sampleRows + 6);
  var answers = readRanges_(get, limits, withTabs.map(function (w) {
    var ranges = [];
    w.tabs.forEach(function (t) {
      var q = quoteSheet_(t.title);
      ranges.push(q + '!' + head, q + '!A:C');
    });
    return { id: w.file.id, ranges: ranges };
  }));
  var recount = []; // 앞 세 열이 빈 표. 표가 시작하는 열로 행 수를 다시 셉니다
  withTabs.forEach(function (w, i) {
    if (answers[i].throttled) { hold(w.file); return; }
    var values = answers[i].values;
    if (!values) { w.file.tablesNote = 'error'; return; }
    w.file.tables = w.tabs.map(function (t, k) {
      var frozen = (t.gridProperties && t.gridProperties.frozenRowCount) || 0;
      var info = {};
      var table = summarizeTab(values[2 * k] || [], values[2 * k + 1] || [], limits, frozen, info);
      table.title = t.title;
      if (t.hidden) table.hidden = true;
      if (info.from !== undefined) recount.push({ id: w.file.id, table: table, title: t.title, from: info.from, first: info.first });
      return table;
    });
  });
  if (recount.length) {
    var again = readRanges_(get, limits, recount.map(function (c) {
      return { id: c.id, ranges: [quoteSheet_(c.title) + '!' + letters_(c.from) + ':' + letters_(c.from + 2)] };
    }));
    recount.forEach(function (c, i) {
      var rows = again[i].values && again[i].values[0];
      if (!rows) { c.table.approx = true; return; } // 다시 세지 못했습니다. 앞쪽에서 센 수는 어림입니다
      var counted = 0;
      for (var j = c.first; j < rows.length; j++) if (filled_(rows[j])) counted++;
      c.table.records = Math.max(c.table.records, counted);
    });
  }

  // CSV: 앞부분만 받습니다. 파일이 더 길면 행 수는 파일 크기로 어림합니다.
  var heads = get(csvs.map(function (f) {
    return { url: DRIVE + '/files/' + f.id + '?alt=media&supportsAllDrives=true',
      headers: { Range: 'bytes=0-' + (limits.csvBytes - 1) } };
  }));
  csvs.forEach(function (f, i) {
    if (throttled_(heads[i])) { hold(f); return; }
    if (heads[i].code !== 200 && heads[i].code !== 206) { f.tablesNote = 'error'; return; }
    var table = summarizeCsv(csvText_(heads[i]), f._size, limits);
    table.title = f.name;
    f.tables = [table];
  });
  return held;
}

/** 구글이 "요청이 너무 많다"고 답했는지. */
function throttled_(res) {
  return res.code === 429 || (res.code === 403 && /rateLimitExceeded|userRateLimitExceeded/.test(res.text));
}

/**
 * 시트 파일마다 범위 여러 개의 값을 받습니다.
 *
 * Apps Script 는 주소가 2KB 를 넘는 요청을 보내지 못합니다. 한글 탭 이름은 주소에서 글자마다 9바이트가 되어
 * 탭 몇 개만으로 그 길이를 넘습니다. 그래서 주소 길이에 맞춰 여러 요청으로 나눠 보냅니다.
 *
 * @param asks [{id, ranges: [범위]}]
 * @return asks 와 같은 순서로 [{values: 범위마다의 행 배열 | null, throttled: boolean}]
 */
function readRanges_(get, limits, asks) {
  var tail = '&majorDimension=ROWS&valueRenderOption=FORMATTED_VALUE&fields=valueRanges(values)';
  var max = limits.urlMax || 1900;
  var requests = [];
  var owner = []; // 요청마다: 어느 파일의 몇 번째 범위부터 몇 개인지
  asks.forEach(function (ask, a) {
    var base = SHEETS + '/' + ask.id + '/values:batchGet?';
    var parts = [];
    var start = 0;
    var length = base.length + tail.length;
    var flush = function (next) {
      if (!parts.length) return;
      requests.push({ url: base + parts.join('&') + tail });
      owner.push({ ask: a, start: start, count: parts.length });
      parts = [];
      start = next;
      length = base.length + tail.length;
    };
    ask.ranges.forEach(function (range, i) {
      var part = 'ranges=' + encodeURIComponent(range);
      if (parts.length && length + part.length + 1 > max) flush(i);
      parts.push(part);
      length += part.length + 1;
    });
    flush(ask.ranges.length);
  });
  var out = asks.map(function (ask) { return { values: new Array(ask.ranges.length), throttled: false }; });
  get(requests).forEach(function (res, k) {
    var o = out[owner[k].ask];
    if (res.code !== 200) {
      if (throttled_(res)) o.throttled = true;
      o.failed = true;
      return;
    }
    var got = JSON.parse(res.text).valueRanges || [];
    for (var i = 0; i < owner[k].count; i++) o.values[owner[k].start + i] = (got[i] || {}).values || [];
  });
  return out.map(function (o) { return { values: o.failed ? null : o.values, throttled: o.throttled }; });
}

/**
 * CSV 의 글자. UTF-8 로 읽어 깨진 글자가 많으면 엑셀이 저장한 CSV(CP949)로 보고 다시 읽습니다.
 * 앞부분만 받기 때문에 마지막 글자 하나는 어느 쪽으로 읽어도 깨질 수 있어, 깨진 글자 수를 견줍니다.
 */
function csvText_(res) {
  var broken = function (t) { return (String(t).match(/�/g) || []).length; };
  var text = res.text;
  if (broken(text) < 2 || !res.as) return text;
  ['MS949', 'EUC-KR'].some(function (charset) {
    try {
      var other = res.as(charset);
      if (broken(other) < broken(text)) { text = other; return true; }
    } catch (e) { /* 이 문자셋을 모르는 환경이면 다음 것으로 넘어갑니다 */ }
    return false;
  });
  return text;
}

var filled_ = function (row) { return (row || []).some(function (c) { return String(c).trim() !== ''; }); };

/**
 * 시트 한 탭을 요약합니다. 값 자체는 버리고 열 이름, 행 수, 값의 모양만 남깁니다.
 * @param headRows 탭의 앞쪽 몇 행 전체
 * @param keyRows  탭의 앞 세 열 전체 (행 수를 세는 데만 씁니다)
 * @param frozen   고정해 둔 행 수. 고정한 행이 있으면 그 마지막 행을 머리글로 봅니다.
 * @param info     (선택) 앞 세 열이 비어 행 수를 세지 못한 표면, 표가 시작하는 열(from)과 데이터가 시작하는 행(first)을 적어 줍니다.
 */
function summarizeTab(headRows, keyRows, limits, frozen, info) {
  var h = pickHeader_(headRows, frozen || 0);
  if (!h) return { columns: [], records: 0 };
  var first = h.headerless ? h.row : h.row + 1; // 데이터가 시작하는 행
  var sample = headRows.slice(first).filter(filled_).slice(0, limits.sampleRows);
  var columns = h.headerless ? lettered_(sample, limits.maxColumns) : namedColumns_(headRows[h.row], limits.maxColumns, sample);
  var counted = 0;
  for (var j = first; j < keyRows.length; j++) if (filled_(keyRows[j])) counted++;
  if (info && columns.length && columns[0].index >= 3 && counted < sample.length && sample.length >= limits.sampleRows) {
    info.from = columns[0].index;
    info.first = first;
  }
  var table = { columns: columns.map(function (c) { return c.name; }), records: Math.max(counted, sample.length) };
  if (h.headerless) table.headerless = true;
  return withPatterns_(table, columns, sample);
}

/** CSV 앞부분을 요약합니다. [size] 는 파일 전체의 바이트 수입니다. */
function summarizeCsv(text, size, limits) {
  var whole = !size || size <= limits.csvBytes;
  var rows = parseCsv(String(text || '').replace(/^\uFEFF/, ''));
  if (!whole && rows.length > 1) rows.pop(); // 잘린 마지막 줄
  var h = pickHeader_(rows, 0);
  if (!h) return { columns: [], records: 0 };
  var first = h.headerless ? h.row : h.row + 1;
  var data = rows.slice(first).filter(filled_);
  var sample = data.slice(0, limits.sampleRows);
  var columns = h.headerless ? lettered_(sample, limits.maxColumns) : namedColumns_(rows[h.row], limits.maxColumns, sample);
  var table = { columns: columns.map(function (c) { return c.name; }), records: data.length };
  if (h.headerless) table.headerless = true;
  if (!whole) {
    // 읽은 만큼의 줄 수로 한 줄의 평균 길이를 구해 전체 줄 수를 어림합니다.
    table.records = Math.max(data.length, Math.round(size / (limits.csvBytes / rows.length)) - first);
    table.approx = true;
  }
  return withPatterns_(table, columns, sample);
}

/**
 * 어느 행이 머리글인지 고릅니다. 표가 비었으면 null.
 *
 * 열 이름은 결과 파일에 글자 그대로 남습니다. 그래서 머리글이 아닌 행을 머리글로 잘못 읽으면
 * 그 행의 셀 값이 파일에 남습니다. 아래 순서로 그런 일을 줄입니다.
 * - 고정해 둔 행이 있으면 그 마지막 행이 머리글입니다.
 * - 맨 위에 칸 하나만 채운 행(표 제목)은 건너뜁니다.
 * - 고른 행에 개인정보나 날짜 모양의 값이 있으면 머리글이 없는 표로 보고(headerless) 열 이름을 읽지 않습니다.
 */
function pickHeader_(rows, frozen) {
  if (frozen > 0 && frozen <= rows.length && filled_(rows[frozen - 1])) {
    return { row: frozen - 1, headerless: false };
  }
  var at = -1;
  for (var i = 0; i < rows.length; i++) if (filled_(rows[i])) { at = i; break; }
  if (at < 0) return null;
  for (var skipped = 0; skipped < 3 && cells_(rows[at]) === 1; skipped++) {
    var next = -1;
    for (var k = at + 1; k < rows.length; k++) if (filled_(rows[k])) { next = k; break; }
    if (next < 0 || cells_(rows[next]) < 2) break;
    at = next;
  }
  return { row: at, headerless: (rows[at] || []).some(looksLikeValue_) };
}

function cells_(row) {
  return (row || []).filter(function (c) { return String(c).trim() !== ''; }).length;
}

/** 머리글 칸에 있을 수 없는 값: 개인정보 모양, 연월일이 다 있는 날짜. */
function looksLikeValue_(cell) {
  var s = String(cell).trim();
  if (s === '') return false;
  if (valueKind(s)) return true;
  return /^(19|20)\d{2}\s?[-./년]\s?\d{1,2}\s?[-./월]\s?\d{1,2}/.test(s);
}

var COLUMN_NAME_MAX = 80;

/**
 * 머리글 행에서 열 이름을 읽습니다. 머리글 칸은 비었는데 아래에 값이 있는 열(머리글을 합친 표, 이름을 안 붙인 열)은
 * "열 C" 같은 이름을 붙여 값의 모양 검사에서 빠지지 않게 합니다.
 */
function namedColumns_(row, max, sample) {
  var width = row.length;
  (sample || []).forEach(function (r) { width = Math.max(width, r.length); });
  var out = [];
  for (var index = 0; index < width && out.length < max; index++) {
    var name = String(row[index] === undefined ? '' : row[index]).replace(/\s+/g, ' ').trim();
    if (name === '') {
      var used = (sample || []).some(function (r) { return r[index] !== undefined && String(r[index]).trim() !== ''; });
      if (!used) continue;
      name = letterName_(index);
    }
    // 고정한 행을 머리글로 믿은 경우에도 값으로 보이는 칸의 글자는 남기지 않습니다.
    if (looksLikeValue_(name)) name = letterName_(index);
    out.push({ name: name.slice(0, COLUMN_NAME_MAX), index: index });
  }
  return out;
}

/** 머리글이 없는 표의 열 이름: 값이 있는 열에 "열 A", "열 B" 를 붙입니다. 셀의 글자는 쓰지 않습니다. */
function lettered_(sample, max) {
  var used = {};
  sample.forEach(function (row) {
    row.forEach(function (c, index) { if (String(c).trim() !== '') used[index] = true; });
  });
  return Object.keys(used).map(Number).sort(function (a, b) { return a - b; }).slice(0, max)
    .map(function (index) { return { name: letterName_(index), index: index }; });
}

function letterName_(index) { return '열 ' + letters_(index); }

/** 0 → A, 25 → Z, 26 → AA. */
function letters_(index) {
  var s = '';
  for (var n = index + 1; n > 0; n = Math.floor((n - 1) / 26)) s = String.fromCharCode(65 + ((n - 1) % 26)) + s;
  return s;
}

function withPatterns_(table, columns, sample) {
  var patterns = detectPatterns(columns, sample);
  if (patterns.length) table.patterns = patterns;
  return table;
}

/**
 * 값 하나가 어떤 개인정보의 모양인지. 해당 없으면 null.
 * 열 이름이 "비고", "메모" 여도 값이 주민등록번호면 잡아내기 위한 검사입니다.
 */
function valueKind(value) {
  var s = String(value).trim();
  var rrn = s.match(/(^|\D)(\d{2})(\d{2})(\d{2})[-\s]?[1-8]\d{6}(\D|$)/);
  if (rrn && +rrn[3] >= 1 && +rrn[3] <= 12 && +rrn[4] >= 1 && +rrn[4] <= 31) return 'rrn';
  if (/(^|\D)01[016789][-.\s]?\d{3,4}[-.\s]?\d{4}(\D|$)/.test(s)) return 'phone';
  if (/(^|\D)0\d{1,2}[-.\s]\d{3,4}[-.\s]\d{4}(\D|$)/.test(s)) return 'phone';
  if (/[^\s@]+@[^\s@]+\.[A-Za-z]{2,}/.test(s)) return 'email';
  var acc = s.match(/(^|\D)(\d{2,6}(-\d{2,7}){2,3})(\D|$)/);
  if (acc) {
    var digits = acc[2].replace(/-/g, '').length;
    if (digits >= 10 && digits <= 14) return 'account';
  }
  return null;
}

/**
 * 표본 행에서 열마다 값의 모양을 셉니다. 값은 남기지 않고 개수만 돌려줍니다.
 * 표본의 30% 이상(그리고 두 행 이상)이 같은 모양일 때만 적습니다.
 * @return [{column, type, hits, of}]
 */
function detectPatterns(columns, sample) {
  var out = [];
  columns.forEach(function (c) {
    var count = {};
    var of = 0;
    sample.forEach(function (row) {
      var v = row[c.index];
      if (v === undefined || String(v).trim() === '') return;
      of++;
      var kind = valueKind(v);
      if (kind) count[kind] = (count[kind] || 0) + 1;
    });
    Object.keys(count).sort().forEach(function (type) {
      var hits = count[type];
      if (hits >= Math.min(2, of) && hits / of >= 0.3) out.push({ column: c.name, type: type, hits: hits, of: of });
    });
  });
  return out;
}

/** CSV 글을 행과 칸으로 나눕니다. 따옴표로 감싼 칸, 그 안의 쉼표와 줄바꿈을 처리합니다. */
function parseCsv(text) {
  var rows = [];
  var row = [];
  var cur = '';
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    var ch = text[i];
    if (quoted) {
      if (ch === '"' && text[i + 1] === '"') { cur += '"'; i++; }
      else if (ch === '"') quoted = false;
      else cur += ch;
    } else if (ch === '"') quoted = true;
    else if (ch === ',') { row.push(cur); cur = ''; }
    else if (ch === '\n' || ch === '\r') {
      if (ch === '\r' && text[i + 1] === '\n') i++;
      row.push(cur);
      rows.push(row);
      row = [];
      cur = '';
    } else cur += ch;
  }
  if (cur !== '' || row.length) { row.push(cur); rows.push(row); }
  return rows;
}

/** 읽기를 마친 상태를 결과 파일 모양으로 바꿉니다. */
function finalize_(state, now) {
  var files = state.files.map(function (f) {
    var o = {};
    Object.keys(f).forEach(function (k) { if (k[0] !== '_') o[k] = f[k]; });
    return o;
  });
  markInherited(files);
  return {
    format: 'riscope-scan',
    version: 2,
    scannedAt: new Date(now).toISOString(),
    startedAt: state.startedAt,
    runs: state.runs,
    scanner: state.scanner,
    complete: !state.capped,
    notes: state.notes,
    files: files,
    since: null,
  };
}

/**
 * 권한이 어느 폴더에서 내려왔는지 적습니다.
 * 같은 대상에게 같은 권한이 위 폴더에도 있으면 그 폴더에서 내려온 것으로 보고,
 * 그런 폴더 가운데 가장 위의 것을 p.from 에 남깁니다. 정리할 때는 그 폴더의 공유를 고쳐야 합니다.
 */
function markInherited(files) {
  var byId = {};
  files.forEach(function (f) { byId[f.id] = f; });
  var same = function (folder, p) {
    return folder.permissions.some(function (q) { return q.id && q.id === p.id && q.role === p.role; });
  };
  files.forEach(function (f) {
    f.permissions.forEach(function (p) {
      if (!p.id || p.role === 'owner') return;
      var origin = null;
      var seen = {};
      for (var up = byId[f.parent]; up && !seen[up.id] && same(up, p); up = byId[up.parent]) {
        seen[up.id] = true;
        origin = up;
      }
      if (origin) p.from = { id: origin.id, name: origin.name };
    });
  });
}

/**
 * 지난 스캔과 비교합니다. 소유자를 뺀 공유를 "파일 + 대상" 단위로 견줍니다.
 * @return {{scannedAt, opened: Array, openedTotal, closed: Array, closedTotal, newFiles, goneFiles}}
 */
function diffScans(previous, current) {
  // 주소가 없는 권한(지워진 계정 등)은 권한 id 로 가려, 서로 다른 둘이 하나로 합쳐지지 않게 합니다.
  var key = function (p) { return p.type + ':' + (p.email || p.domain || (p.type === 'anyone' ? '' : p.id) || ''); };
  var shares = function (f) {
    var m = {};
    f.permissions.forEach(function (p) { if (p.role !== 'owner') m[key(p)] = p; });
    return m;
  };
  var index = function (scan) {
    var m = {};
    scan.files.forEach(function (f) { m[f.id] = f; });
    return m;
  };
  var item = function (f, p, extra) {
    var o = { id: f.id, name: f.name, type: p.type, who: p.email || p.domain || null, role: p.role };
    for (var k in extra) o[k] = extra[k];
    return o;
  };
  var before = index(previous);
  var after = index(current);
  var opened = [];
  var closed = [];
  var newFiles = 0;
  var goneFiles = 0;
  current.files.forEach(function (f) {
    var old = before[f.id];
    if (!old) newFiles++;
    var was = old ? shares(old) : {};
    var now = shares(f);
    Object.keys(now).forEach(function (k) {
      if (!was[k]) opened.push(item(f, now[k], old ? {} : { newFile: true }));
      // 권한이 넓어진 것만 새로 생긴 공유로 적습니다. 편집에서 보기로 줄어든 것은 적지 않습니다.
      else if (roleRank_(now[k].role) > roleRank_(was[k].role)) opened.push(item(f, now[k], { was: was[k].role }));
    });
  });
  previous.files.forEach(function (f) {
    var cur = after[f.id];
    if (!cur) { goneFiles++; return; }
    var was = shares(f);
    var now = shares(cur);
    Object.keys(was).forEach(function (k) { if (!now[k]) closed.push(item(f, was[k], {})); });
  });
  return { scannedAt: previous.scannedAt, opened: opened.slice(0, 300), openedTotal: opened.length,
    closed: closed.slice(0, 300), closedTotal: closed.length, newFiles: newFiles, goneFiles: goneFiles };
}

var ROLE_ORDER = ['reader', 'commenter', 'writer', 'fileOrganizer', 'organizer', 'owner'];
function roleRank_(role) { return ROLE_ORDER.indexOf(role); }

/** 요청을 보내고, 구글이 "잠시 뒤 다시" 라고 답한 것만 간격을 늘려 가며 다시 보냅니다. */
function fetchAll(http, clock, limits, requests) {
  var out = new Array(requests.length);
  var pending = requests.map(function (_, i) { return i; });
  for (var attempt = 0; pending.length; attempt++) {
    var res = http.all(pending.map(function (i) { return requests[i]; }));
    var again = [];
    pending.forEach(function (i, k) {
      out[i] = res[k];
      if (attempt < limits.retries && retryable_(res[k])) again.push(i);
    });
    pending = again;
    if (pending.length) clock.sleep(Math.min(8000, 500 * Math.pow(2, attempt)));
  }
  return out;
}

function retryable_(res) {
  return res.code === 0 || res.code === 429 || res.code >= 500 ||
    (res.code === 403 && /rateLimitExceeded|userRateLimitExceeded/.test(res.text));
}

// ---------------------------------------------------------------------------
// 내 드라이브에 둔 파일: 결과, 이어 읽기용 진행 파일
// ---------------------------------------------------------------------------

function findMine_(http, query, orderBy) {
  var res = http.all([{ url: DRIVE + '/files?pageSize=10&orderBy=' + encodeURIComponent(orderBy) + '&q=' +
    encodeURIComponent(query + " and trashed=false and 'me' in owners") + '&fields=files(id,name,createdTime)' }])[0];
  return json_(res, 'files.find').files || [];
}

function readJson_(http, id) {
  var res = http.all([{ url: DRIVE + '/files/' + id + '?alt=media' }])[0];
  if (res.code !== 200) return null;
  try { return JSON.parse(res.text); } catch (e) { return null; }
}

/** 읽다 만 기록. 없으면 null. */
function loadProgress(http) {
  var found = findMine_(http, "name='" + PROGRESS_NAME + "'", 'modifiedTime desc');
  for (var i = 0; i < found.length; i++) {
    var state = readJson_(http, found[i].id);
    if (state && state.format === 'riscope-scan-progress' && state.version === 2) return { id: found[i].id, state: state };
  }
  return null;
}

/** 가장 최근에 저장한 스캔 결과. 없으면 null. */
function loadPrevious(http) {
  var found = findMine_(http, "name contains 'riscope-scan-' and name != '" + PROGRESS_NAME + "'", 'createdTime desc');
  for (var i = 0; i < found.length; i++) {
    if (!RESULT_NAME.test(found[i].name)) continue;
    var scan = readJson_(http, found[i].id);
    if (scan && scan.format === 'riscope-scan' && scan.files) return scan;
  }
  return null;
}

/** JSON 파일을 내 드라이브에 새로 만들거나([id] 없음) 내용을 바꿉니다. drive.file 권한으로 할 수 있는 일입니다. */
function saveJson(http, name, value, id) {
  var res;
  if (id) {
    res = http.all([{ url: UPLOAD + '/files/' + id + '?uploadType=media&fields=id,name,webViewLink',
      method: 'patch', contentType: 'application/json', payload: asciiJson(value) }])[0];
  } else {
    var boundary = 'riscope' + String(name).replace(/[^a-z0-9]/gi, '');
    var body = '--' + boundary + '\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n' +
      JSON.stringify({ name: name, mimeType: 'application/json' }) + '\r\n' +
      '--' + boundary + '\r\nContent-Type: application/json\r\n\r\n' +
      asciiJson(value) + '\r\n--' + boundary + '--';
    res = http.all([{ url: UPLOAD + '/files?uploadType=multipart&fields=id,name,webViewLink',
      method: 'post', contentType: 'multipart/related; boundary=' + boundary, payload: body }])[0];
  }
  var saved = json_(res, 'upload');
  return { id: saved.id, name: saved.name, link: saved.webViewLink };
}

function trashFile(http, id) {
  http.all([{ url: DRIVE + '/files/' + id, method: 'patch', contentType: 'application/json',
    payload: JSON.stringify({ trashed: true }) }]);
}

/** 한글을 \uXXXX 로 바꿔 본문을 ASCII 로만 만듭니다. 인코딩 문제 없이 그대로 올라갑니다. */
function asciiJson(value) {
  return JSON.stringify(value).replace(/[\u007f-￿]/g, function (c) {
    return '\\u' + ('0000' + c.charCodeAt(0).toString(16)).slice(-4);
  });
}

function progressText(state) {
  var tables = state.files.filter(function (f) { return f.kind === 'sheet' || f.kind === 'csv'; });
  var left = tables.filter(function (f) { return f._t; }).length;
  var where = state.phase === 'list' ? '파일 목록을 읽는 중입니다 (지금까지 ' + state.files.length + '개).'
    : '파일 ' + state.files.length + '개의 목록을 읽었고, 시트·CSV ' + tables.length + '개 중 ' +
      (state.picked ? tables.length - left : 0) + '개의 열 이름을 읽었습니다.';
  return '아직 다 읽지 못했습니다. ' + where +
    (state.slow ? ' 구글이 시트 읽기를 1분에 60번까지만 받아 줘서 천천히 읽고 있습니다.' : '');
}

function summaryText(result) {
  var files = result.files;
  var count = function (pred) { return files.filter(pred).length; };
  var anyone = count(function (f) { return f.permissions.some(function (p) { return p.type === 'anyone'; }); });
  var tables = count(function (f) { return f.tables && f.tables.length; });
  var byValue = count(function (f) { return (f.tables || []).some(function (t) { return t.patterns; }); });
  var text = '파일 ' + files.length + '개를 읽었습니다. 링크가 있으면 누구나 열 수 있는 파일 ' + anyone +
    '개, 열 이름을 읽은 시트·CSV ' + tables + '개, 값의 모양에서 개인정보를 찾은 파일 ' + byValue + '개.';
  if (result.since) text += ' 지난 스캔 이후 새로 생긴 공유 ' + result.since.openedTotal + '건, 없어진 공유 ' + result.since.closedTotal + '건.';
  if (!result.complete) text += ' 일부만 읽었습니다: ' + result.notes.join(' ');
  return text;
}

// ---------------------------------------------------------------------------

function kindFromMime_(mime) {
  if (/^image\//.test(mime) || /^video\//.test(mime) || /^audio\//.test(mime)) return 'media';
  if (/^application\/vnd\.google-apps\./.test(mime)) return 'google';
  return 'file';
}

function quoteSheet_(title) { return "'" + String(title).replace(/'/g, "''") + "'"; }

function chunks_(list, size) {
  var out = [];
  for (var i = 0; i < list.length; i += size) out.push(list.slice(i, i + size));
  return out;
}

function json_(res, what) {
  if (!res || res.code !== 200) {
    var hint = res && (res.code === 401 || res.code === 403) ? ' 권한을 허용했는지 확인해 주세요.' : '';
    throw new Error('구글 응답 오류(' + what + ', ' + (res && res.code) + ').' + hint + ' ' + String(res && res.text).slice(0, 300));
  }
  return JSON.parse(res.text);
}

// 이 컴퓨터에서 시험할 때만 씁니다. Apps Script 에는 module 이 없어 무시됩니다.
if (typeof module !== 'undefined') {
  module.exports = { scanOnce: scanOnce, runScan: runScan, summarizeTab: summarizeTab, summarizeCsv: summarizeCsv,
    parseCsv: parseCsv, valueKind: valueKind, detectPatterns: detectPatterns, cleanPermissions: cleanPermissions,
    markInherited: markInherited, diffScans: diffScans, fetchAll: fetchAll, saveJson: saveJson, loadProgress: loadProgress,
    asciiJson: asciiJson, summaryText: summaryText, progressText: progressText,
    webScan: webScan, webLimits: webLimits, webPage: webPage,
    RISCOPE_LIMITS: RISCOPE_LIMITS, PROGRESS_NAME: PROGRESS_NAME };
}
