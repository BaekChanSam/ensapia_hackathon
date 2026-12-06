#!/usr/bin/env node
// 스캔 결과 파일에 약속한 것만 들어 있는지 확인합니다.
//
//   node scan/check-scan.js <결과 파일> [찾으면 안 되는 문구 ...] [--columns]
//
// 확인하는 것
// - 정해 둔 칸만 있는지. 처음 보는 칸이 하나라도 있으면 실패합니다.
// - 글자가 들어 있는 칸이 파일·폴더·탭 이름, 열 이름, 공유 대상뿐인지.
// - 열 이름 가운데 값(전화번호, 주민등록번호, 날짜 등)으로 보이는 것이 없는지.
// - 내가 시트의 셀에 적어 둔 문구가 결과 파일 어디에도 없는지.
//
// 이 파일은 내 컴퓨터에서만 돌고, 결과 파일을 어디로도 보내지 않습니다.

const fs = require('node:fs');
const path = require('node:path');
const { valueKind } = require('./riscope-scan.js');

// 칸마다 무엇이 들어가야 하는지. 글자가 들어가는 칸은 종류를 적어 둡니다.
//   file 파일·폴더·탭 이름   column 열 이름   who 공유 대상과 소유자   note 스크립트가 쓴 안내 문장
//   id, link, date, word(정해진 낱말)는 기계가 만든 값이라 모양을 검사합니다.
const PERMISSION = {
  id: 'id?', type: 'word', role: 'word', email: 'who', domain: 'who', name: 'who',
  discoverable: 'bool', expires: 'date', from: { id: 'id', name: 'file' },
};
const TABLE = {
  title: 'file', columns: ['column'], records: 'number', hidden: 'bool', approx: 'bool', headerless: 'bool',
  patterns: [{ column: 'column', type: 'word', hits: 'number', of: 'number' }],
  // tool/classify/classify.dart 가 덧붙이는 LLM 판단. why 는 모델이 쓴 이유 한 문장입니다.
  llm: [{ column: 'column', kinds: ['word'], why: 'note' }],
};
const FILE = {
  id: 'id', name: 'file', kind: 'word', mimeType: 'mime', link: 'link?', owner: 'who?', created: 'date?',
  modified: 'date?', parent: 'id?', sharedDrive: 'bool', sharingVisible: 'bool', permissions: [PERMISSION],
  tables: [TABLE], tablesNote: 'word?',
};
const CHANGE = { id: 'id', name: 'file', type: 'word', who: 'who?', role: 'word', newFile: 'bool', was: 'word' };
const RESULT = {
  format: 'word', version: 'number', scannedAt: 'date', startedAt: 'date', runs: 'number',
  scanner: { email: 'who', name: 'who?', domain: 'who?' }, complete: 'bool', notes: ['note'], files: [FILE],
  classifier: { model: 'word', prompt: 'word', at: 'date' },
  since: { scannedAt: 'date', opened: [CHANGE], openedTotal: 'number', closed: [CHANGE], closedTotal: 'number',
    newFiles: 'number', goneFiles: 'number' },
};

const SHAPES = {
  id: (v) => typeof v === 'string' && /^[\w.:@-]{1,200}$/.test(v),
  link: (v) => typeof v === 'string' && /^https:\/\/[\w.-]+\.google\.com\/\S*$/.test(v),
  date: (v) => typeof v === 'string' && /^\d{4}-\d{2}-\d{2}T[\d:.]+(Z|[+-]\d{2}:\d{2})$/.test(v),
  word: (v) => typeof v === 'string' && /^[A-Za-z][\w-]{0,40}$/.test(v),
  mime: (v) => typeof v === 'string' && /^[\w.+-]+\/[\w.+-]+$/.test(v),
  bool: (v) => typeof v === 'boolean',
  number: (v) => typeof v === 'number' && isFinite(v),
  file: (v) => typeof v === 'string',
  column: (v) => typeof v === 'string',
  who: (v) => typeof v === 'string',
  note: (v) => typeof v === 'string',
};

/** 머리글 칸에 있으면 안 되는 값. 스캔 스크립트의 판단과 같습니다. */
function looksLikeValue(s) {
  s = String(s).trim();
  return !!valueKind(s) || /^(19|20)\d{2}\s?[-./년]\s?\d{1,2}\s?[-./월]\s?\d{1,2}/.test(s);
}

/**
 * 결과를 끝까지 따라가며 칸마다 검사합니다.
 * @return {{unknown: string[], wrong: string[], strings: Array<{kind, value, where}>}}
 */
function walk(result) {
  const unknown = new Set();
  const wrong = [];
  const strings = [];
  const visit = (value, spec, where, label) => {
    if (Array.isArray(spec)) {
      if (value === null) return;
      if (!Array.isArray(value)) { wrong.push(`${where}: 목록이어야 합니다`); return; }
      value.forEach((v) => visit(v, spec[0], where, label));
    } else if (typeof spec === 'object') {
      if (value === null) return;
      if (typeof value !== 'object' || Array.isArray(value)) { wrong.push(`${where}: 묶음이어야 합니다`); return; }
      const here = typeof value.name === 'string' && where === 'files' ? value.name : label;
      for (const k of Object.keys(value)) {
        if (!Object.hasOwn(spec, k)) { unknown.add(`${where}.${k}`); continue; }
        visit(value[k], spec[k], `${where}.${k}`, here);
      }
    } else {
      const optional = spec.endsWith('?');
      const kind = optional ? spec.slice(0, -1) : spec;
      if (value === null || value === undefined) {
        if (!optional) wrong.push(`${where}: 비어 있습니다`);
        return;
      }
      if (!SHAPES[kind](value)) { wrong.push(`${where}: ${kind} 모양이 아닙니다`); return; }
      if (typeof value === 'string') strings.push({ kind, value, where, label });
    }
  };
  if (!result || typeof result !== 'object' || Array.isArray(result)) {
    return { unknown: [], wrong: ['파일 전체가 묶음(JSON 객체)이 아닙니다'], strings };
  }
  for (const k of Object.keys(result)) {
    if (!(k in RESULT)) { unknown.add(k); continue; }
    visit(result[k], RESULT[k], k, null);
  }
  return { unknown: [...unknown].sort(), wrong, strings };
}

/**
 * @param result  읽어 들인 결과 파일
 * @param rawText 파일의 글자 그대로 (표시 문구를 한 번 더 찾는 데 씁니다)
 * @param phrases 결과에 있으면 안 되는 문구들
 */
function checkScan(result, rawText, phrases = []) {
  const { unknown, wrong, strings } = walk(result);
  const problems = [];
  const rows = [];
  const row = (name, value) => rows.push([name, value]);
  const files = (result && Array.isArray(result.files)) ? result.files : [];

  const formatOk = result && result.format === 'riscope-scan' && (result.version === 1 || result.version === 2);
  if (!formatOk) problems.push('Riscope 스캔 결과 파일이 아닙니다.');
  row('형식', formatOk ? `riscope-scan ${result.version}, ${String(result.scannedAt).slice(0, 16).replace('T', ' ')} (UTC) 스캔` : '알 수 없음');

  const tables = files.flatMap((f) => (Array.isArray(f.tables) ? f.tables : []));
  const shares = files.reduce((n, f) => n + (Array.isArray(f.permissions) ? f.permissions.length : 0), 0);
  const columns = tables.reduce((n, t) => n + (Array.isArray(t.columns) ? t.columns.length : 0), 0);
  const patterns = tables.reduce((n, t) => n + (Array.isArray(t.patterns) ? t.patterns.length : 0), 0);
  row('담긴 것', `파일 ${files.length}개, 공유 ${shares}건, 표 ${tables.length}개, 열 이름 ${columns}개, 값의 패턴 ${patterns}건`);

  if (unknown.length) problems.push(`정해 두지 않은 칸이 있습니다: ${unknown.join(', ')}`);
  if (wrong.length) problems.push(`모양이 맞지 않는 칸이 있습니다: ${wrong.slice(0, 5).join(' / ')}${wrong.length > 5 ? ` 외 ${wrong.length - 5}곳` : ''}`);
  row('정해 둔 칸만 있는지', unknown.length || wrong.length ? `아니요 (${unknown.length + wrong.length}곳)` : '예');

  const count = (kind) => strings.filter((s) => s.kind === kind).length;
  row('글자가 들어 있는 칸', `파일·폴더·탭 이름 ${count('file')}곳, 열 이름 ${count('column')}곳, 공유 대상 ${count('who')}곳` +
    (count('note') ? `, 안내 문장 ${count('note')}곳` : ''));

  const valueLike = strings.filter((s) => s.kind === 'column' && looksLikeValue(s.value));
  const where = (s) => (s.label ? `'${s.label}'` : s.where);
  if (valueLike.length) {
    problems.push(`열 이름 자리에 값으로 보이는 글자가 있습니다: ${[...new Set(valueLike.map(where))].slice(0, 5).join(', ')}`);
  }
  row('값처럼 보이는 열 이름', valueLike.length ? `${valueLike.length}개` : '없음');

  const headerless = tables.filter((t) => t.headerless).length;
  if (headerless) row('머리글이 없는 표', `${headerless}개 (열 이름을 읽지 않고 "열 A"처럼 적었습니다)`);

  const named = strings.filter((s) => s.kind === 'file' && valueKind(s.value));
  if (named.length) {
    row('이름에 개인정보 모양이 든 파일', `${new Set(named.map((s) => s.value)).size}개 (파일 이름은 그대로 담습니다)`);
  }

  const lower = String(rawText || '').toLowerCase();
  for (const phrase of phrases) {
    const needle = phrase.toLowerCase();
    const hits = strings.filter((s) => s.value.toLowerCase().includes(needle));
    const found = hits.length > 0 || lower.includes(needle);
    if (found) {
      const at = hits.length ? [...new Set(hits.map((s) => `${where(s)}의 ${KIND_NAME[s.kind] || s.kind}`))].slice(0, 5).join(', ') : '파일 어딘가';
      problems.push(`문구 "${phrase}" 이(가) 결과 파일에 있습니다: ${at}`);
    }
    row(`문구 "${phrase}"`, found ? '있음' : '없음');
  }

  return { ok: problems.length === 0, rows, problems, columnNames: [...new Set(strings.filter((s) => s.kind === 'column').map((s) => s.value))] };
}

const KIND_NAME = { file: '파일·폴더·탭 이름', column: '열 이름', who: '공유 대상', note: '안내 문장' };

/** 화면에서 차지하는 너비. 한글은 두 칸입니다. */
function shown(text) {
  let w = 0;
  for (const ch of text) w += /[ᄀ-ᇿ　-鿿가-힣＀-￯]/.test(ch) ? 2 : 1;
  return w;
}

function reportText(file, size, check, phrases, showColumns) {
  const width = Math.max(...check.rows.map(([name]) => shown(name))) + 3;
  const pad = (name) => name + ' '.repeat(width - shown(name));
  const lines = [`Riscope 스캔 결과 확인: ${file} (${Math.max(1, Math.round(size / 1024))}KB)`, ''];
  for (const [name, value] of check.rows) lines.push(`  ${pad(name)}${value}`);
  lines.push('');
  if (check.ok) {
    lines.push(phrases.length ? '결과: 통과' : '결과: 통과 (셀에 적어 둔 문구를 함께 주면 그 문구가 없는지도 확인합니다)');
  } else {
    lines.push('결과: 실패');
    for (const p of check.problems) lines.push(`  - ${p}`);
  }
  if (showColumns) {
    lines.push('', `열 이름 ${check.columnNames.length}가지 (긴 것부터)`);
    for (const c of [...check.columnNames].sort((a, b) => b.length - a.length)) lines.push(`  ${c}`);
  }
  return lines.join('\n');
}

function main(argv) {
  const args = argv.filter((a) => a !== '--columns');
  const showColumns = args.length !== argv.length;
  if (!args.length) {
    console.error('사용법: node scan/check-scan.js <결과 파일> [찾으면 안 되는 문구 ...] [--columns]');
    return 2;
  }
  const [file, ...phrases] = args;
  let raw;
  let result;
  try {
    raw = fs.readFileSync(file, 'utf8');
    result = JSON.parse(raw);
  } catch (e) {
    console.error(`파일을 읽지 못했습니다: ${e.message}`);
    return 2;
  }
  const check = checkScan(result, raw, phrases);
  console.log(reportText(path.basename(file), Buffer.byteLength(raw), check, phrases, showColumns));
  return check.ok ? 0 : 1;
}

if (require.main === module) process.exit(main(process.argv.slice(2)));

module.exports = { checkScan, reportText, walk, looksLikeValue };
