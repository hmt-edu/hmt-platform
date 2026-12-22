// Dò bản vá động bị mất (Chat giao 23/12/2026): mig 616, 697, 759, 999, 1006, 1009, 1011, 1013 sửa thân hàm ngay trên DB bằng pg_get_functiondef + replace,
// nên thân trong file migration cũ không có vá; mig 862–865 ghi phạm vi cơ sở thành viên. Chép lại hàm từ file cũ là mất vá.
// Script phát lại các file migration theo thứ tự tên, lấy thân CUỐI của mỗi hàm app.*, rồi kiểm từng vá.
// Chạy: node scripts/do-va-mat.ts [thư mục migration]. Có lỗi thì in danh sách và thoát mã 1. Bài pgTAP cùng luật: 000_canh_ban_va_dong.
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
  const found: Finding[] = [];
  for (const [fn, { file, body }] of [...last].sort(([a], [b]) => a.localeCompare(b))) {
    const no = migNo(file);
    const bad =
      no <= 616 ? 0 : (body.match(STAFF)?.length ?? 0) - (body.match(STAFF_OK)?.length ?? 0);
    if (bad > 0)
      found.push({
        fn,
        file,
        issue: `616: ${bad} chỗ «student_code is null» thiếu «parent_code is null»`,
      });
    for (const [f, old] of OLD_697)
      if (no > 697 && f === fn && body.includes(old))
        found.push({ fn, file, issue: `697: còn chữ cũ «${old}»` });
    if (no > 759 && fn === 'import_one_opportunity' && body.includes("'ban giam doc'"))
      found.push({ fn, file, issue: '759: còn suy loại nguồn «BGĐ»' });
    // Mig 1011 (R-GV-13) vá động: thân ghi sau 1011 phải giữ cắt mã cũ và chặn tìm search_text cho DUOC_PHAN_CONG.
    if (no > 1011 && SAFE_REF_1011.includes(fn) && !body.includes('legacy_ref_safe'))
      found.push({ fn, file, issue: '1011: mất legacy_ref_safe (mã cũ có SĐT tới giáo viên)' });
    if (
      no > 1011 &&
      SEARCH_1011.includes(fn) &&
      (body.match(SEARCH)?.length ?? 0) !== (body.match(SEARCH_OK)?.length ?? 0)
    )
      found.push({ fn, file, issue: '1011: giáo viên lại tìm được theo search_text' });
    for (const [mig, fns] of VN_DATE)
      if (no > mig && fns.includes(fn) && /\bcurrent_date\b/i.test(body))
        found.push({
          fn,
          file,
          issue: `${mig}: lại so ngày bằng current_date (ngày UTC), không theo giờ Việt Nam`,
        });
    if (no > 1013 && fn === 'get_class_record' && !body.includes('class_projected_end_date'))
      found.push({ fn, file, issue: '1013: mất «Kết thúc dự kiến» tính từ Time Table' });
    if (hadMember.has(fn) && !MEMBER.test(body))
      found.push({ fn, file, issue: '862–865: bản trước có cơ sở thành viên, bản cuối mất' });
  }
  return found;
}

if (import.meta.main) {
  const dir = process.argv[2] ?? 'supabase/migrations';
  const files = readdirSync(dir)
    .filter((f) => f.endsWith('.sql'))
    .sort()
    .map((f): [string, string] => [f, readFileSync(join(dir, f), 'utf8')]);
  const found = findLostPatches(files);
  for (const x of found) console.log(`${x.fn}\t${x.file}\t${x.issue}`);
  console.log(found.length === 0 ? 'Không mất bản vá nào.' : `${found.length} chỗ mất vá.`);
  process.exitCode = found.length === 0 ? 0 : 1;
}
