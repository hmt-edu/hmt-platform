// QT-14: đổi ngày ↔ chuỗi theo giờ địa phương (không lệch múi giờ), nhãn phạm vi, khoảng ngày của năm.
import { describe, expect, it } from 'vitest';
import {
  branchOptions,
  fromIso,
  groupDateLabel,
  groupHolidays,
  groupScopeLabel,
  scopeLabel,
  toIso,
  yearRange,
  type Holiday,
} from './holidayLogic';

const h = (branch: string | null): Holiday => ({
  id: '1',
  holiday_date: '2026-11-20',
  name: 'Ngày Nhà giáo',
  branch_id: branch,
  is_active: true,
  batch_id: null,
});

describe('QT-14 ngày nghỉ lễ', () => {
  it('đổi ngày qua lại không lệch ngày (đầu và cuối năm)', () => {
    for (const iso of ['2026-01-01', '2026-11-20', '2026-12-31']) {
      expect(toIso(fromIso(iso))).toBe(iso);
    }
  });
  it('nhãn phạm vi: rỗng là Mọi cơ sở, có cơ sở thì mã cơ sở', () => {
    expect(scopeLabel(h(null), () => 'CS5')).toBe('Mọi cơ sở');
    expect(scopeLabel(h('b5'), () => 'CS5')).toBe('CS5');
  });
  it('khoảng ngày của năm', () => {
    expect(yearRange(2026)).toEqual({ from: '2026-01-01', to: '2026-12-31' });
  });
  it('ô chọn cơ sở: viết như thanh trên, xếp theo mã số (dòng 98)', () => {
    const b = (code: string) => ({ id: code.toLowerCase(), code, name: `Tên ${code}` });
    expect(branchOptions([b('CS5'), b('CS3'), b('CS10'), b('CS1')])).toEqual([
      { value: 'cs1', label: 'CS1 Tên CS1' },
      { value: 'cs3', label: 'CS3 Tên CS3' },
      { value: 'cs5', label: 'CS5 Tên CS5' },
      { value: 'cs10', label: 'CS10 Tên CS10' },
    ]);
  });
});

// Soi UX 2 (SOI2_CH06_danh_sach, mig 1054): các ngày thêm cùng một lần hiện một dòng «từ–đến».
describe('Ngày nghỉ gộp theo lần thêm', () => {
  const row = (id: string, date: string, branch: string | null, batch: string | null): Holiday => ({
    id,
    holiday_date: date,
    name: batch ? 'Tết Nguyên đán' : 'Lẻ',
    branch_id: branch,
    is_active: true,
    batch_id: batch,
  });
  const fmt = (iso: string) => iso.split('-').reverse().join('/');

  it('cùng lần thêm gộp một dòng, ngày từ–đến; dòng lẻ giữ riêng', () => {
    const groups = groupHolidays([
      row('a', '2027-02-08', null, 'b1'),
      row('b', '2027-02-06', null, 'b1'),
      row('c', '2027-02-07', null, 'b1'),
      row('d', '2027-01-01', null, null),
    ]);
    expect(groups.map((g) => groupDateLabel(g, fmt))).toEqual([
      '01/01/2027',
      '06/02/2027–08/02/2027',
    ]);
    expect(groups[0]?.single?.id).toBe('d');
    expect(groups[1]?.batchId).toBe('b1');
    expect(groups[1]?.single).toBeNull();
  });

  it('nhiều cơ sở ghi các cơ sở, không lặp; mọi cơ sở ghi «Mọi cơ sở»', () => {
    const [g] = groupHolidays([
      row('a', '2027-04-30', 'cs1', 'b2'),
      row('b', '2027-04-30', 'cs5', 'b2'),
      row('c', '2027-05-01', 'cs1', 'b2'),
    ]);
    expect(g && groupScopeLabel(g, (id) => id.toUpperCase())).toBe('CS1, CS5');
    const [all] = groupHolidays([row('x', '2027-01-01', null, null)]);
    expect(all && groupScopeLabel(all, (id) => id)).toBe('Mọi cơ sở');
  });
});
