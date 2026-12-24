// Màn «Doanh số, HS mới» (mig 1076): nhãn «Chưa ghi», hàng biểu đồ, câu kết luận, bảng nguồn. Số là dữ liệu giả.
import { describe, expect, it } from 'vitest';
import type { SaleDimRow, SalesBreakdown } from './salesData';
import {
  groupName,
  hsRows,
  hsTitle,
  revRows,
  revTitle,
  sourceSeries,
  sourceTable,
  sourceTitle,
  trendTitle,
} from './salesLogic';

const TR = 1_000_000; // allow-number: một triệu đồng (dữ liệu giả)
const row = (key: string | null, name: string | null, o: Partial<SaleDimRow> = {}): SaleDimRow => ({
  key,
  name,
  unset: key == null,
  new: 0,
  renew: 0,
  renew_out: 0,
  hs: 0,
  cmp_new: 0,
  cmp_renew: 0,
  cmp_renew_out: 0,
  cmp_hs: 0,
  ...o,
});

const data: SalesBreakdown = {
  meta: {
    tier: 'T2',
    from: '2026-12-01',
    to: '2026-12-24',
    cmp_from: '2026-11-01',
    cmp_to: '2026-11-24',
    as_of: '2026-12-24',
    branches: [],
  },
  totals: {
    new: 60 * TR,
    renew: 40 * TR,
    renew_out: 0,
    hs: 10,
    cmp_new: 0,
    cmp_renew: 0,
    cmp_renew_out: 0,
    cmp_hs: 0,
  },
  dims: {
    source: [
      row('GT', 'Giới thiệu', { new: 40 * TR, hs: 6 }),
      row('FB', 'Facebook', { new: 20 * TR, hs: 3 }),
      row(null, null, { hs: 1, renew: 40 * TR }),
    ],
    channel: [],
    campaign: [],
    staff: [
      row('u1', 'Nhân viên A', { new: 40 * TR, renew: 30 * TR, hs: 6 }),
      row('u2', 'Nhân viên B', { new: 20 * TR, renew: 10 * TR, hs: 4 }),
    ],
    grade: [row('K08', 'Lớp 8', { new: 60 * TR, renew: 40 * TR, hs: 10 })],
    kind: [row('MOI', null, { new: 60 * TR, hs: 10 }), row('TAI_TUC', null, { renew: 40 * TR })],
  },
  source_close: [
    { key: 'FB', name: 'Facebook', unset: false, opps: 30, closed: 3 },
    { key: 'GT', name: 'Giới thiệu', unset: false, opps: 10, closed: 5 },
  ],
  source_months: [
    {
      month: '2026-11-01',
      items: [
        { key: 'FB', unset: false, value: 50 * TR },
        { key: 'GT', unset: false, value: 30 * TR },
      ],
    },
    {
      month: '2026-12-01',
      items: [
        { key: 'FB', unset: false, value: 20 * TR },
        { key: 'GT', unset: false, value: 40 * TR },
      ],
    },
  ],
  staff_test: [],
  staff_open: [],
};

describe('Màn Doanh số, HS mới (mig 1076)', () => {
  it('nhóm trống ghi «Chưa ghi …» theo chiều; loại đơn ghi tên tiếng Việt', () => {
    expect(groupName('source', row(null, null))).toBe('Chưa ghi nguồn');
    expect(groupName('staff', row(null, null))).toBe('Chưa ghi nhân viên');
    expect(groupName('kind', row('TAI_TUC', null))).toBe('Tái tục');
  });
  it('theo nguồn chỉ tính đơn tuyển mới: nhóm chỉ có tái tục bị bỏ khỏi biểu đồ', () => {
    const r = revRows(data, 'nguon');
    expect(r.map((x) => x.name)).toEqual(['Giới thiệu', 'Facebook']);
    expect(r.every((x) => x.b === 0)).toBe(true);
  });
  it('theo nhân viên có cả phần Mới và Tái tục', () => {
    expect(revRows(data, 'nv')[0]).toEqual({
      name: 'Nhân viên A',
      a: 40 * TR,
      b: 30 * TR,
      unset: false,
    });
  });
  it('câu kết luận doanh số theo từng chiều', () => {
    expect(revTitle(data, 'nguon')).toBe('Giới thiệu mang về 67% doanh số tuyển mới');
    expect(revTitle(data, 'nv')).toBe('Nhân viên A dẫn đầu cả tuyển mới lẫn tái tục');
    expect(revTitle(data, 'loai')).toBe('Tái tục chiếm 40% doanh số kỳ này');
  });
  it('HS mới: «Chưa ghi nguồn» vẫn có hàng, câu kết luận bỏ nhóm trống', () => {
    expect(hsRows(data, 'nguon').map((x) => x.name)).toEqual([
      'Giới thiệu',
      'Facebook',
      'Chưa ghi nguồn',
    ]);
    expect(hsTitle(data, 'nguon')).toBe('Giới thiệu ra 6 trên 10 học sinh mới');
  });
  it('đường theo nguồn đổi sang triệu và câu kết luận bắt nguồn giảm mạnh nhất', () => {
    const s = sourceSeries(data, 5); // allow-number: số đường tối đa
    expect(s[0]).toEqual({ name: 'Facebook', values: [50, 20] }); // allow-number: triệu đồng giả
    expect(trendTitle(s, ['11/26', '12/26'])).toBe(
      'Facebook giảm từ 50 tr xuống 20 tr trong 1 tháng',
    );
  });
  it('bảng nguồn: tỉ lệ chốt = chốt ÷ cơ hội; nguồn nhiều cơ hội nhất mà chốt thấp nhất thì nói thẳng', () => {
    const t = sourceTable(data);
    expect(t[0]).toMatchObject({ name: 'Facebook', opps: 30, hs: 3, rate: 0.1 }); // allow-number: dữ liệu giả
    expect(t.at(-1)?.unset).toBe(true);
    expect(sourceTitle(t)).toBe('Facebook nhiều cơ hội nhất nhưng tỉ lệ chốt thấp nhất');
  });
});
