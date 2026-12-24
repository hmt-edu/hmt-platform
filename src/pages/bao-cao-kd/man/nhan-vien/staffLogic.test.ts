// Màn «So sánh nhân viên» (mig 1089): hàng tiến độ, chữ «đạt / mục tiêu», tỉ lệ chốt sau test, câu kết luận. Số là dữ liệu giả.
import { describe, expect, it } from 'vitest';
import type { StaffCompare, StaffCompareRow } from './staffData';
import {
  closeRate,
  closeTitle,
  inSentence,
  kpiOf,
  progressRows,
  progressTitle,
  staffName,
} from './staffLogic';

const TR = 1_000_000; // allow-number: một triệu đồng (dữ liệu giả)
const row = (
  key: string | null,
  name: string | null,
  o: Partial<StaffCompareRow> = {},
): StaffCompareRow => ({
  key,
  name,
  hs: 0,
  hs_target: null,
  new: 0,
  new_target: null,
  renew: 0,
  renew_target: null,
  rate: null,
  rate_due: 0,
  rate_chot: 0,
  rate_target: null,
  tested: 0,
  closed: 0,
  open: 0,
  hs_status: null,
  new_status: null,
  renew_status: null,
  rate_status: null,
  ...o,
});

const d: StaffCompare = {
  meta: {
    tier: 'T2',
    from: '2026-12-01',
    to: '2026-12-24',
    days_total: 31,
    days_elapsed: 24,
    as_of: '2026-12-24',
  },
  staff: [
    row('a', 'Nhân viên A', {
      hs: 6,
      hs_target: 8,
      new: 40 * TR,
      new_target: 50 * TR,
      tested: 10,
      closed: 6,
      rate: 62.5,
      rate_target: 80,
      rate_status: 'XAU',
    }),
    row('b', 'Nhân viên B', { hs: 9, hs_target: 8, tested: 12, closed: 3 }),
    row('c', 'Nhân viên C', { hs: 2 }),
  ],
  total: row(null, null, { hs: 17, hs_target: 16, tested: 22, closed: 9 }),
};

describe('Màn So sánh nhân viên (mig 1089)', () => {
  it('tiến độ chỉ gồm người đã có mục tiêu, xếp theo % đạt', () => {
    const p = progressRows(d, 'hs');
    expect(p.map((x) => x.r.key)).toEqual(['b', 'a']);
    expect(p[0]?.v).toBeCloseTo(9 / 8); // allow-number: dữ liệu giả
  });
  it('câu kết luận nêu người dẫn đầu và người cần kèm', () => {
    expect(progressTitle(progressRows(d, 'hs'), 'HS mới')).toBe(
      'Nhân viên B dẫn đầu, Nhân viên A cần kèm về HS mới',
    );
    expect(progressTitle(progressRows(d, 'tt'), 'DS tái tục')).toBe(
      'Chưa có mục tiêu DS tái tục theo nhân viên',
    );
  });
  it('chữ tỉ lệ tái tục theo %, trạng thái xấu đổi sang mã màu', () => {
    expect(kpiOf(d.staff[0] as StaffCompareRow, 'tl')).toMatchObject({
      val: '62,5%',
      tgt: '80,0%',
      st: 'b',
    });
    expect(kpiOf(d.staff[0] as StaffCompareRow, 'ds')).toMatchObject({
      val: '40 tr',
      tgt: '50 tr',
    });
  });
  it('chặn: chưa có mục tiêu thì không có chữ mục tiêu; chưa có phiếu thì tỉ lệ «—»', () => {
    expect(kpiOf(d.staff[2] as StaffCompareRow, 'hs').tgt).toBe('');
    expect(kpiOf(d.staff[2] as StaffCompareRow, 'tl').val).toBe('—');
  });
  it('tỉ lệ chốt sau test = HS mới sau test ÷ đã test; chưa ai test thì null', () => {
    expect(closeRate({ tested: 12, closed: 3 })).toBe(0.25); // allow-number: dữ liệu giả
    expect(closeRate({ tested: 0, closed: 0 })).toBeNull();
    expect(closeTitle(d)).toBe('Nhân viên B chốt 25% sau test, thấp nhất');
  });
  it('chữ viết tắt HS, DS giữ hoa giữa câu; nhãn thường hạ chữ đầu (Chat 15:48)', () => {
    expect(inSentence('HS mới')).toBe('HS mới');
    expect(inSentence('DS tái tục')).toBe('DS tái tục');
    expect(inSentence('Tỉ lệ tái tục')).toBe('tỉ lệ tái tục');
    expect(progressTitle([], 'HS mới')).toBe('Chưa có mục tiêu HS mới theo nhân viên');
  });
  it('chặn: tài khoản không có tên không hiện mã máy', () => {
    expect(staffName({ name: null })).toBe('Chưa rõ người phụ trách');
  });
});
