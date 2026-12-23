import { describe, expect, it } from 'vitest';
import {
  addMonths,
  draftFromPrevious,
  draftFromSaved,
  draftTotals,
  emptyDraft,
  monthEnded,
  monthLabel,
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
    expect(draftTotals(draftFromSaved(rows))).toEqual({ HS_MOI: 7, DS_MOI: 90, DS_TAI_TUC: 0 });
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
    expect(d.a).toEqual({ HS_MOI: 5, DS_MOI: null, DS_TAI_TUC: null });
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
