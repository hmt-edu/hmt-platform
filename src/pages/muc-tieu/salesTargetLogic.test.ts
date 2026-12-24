import { describe, expect, it } from 'vitest';
import {
  addMonths,
  draftFromPrevious,
  draftFromSaved,
  draftTotals,
  achievedTotals,
  emptyDraft,
  formatRate,
  monthEnded,
  monthLabel,
  parseRate,
  rowChanged,
  savePayload,
  type SalesTargetRow,
} from './salesTargetLogic';

const row = (
  id: string,
  targets: SalesTargetRow['targets'],
  prev: SalesTargetRow['prev_targets'] = null,
): SalesTargetRow => ({
  user_id: id,
  name: `NV ${id}`,
  role_name: null,
  targets,
  prev_targets: prev,
  achieved: { hs_moi: 0, ds_moi: 0, ds_tai_tuc: 0 },
});

describe('CH-10 Mục tiêu tháng: tháng', () => {
  it('cộng trừ tháng qua năm', () => {
    expect(addMonths('2026-12-01', 1)).toBe('2027-01-01');
    expect(addMonths('2027-01-01', -1)).toBe('2026-12-01');
    expect(monthLabel('2027-01-01')).toBe('01/2027');
  });
  it('tháng đã qua thì cảnh báo, tháng này và tháng sau thì không', () => {
    expect(monthEnded('2026-11-01', '2026-12-21')).toBe(true);
    expect(monthEnded('2026-12-01', '2026-12-21')).toBe(false);
    expect(monthEnded('2027-01-01', '2026-12-21')).toBe(false);
  });
});

describe('CH-10 Mục tiêu tháng: bản nháp', () => {
  const rows = [
    row('a', { HS_MOI: 7, DS_MOI: 90 }, { HS_MOI: 5 }),
    row('b', null, { DS_TAI_TUC: 30 }),
  ];

  it('tổng cơ sở tự cộng, ô trống tính 0', () => {
    expect(draftTotals(draftFromSaved(rows), rows)).toEqual({
      HS_MOI: 7,
      DS_MOI: 90,
      DS_TAI_TUC: 0,
      TI_LE_TAI_TUC: null,
    });
  });
  it('chưa sửa gì thì không có ô nào để lưu', () => {
    const d = draftFromSaved(rows);
    expect(savePayload(rows, d)).toEqual([]);
    expect(rows.some((r) => rowChanged(r, d))).toBe(false);
  });
  it('sửa một ô: chỉ gửi ô đó, dòng đó tô nền', () => {
    const d = draftFromSaved(rows);
    d.a!.HS_MOI = 8;
    expect(savePayload(rows, d)).toEqual([{ user_id: 'a', kind: 'HS_MOI', value: '8' }]);
    expect(rowChanged(rows[0]!, d)).toBe(true);
    expect(rowChanged(rows[1]!, d)).toBe(false);
  });
  it('xoá trắng ô đã có số: gửi rỗng (DB tính 0)', () => {
    const d = draftFromSaved(rows);
    d.a!.DS_MOI = null;
    expect(savePayload(rows, d)).toEqual([{ user_id: 'a', kind: 'DS_MOI', value: '' }]);
  });
  it('chép từ tháng trước: lấy số tháng trước, người không có số để trống', () => {
    const d = draftFromPrevious(rows);
    expect(d.a).toEqual({ HS_MOI: 5, DS_MOI: null, TI_LE_TAI_TUC: null, DS_TAI_TUC: null });
    expect(savePayload(rows, d)).toEqual([
      { user_id: 'a', kind: 'HS_MOI', value: '5' },
      { user_id: 'a', kind: 'DS_MOI', value: '' },
      { user_id: 'b', kind: 'DS_TAI_TUC', value: '30' },
    ]);
  });
  it('nhập từ đầu: bảng trống, chưa có gì để lưu', () => {
    expect(savePayload([rows[1]!], emptyDraft([rows[1]!]))).toEqual([]);
  });
  it('gõ 0 vào ô chưa đặt: vẫn lưu (tháng có mục tiêu)', () => {
    const d = emptyDraft([rows[1]!]);
    d.b!.HS_MOI = 0;
    expect(savePayload([rows[1]!], d)).toEqual([{ user_id: 'b', kind: 'HS_MOI', value: '0' }]);
  });
});

describe('Mig 1075 (BC-3): mục tiêu Tỉ lệ tái tục', () => {
  const withRenew = (
    id: string,
    rate: number | undefined,
    due: number,
    prevChot = 0,
    prevDue = 0,
  ): SalesTargetRow => ({
    ...row(id, rate === undefined ? null : { TI_LE_TAI_TUC: rate }),
    renew: { due, prev_chot: prevChot, prev_due: prevDue },
  });

  it('gõ %, một chữ số lẻ, dấu phẩy kiểu Việt: lưu phần nghìn', () => {
    expect(parseRate('85,5')).toEqual({ ok: true, value: 855 });
    expect(parseRate('85.5')).toEqual({ ok: true, value: 855 });
    expect(parseRate(' 85 ')).toEqual({ ok: true, value: 850 });
    expect(parseRate('100')).toEqual({ ok: true, value: 1000 });
    expect(parseRate('')).toEqual({ ok: true, value: null });
  });
  it('chặn: chữ thừa hoặc sai mẫu thì báo sai, không cắt bớt (rà soát 13:09)', () => {
    for (const t of ['85,57', '85,', '85x', 'abc', '-5', '8 5', '85,5,1', '100,1', '101'])
      expect(parseRate(t)).toEqual({ ok: false });
    expect(formatRate(855)).toBe('85,5');
    expect(formatRate(800)).toBe('80');
  });
  it('tỉ lệ cơ sở = trung bình có trọng số theo em đến lượt, KHÔNG cộng %', () => {
    // Bản mẫu 24/12: 15 em × 75%, 13 em × 75%, 12 em × 70% → 73,5%.
    const rows = [withRenew('a', 750, 15), withRenew('b', 750, 13), withRenew('c', 700, 12)];
    expect(draftTotals(draftFromSaved(rows), rows).TI_LE_TAI_TUC).toBe(735);
  });
  it('người không có em đến lượt hay chưa đặt tỉ lệ thì không vào trung bình', () => {
    const rows = [withRenew('a', 800, 10), withRenew('b', 500, 0), withRenew('c', undefined, 9)];
    expect(draftTotals(draftFromSaved(rows), rows).TI_LE_TAI_TUC).toBe(800);
    expect(draftTotals(draftFromSaved([rows[1]!]), [rows[1]!]).TI_LE_TAI_TUC).toBeNull();
  });
  it('tỉ lệ đã đạt tháng trước của cơ sở = tổng đã chốt ÷ tổng đến lượt', () => {
    const rows = [withRenew('a', 800, 10, 1, 2), withRenew('b', 800, 10, 2, 2)];
    expect(achievedTotals(rows).ti_le_tai_tuc).toBe(750);
    expect(achievedTotals([row('x', null)]).ti_le_tai_tuc).toBeNull();
  });
  it('sửa ô tỉ lệ: gửi phần nghìn', () => {
    const rows = [withRenew('a', undefined, 5)];
    const d = draftFromSaved(rows);
    d.a!.TI_LE_TAI_TUC = 855;
    expect(savePayload(rows, d)).toEqual([{ user_id: 'a', kind: 'TI_LE_TAI_TUC', value: '855' }]);
  });
});
