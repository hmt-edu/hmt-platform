// Soi UX CSKH dòng 9 (Chat 14:53 23/12): ticket Đang xử lý bấm «Đã đóng» vẫn mở hộp đóng, điền xong mới bị máy chủ chặn.
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import {
  TICKET_TRANSITIONS,
  canMoveTicket,
  ticketNextSteps,
  ticketStepLockedReason,
} from './ticketTransitions';

// Đường dẫn tính từ thư mục gốc repo (Vitest chạy ở đó), như bài viewBranchScreens.
const MIG_DIR = 'supabase/migrations';

/** Bảng cặp chuyển trong bản mới nhất của app.change_ticket_status. */
function dbPairs(): string[] {
  const files = readdirSync(MIG_DIR)
    .filter((f) => f.endsWith('.sql'))
    .sort()
    .filter((f) =>
      readFileSync(join(MIG_DIR, f), 'utf8').includes('function app.change_ticket_status('),
    );
  const sql = readFileSync(join(MIG_DIR, files.at(-1) ?? ''), 'utf8');
  const body = sql.slice(sql.indexOf('function app.change_ticket_status('));
  const block = body.slice(
    body.indexOf('v_ok := (t.status_code, p_to) in ('),
    body.indexOf('if not v_ok'),
  );
  return [...block.matchAll(/\('([A-Z_]+)', '([A-Z_]+)'\)/g)].map((m) => `${m[1]}>${m[2]}`).sort();
}

const name = (code: string) =>
  ({ DA_XU_LY: 'Đã xử lý', DANG_XU_LY: 'Đang xử lý', CHO_THONG_TIN: 'Chờ thông tin' })[code] ??
  code;

describe('cặp chuyển trạng thái ticket', () => {
  it('bảng ở giao diện trùng bảng của hàm DB mới nhất', () => {
    const ui = TICKET_TRANSITIONS.map(([a, b]) => `${a}>${b}`).sort();
    expect(dbPairs().length).toBeGreaterThan(0);
    expect(ui).toEqual(dbPairs());
  });

  it('Đang xử lý không đóng thẳng: khoá bước, nói phải qua Đã xử lý', () => {
    expect(canMoveTicket('DANG_XU_LY', 'DA_DONG')).toBe(false);
    expect(ticketStepLockedReason('DANG_XU_LY', 'DA_DONG', name)).toBe(
      'Chuyển sang «Đã xử lý» (ghi kết quả) trước rồi mới đóng.',
    );
  });

  it('cặp hợp lệ và bước hiện tại không khoá', () => {
    expect(ticketStepLockedReason('DA_XU_LY', 'DA_DONG', name)).toBeUndefined();
    expect(ticketStepLockedReason('DANG_XU_LY', 'DA_XU_LY', name)).toBeUndefined();
    expect(ticketStepLockedReason('DANG_XU_LY', 'DANG_XU_LY', name)).toBeUndefined();
  });

  it('các ca khác nêu bước phải làm', () => {
    expect(ticketStepLockedReason('MOI', 'DANG_XU_LY', name)).toBe(
      'Giao ticket (chọn đội, người phụ trách) trước.',
    );
    expect(ticketStepLockedReason('DA_DONG', 'DA_XU_LY', name)).toBe(
      'Ticket đã đóng: bấm «Mở lại» để xử lý tiếp.',
    );
    expect(ticketStepLockedReason('CHO_THONG_TIN', 'DA_XU_LY', name)).toBe(
      'Từ «Chờ thông tin» chưa chuyển thẳng sang «Đã xử lý» được.',
    );
  });

  // Soi UX CSKH dòng 7 (khung SOI2_CS02_*): nút bước kế trên thanh nút, dải trạng thái chỉ để xem.
  it('nút bước kế theo trạng thái: chính là bước tiến, chỉ gồm cặp hợp lệ', () => {
    const labels = (from: string) =>
      ticketNextSteps(from, name).map((s) => `${s.primary ? '*' : ''}${s.label}`);
    expect(labels('MOI')).toEqual(['*Giao việc']);
    expect(labels('DA_GIAO')).toEqual(['*Bắt đầu xử lý']);
    expect(labels('DANG_XU_LY')).toEqual(['*Đã xử lý', 'Chờ thông tin']);
    expect(labels('CHO_THONG_TIN')).toEqual(['*Tiếp tục xử lý']);
    expect(labels('DA_XU_LY')).toEqual(['*Đóng']);
    expect(labels('DA_DONG')).toEqual([]);
    expect(labels('DA_HUY')).toEqual([]);
    for (const from of ['MOI', 'DA_GIAO', 'DANG_XU_LY', 'CHO_THONG_TIN', 'DA_XU_LY'])
      for (const s of ticketNextSteps(from, name)) expect(canMoveTicket(from, s.to)).toBe(true);
  });
});
