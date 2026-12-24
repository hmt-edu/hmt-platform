// Dò bản vá động bị mất (Chat giao 23/12/2026): mig 616, 697, 759, 999, 1006, 1009, 1011, 1012, 1013, 1014 sửa thân hàm ngay trên DB bằng pg_get_functiondef + replace,
// nên thân trong file migration cũ không có vá; mig 862–865 ghi phạm vi cơ sở thành viên. Chép lại hàm từ file cũ là mất vá.
// Script phát lại các file migration theo thứ tự tên, lấy thân CUỐI của mỗi hàm app.*, rồi kiểm từng vá.
// Chạy: node scripts/do-va-mat.ts [thư mục migration], hoặc trên nhánh PR: node scripts/do-va-mat.ts --so-voi origin/main
// (phát lại theo thứ tự chạy trên staging và cảnh báo migration số nhỏ mà đụng hàm main đã đổi ở số lớn hơn). Từ mig 1080 còn kiểm
// chuỗi thay ở pg_temp.patch_fn không kết thúc bằng ghi chú «--» (#1923). Có lỗi thì in danh sách và thoát mã 1. Bài pgTAP cùng luật: 000_canh_ban_va_dong.
import { execFileSync } from 'node:child_process';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

export type Finding = { fn: string; file: string; issue: string };

const DEF = /create\s+(?:or\s+replace\s+)?function\s+app\.(\w+)\s*\(/gi;

/** Thân (giữa hai dấu $tag$) của mọi hàm app.* trong một file, theo thứ tự xuất hiện. */
export function functionBodies(sql: string): { fn: string; body: string; at: number }[] {
  const out: { fn: string; body: string; at: number }[] = [];
  for (const m of sql.matchAll(DEF)) {
    const rest = sql.slice((m.index ?? 0) + m[0].length);
    const tag = /\bas\s+(\$\w*\$)/i.exec(rest);
    if (!tag?.[1]) continue;
    const start = tag.index + tag[0].length;
    const end = rest.indexOf(tag[1], start);
    if (end < 0) continue;
    out.push({
      fn: (m[1] ?? '').toLowerCase(),
      at: m.index ?? 0,
      body: rest.slice(start, end).replace(/--[^\n]*/g, ''),
    });
  }
  return out;
}

const OLD_697: [string, string][] = [
  ['tg_quotation_child_lock', 'dòng và chiết khấu không sửa được'],
  ['price_apply_discounts', 'chính sách chiết khấu không có'],
  ['price_apply_discounts', 'tổng chiết khấu phần trăm không quá 100'],
  ['save_quotation', 'chiết khấu (gồm giờ tặng) vượt trần'],
  ['preview_quotation_lines', 'chiết khấu (gồm giờ tặng) vượt trần'],
  ['order_line_diff_text', 'chiết khấu %s%% → %s%%'],
  ['edit_order', ', chiết khấu %s%%'],
  ['list_policy_history', 'phải là chiết khấu hoặc quà tặng'],
];
const STAFF = /(?<![\w.])(?:\w+\.)?student_code\s+is\s+null/g;
const STAFF_OK =
  /(?<![\w.])(?:\w+\.)?student_code\s+is\s+null\s+and\s+(?:\w+\.)?parent_code\s+is\s+null/g;
const MEMBER = /my_branch_ids|in_my_branches|user_in_branch|v_my_branches/;
const SAFE_REF_1011 = ['list_students', 'get_student_record', 'list_classes', 'get_class_record'];
const SEARCH_1011 = ['list_students', 'student_group_counts', 'list_classes', 'class_group_counts'];
const SEARCH = /(?<![\w.])[sc]\.search_text\s+like/g;
const SEARCH_OK = /v_scope\s*<>\s*'DUOC_PHAN_CONG'\s+and\s+[sc]\.search_text\s+like/g;
// Mig 999, 1006, 1009: hàm đã đổi current_date sang app.vn_today() (ngày Việt Nam). Mig 1013: hồ sơ lớp dùng class_projected_end_date.
const VN_DATE: [number, string[]][] = [
  [999, ['create_opening_debt_receipt', 'save_opening_debt_receipt']],
  [
    1006,
    [
      'approve_opening_debt_receipt',
      'import_one_opportunity',
      'receipt_normalize',
      'reverse_money_in',
    ],
  ],
  [
    1009,
    [
      'apply_fee_transfer',
      'class_clash_warnings',
      'finish_enrollment_stop',
      'finish_refund_request',
      'import_one_student',
      'report_overview',
      'save_class_timetable',
    ],
  ],
];
const RENAME = /alter\s+function\s+app\.(\w+)\s*\([^)]*\)\s+rename\s+to\s+(\w+)/gi;

/** Số migration trong tên file (20261121000616_… → 616). Vá động chỉ sai ở thân ghi SAU migration vá. */
const migNo = (file: string) => Number(/^\d{8}(\d{6})/.exec(file)?.[1] ?? 0);

/** files: [tên file, nội dung] đã xếp theo tên. */
export function findLostPatches(files: [string, string][]): Finding[] {
  const last = new Map<string, { file: string; body: string }>();
  const hadMember = new Set<string>();
  for (const [file, sql] of files) {
    // Định nghĩa và đổi tên (ví dụ mig 959) xét theo đúng thứ tự trong file.
    const events = [
      ...functionBodies(sql).map((d) => ({ ...d, to: '' })),
      ...[...sql.matchAll(RENAME)].map((m) => ({
        fn: (m[1] ?? '').toLowerCase(),
        to: (m[2] ?? '').toLowerCase(),
        body: '',
        at: m.index ?? 0,
      })),
    ].sort((a, b) => a.at - b.at);
    for (const e of events) {
      if (e.to === '') {
        if (MEMBER.test(e.body)) hadMember.add(e.fn);
        last.set(e.fn, { file, body: e.body });
        continue;
      }
      const old = last.get(e.fn);
      if (old) last.set(e.to, old);
      if (hadMember.has(e.fn)) hadMember.add(e.to);
      last.delete(e.fn);
      hadMember.delete(e.fn);
    }
  }
  // So «sau bản vá» theo THỨ TỰ CHẠY (vị trí trong files), không theo số: migration gộp muộn mà số nhỏ vẫn chạy sau trên staging
  // (db push --include-all). Bản vá chưa có trong files thì không xét.
  const order = new Map(files.map(([f], i) => [f, i]));
  const patchAt = new Map<number, number>();
  for (const [f, i] of order) patchAt.set(migNo(f), i);
  const after = (file: string) => (mig: number) => {
    const p = patchAt.get(mig);
    return p !== undefined && (order.get(file) ?? -1) > p;
  };
  const found: Finding[] = [];
  for (const [fn, { file, body }] of [...last].sort(([a], [b]) => a.localeCompare(b))) {
    const isAfter = after(file);
    const bad = !isAfter(616)
      ? 0
      : (body.match(STAFF)?.length ?? 0) - (body.match(STAFF_OK)?.length ?? 0);
    if (bad > 0)
      found.push({
        fn,
        file,
        issue: `616: ${bad} chỗ «student_code is null» thiếu «parent_code is null»`,
      });
    for (const [f, old] of OLD_697)
      if (isAfter(697) && f === fn && body.includes(old))
        found.push({ fn, file, issue: `697: còn chữ cũ «${old}»` });
    if (isAfter(759) && fn === 'import_one_opportunity' && body.includes("'ban giam doc'"))
      found.push({ fn, file, issue: '759: còn suy loại nguồn «BGĐ»' });
    // Mig 1011 (R-GV-13) vá động: thân ghi sau 1011 phải giữ cắt mã cũ và chặn tìm search_text cho DUOC_PHAN_CONG.
    if (isAfter(1011) && SAFE_REF_1011.includes(fn) && !body.includes('legacy_ref_safe'))
      found.push({ fn, file, issue: '1011: mất legacy_ref_safe (mã cũ có SĐT tới giáo viên)' });
    if (
      isAfter(1011) &&
      SEARCH_1011.includes(fn) &&
      (body.match(SEARCH)?.length ?? 0) !== (body.match(SEARCH_OK)?.length ?? 0)
    )
      found.push({ fn, file, issue: '1011: giáo viên lại tìm được theo search_text' });
    for (const [mig, fns] of VN_DATE)
      if (isAfter(mig) && fns.includes(fn) && /\bcurrent_date\b/i.test(body))
        found.push({
          fn,
          file,
          issue: `${mig}: lại so ngày bằng current_date (ngày UTC), không theo giờ Việt Nam`,
        });
    if (
      isAfter(1012) &&
      fn === 'search_records' &&
      !(body.includes('search_match_student_ids') && body.includes('search_match_class_ids'))
    )
      found.push({
        fn,
        file,
        issue: '1012: tìm chung lại đọc search_text (giáo viên dò được mã cũ có SĐT)',
      });
    if (isAfter(1014) && fn === 'teacher_my_classes' && /\bsearch_text\s+like/.test(body))
      found.push({
        fn,
        file,
        issue: '1014: Lớp của tôi lại tìm theo search_text (giáo viên dò được mã cũ có SĐT)',
      });
    if (isAfter(1013) && fn === 'get_class_record' && !body.includes('class_projected_end_date'))
      found.push({ fn, file, issue: '1013: mất «Kết thúc dự kiến» tính từ Time Table' });
    if (hadMember.has(fn) && !MEMBER.test(body))
      found.push({ fn, file, issue: '862–865: bản trước có cơ sở thành viên, bản cuối mất' });
  }
  return found;
}

const TEMP_DEF = /create\s+(?:or\s+replace\s+)?function\s+pg_temp\.(\w+)\s*\(/gi;
const TEMP_DROP = /drop\s+function\s+(?:if\s+exists\s+)?pg_temp\.(\w+)\s*\(/gi;
/** Mig 1016 tạo pg_temp.patch_fn mà không xoá (đã chạy trên staging, giữ nguyên); từ số sau đó mới xét. */
const TEMP_FROM = 1017;

/**
 * Hàm tạm pg_temp.x tạo trong migration mà không xoá cùng file (vụ #1767, 23/12): các migration chạy chung một phiên, hàm tạm còn
 * sót làm migration sau tạo lại cùng chữ ký bị lỗi 42723 (supabase start hỏng). Luật: mỗi «create function pg_temp.x» có
 * «drop function [if exists] pg_temp.x» trong cùng file, đứng SAU lần tạo cuối.
 */
export function tempFunctionsWithoutDrop(files: [string, string][]): Finding[] {
  const found: Finding[] = [];
  const lastAt = (re: RegExp, sql: string) => {
    const at = new Map<string, number>();
    for (const m of sql.matchAll(re)) at.set((m[1] ?? '').toLowerCase(), m.index ?? 0);
    return at;
  };
  for (const [file, sql] of files) {
    if (migNo(file) < TEMP_FROM) continue;
    const made = lastAt(TEMP_DEF, sql);
    const dropped = lastAt(TEMP_DROP, sql);
    // Lần xoá CUỐI phải đứng sau lần tạo CUỐI (chỉ «drop if exists» đầu file thì hàm vẫn sót sau migration).
    for (const [fn, at] of [...made].sort(([x], [y]) => x.localeCompare(y)))
      if ((dropped.get(fn) ?? -1) < at)
        found.push({
          fn: `pg_temp.${fn}`,
          file,
          issue:
            'hàm tạm không xoá sau lần tạo cuối trong cùng file (migration chạy chung phiên: migration sau tạo lại sẽ lỗi)',
        });
  }
  return found;
}

/**
 * Chuỗi cũ, mới của mỗi lần gọi pg_temp.patch_fn, theo thứ tự (cũ, mới, cũ, mới…). Nhận cả hai dạng đang dùng:
 * patch_fn(f, array[cũ, mới, …]) (mig 1016) và patch_fn('app.x(…)'::regprocedure, cũ, mới) (mig 1080). Chuỗi $tag$…$tag$ hoặc '…';
 * chuỗi tên hàm (theo sau là ::regproc…) không tính.
 */
export function patchFnPairs(sql: string): string[][] {
  const out: string[][] = [];
  for (const m of sql.matchAll(/(?<!function\s+(?:if\s+exists\s+)?)pg_temp\.patch_fn\s*\(/gi)) {
    let i = (m.index ?? 0) + m[0].length;
    let depth = 1;
    const lits: string[] = [];
    while (i < sql.length && depth > 0) {
      const ch = sql[i];
      const tag = ch === '$' ? /^\$\w*\$/.exec(sql.slice(i))?.[0] : undefined;
      let text: string | undefined;
      if (tag) {
        const end = sql.indexOf(tag, i + tag.length);
        if (end < 0) break;
        text = sql.slice(i + tag.length, end);
        i = end + tag.length;
      } else if (ch === "'") {
        let j = i + 1;
        text = '';
        while (j < sql.length && !(sql[j] === "'" && sql[j + 1] !== "'")) {
          text += sql[j];
          j += sql[j] === "'" ? 2 : 1;
        }
        i = j + 1;
      } else {
        if (ch === '(') depth++;
        if (ch === ')') depth--;
        i++;
        continue;
      }
      if (!/^\s*::\s*regproc/i.test(sql.slice(i))) lits.push(text);
    }
    out.push(lits);
  }
  return out;
}

/** Từ mig 1080 (#1923): các migration trước đã soát tay, chỗ thay kết thúc đúng cuối dòng nên vô hại. */
const COMMENT_TAIL_FROM = 1080;

/**
 * Chuỗi MỚI ở patch_fn mà dòng cuối có ghi chú «--» (vụ #1923, 24/12): chỗ thay nằm giữa dòng thì phần còn lại của dòng cũ
 * nối vào sau ghi chú và thành ghi chú luôn, mất code (mig 1080 làm mất vá 1013). Luật: ghi chú trong chuỗi mới dùng
 * khối kín, hoặc kết thúc chuỗi bằng xuống dòng.
 */
export function patchCommentTails(files: [string, string][]): Finding[] {
  const found: Finding[] = [];
  for (const [file, sql] of files) {
    if (migNo(file) < COMMENT_TAIL_FROM) continue;
    patchFnPairs(sql).forEach((lits, call) =>
      lits.forEach((text, k) => {
        if (k % 2 === 0 || !text.slice(text.lastIndexOf('\n') + 1).includes('--')) return;
        found.push({
          fn: `pg_temp.patch_fn (lần gọi ${call + 1}, cặp ${(k + 1) / 2})`, // allow-number: cặp (cũ, mới) đánh số từ 1
          file,
          issue:
            'chuỗi thay kết thúc bằng ghi chú «--»: phần còn lại của dòng cũ thành ghi chú, mất code. Dùng /* … */ hoặc kết thúc bằng xuống dòng',
        });
      }),
    );
  }
  return found;
}

// Chép lại cả thân (create or replace) hoặc đổi tên: chạy muộn thì ĐÈ thân mới hơn.
const REWRITE = [
  /create\s+(?:or\s+replace\s+)?function\s+app\.(\w+)\s*\(/gi,
  /alter\s+function\s+app\.(\w+)\s*\(/gi,
];
// Vá tại chỗ (pg_get_functiondef trên thân đang chạy rồi replace): chạy muộn vẫn giữ thân mới, không đè.
const PATCH = [/'app\.(\w+)(?:\([^']*\))?'::regproc(?:edure)?/gi, /proname\s*=\s*'(\w+)'/gi];

function namesBy(res: RegExp[], sql: string): Set<string> {
  const out = new Set<string>();
  for (const re of res) for (const m of sql.matchAll(re)) out.add((m[1] ?? '').toLowerCase());
  return out;
}

/** Tên các hàm app.* một migration tạo, chép lại, đổi tên hay vá tại chỗ. */
export function touchedFunctions(sql: string): Set<string> {
  return new Set([...namesBy(REWRITE, sql), ...namesBy(PATCH, sql)]);
}

/** Chỉ các hàm migration CHÉP LẠI cả thân hoặc đổi tên (không tính vá tại chỗ). */
export function rewrittenFunctions(sql: string): Set<string> {
  return namesBy(REWRITE, sql);
}

/**
 * Migration của PR mang số NHỎ hơn migration đã có trên main mà đụng cùng hàm: trên staging, bản chính (db push --include-all)
 * nó chạy SAU, nên đè thân mới hơn (vụ #1739 mig 1010 sau 1011). CI dựng DB theo số nên không thấy. Trả danh sách cảnh báo.
 * Chỉ xét migration của PR CHÉP LẠI thân hoặc đổi tên hàm; vá tại chỗ chạy muộn không đè nên không báo (Tester 07:12).
 */
export function outOfOrderTouches(main: [string, string][], added: [string, string][]): Finding[] {
  const maxMain = Math.max(0, ...main.map(([f]) => migNo(f)));
  const found: Finding[] = [];
  for (const [file, sql] of added) {
    const no = migNo(file);
    if (no >= maxMain) continue;
    const mine = rewrittenFunctions(sql);
    for (const [mf, msql] of main) {
      if (migNo(mf) <= no) continue;
      for (const fn of touchedFunctions(msql))
        if (mine.has(fn))
          found.push({
            fn,
            file,
            issue: `số ${no} nhỏ hơn ${migNo(mf)} trên main (${mf}) cùng đụng hàm này: trên staging sẽ chạy SAU và đè`,
          });
    }
  }
  return found;
}

const git = (...args: string[]) =>
  execFileSync('git', args, { encoding: 'utf8', maxBuffer: 1 << 28 }); // allow-number: bộ đệm đọc git

/** --so-voi <nhánh gốc>: phát lại migration theo THỨ TỰ CHẠY trên staging (main trước, migration mới của nhánh này sau). */
function loadAgainst(base: string): { main: [string, string][]; added: [string, string][] } {
  const dir = 'supabase/migrations';
  const onBase = git('ls-tree', '--name-only', `${base}:${dir}`)
    .split('\n')
    .filter((f) => f.endsWith('.sql'))
    .sort();
  const known = new Set(onBase);
  const main = onBase.map((f): [string, string] => [f, git('show', `${base}:${dir}/${f}`)]);
  const added = readdirSync(dir)
    .filter((f) => f.endsWith('.sql') && !known.has(f))
    .sort()
    .map((f): [string, string] => [f, readFileSync(join(dir, f), 'utf8')]);
  return { main, added };
}

if (import.meta.main) {
  const flag = process.argv.indexOf('--so-voi');
  let files: [string, string][];
  let order: Finding[] = [];
  if (flag >= 0) {
    const { main, added } = loadAgainst(process.argv[flag + 1] ?? 'origin/main');
    files = [...main, ...added];
    order = outOfOrderTouches(main, added);
  } else {
    const dir = process.argv[2] ?? 'supabase/migrations';
    files = readdirSync(dir)
      .filter((f) => f.endsWith('.sql'))
      .sort()
      .map((f): [string, string] => [f, readFileSync(join(dir, f), 'utf8')]);
  }
  const found = [
    ...findLostPatches(files),
    ...order,
    ...tempFunctionsWithoutDrop(files),
    ...patchCommentTails(files),
  ];
  for (const x of found) console.log(`${x.fn}\t${x.file}\t${x.issue}`);
  console.log(
    found.length === 0
      ? 'Không mất bản vá nào.'
      : `${found.length} chỗ mất vá hoặc chạy sai thứ tự.`,
  );
  process.exitCode = found.length === 0 ? 0 : 1;
}
