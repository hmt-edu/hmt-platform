// Kiểm màn Chi tiết cơ sở (14.3) phần Kết quả, Tuyển sinh: dữ liệu giả theo khuôn app.report_business / app.report_cohort.
import { render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { TipProvider } from '../charts/core';
import {
  cohortLabel,
  cohortTitle,
  cumInput,
  heatRows,
  ratio,
  smallThreshold,
  worstStep,
} from './t2Logic';
import type { CohortGroup, KetQua, Section, TuyenSinh } from './useT2Data';

const meta = { days_total: 31, days_elapsed: 21, as_of: '2026-12-21' };
const kq: Section<KetQua> = {
  meta,
  metrics: {
    notes: [],
    M01_DOANH_SO: {
      value: 300_000_000,
      cmp: 250_000_000,
      target: 500_000_000,
      pace_target: 338_709_677,
      forecast: 442_857_143,
      status: 'CHU_Y',
      parts: { new: 200_000_000, renew: 90_000_000, renew_out: 10_000_000, paid: 280_000_000 },
      by_dim: { kind: [], staff: [], source: [], grade: [] },
      series: {
        daily: [
          { day: '2026-12-01', value: 10_000_000 },
          { day: '2026-12-02', value: 30_000_000 },
        ],
        months12: [
          {
            month: '2026-12-01',
            new: 200_000_000,
            renew: 90_000_000,
            renew_out: 10_000_000,
            hs_new: 10,
            target: 500_000_000,
          },
        ],
      },
    },
    M02_HS_MOI: {
      value: 10,
      cmp: 8,
      target: 20,
      status: 'XAU',
      by_dim: { source: [{ key: 'FB', name: 'Nguồn giả A', value: 6 }], staff: [] },
    },
    M03_DS_TREN_HS_MOI: {
      value: 20_000_000,
      cmp: 19_000_000,
      status: null,
      system_avg: 18_000_000,
    },
    M04_CHIET_KHAU: {
      value: 8.5,
      cmp: 9,
      status: null,
      system_avg: 7,
      by_dim: {
        staff: [
          { key: 'a', name: 'Nhân viên giả A', value: 14.2, n: 5, status: 'XAU' },
          { key: 'b', name: 'Nhân viên giả B', value: 6.1, n: 4, status: 'TOT' },
        ],
      },
    },
  },
};
const ts: Section<TuyenSinh> = {
  meta,
  metrics: {
    notes: [],
    M05_SO_DAT_BUOC: {
      value: [
        { step: 'KHACH_MOI', count: 100 },
        { step: 'CO_HOI', count: 60 },
        { step: 'HEN_TEST', count: 40 },
        { step: 'DA_TEST', count: 30 },
        { step: 'CHOT', count: 12 },
      ],
      cmp: null,
      status: null,
      imported_count: 0,
    },
    M06_TI_LE_QUA_BUOC: {
      value: [
        { step: 'CO_HOI', value: 60, n: 100, system_avg: 62, status: 'TOT' },
        { step: 'HEN_TEST', value: 66.7, n: 60, system_avg: 70, status: 'TOT' },
        { step: 'DA_TEST', value: 75, n: 40, system_avg: 74, status: 'TOT' },
        { step: 'CHOT', value: 40, n: 30, system_avg: 55, status: 'XAU' },
      ],
      cmp: null,
      status: null,
    },
    M07_HS_DA_TEST: {
      value: 25,
      cmp: 20,
      status: null,
      close_rate: { value: 40, n: 25, system_avg: 50, status: 'XAU' },
      by_dim: {
        level: [
          { key: 'L1', name: 'Mức giả 1', value: 10 },
          { key: 'L2', name: 'Mức giả 2', value: 15 },
        ],
      },
    },
    M08_CO_HOI_MAT: {
      value: 9,
      cmp: 7,
      status: null,
      by_dim: {
        reason: [
          { group: 'KHONG_NHU_CAU', key: 'L3E', name: 'Lý do giả lớn', value: 6, by_step: {} },
          { group: 'HUY_TEST', key: 'X', name: 'Lý do giả nhỏ', value: 3, by_step: {} },
        ],
      },
    },
  },
};
const cohort: CohortGroup[] = [
  { start: '2026-11-30', n: 30, pre: false, small: false, vals: [10, 30, 50], external_l8d: 0 },
  { start: '2026-12-01', n: 25, pre: false, small: false, vals: [10, 30, 50], external_l8d: 0 },
  { start: '2026-12-02', n: 5, pre: false, small: true, vals: [0, 10, 20], external_l8d: 0 },
  { start: '2026-12-03', n: 4, pre: false, small: true, vals: [0, 10, 20], external_l8d: 0 },
];

vi.mock('../reportContext', () => ({
  useReport: () => ({
    period: {
      from: '2026-12-01',
      to: '2026-12-31',
      partial: true,
      days: 31,
      elapsed: 21,
      pace: 21 / 31,
    },
    cmp: 'prev',
    month: '2026-12',
    branch: { id: 'b4', code: 'CS4', name: 'Cơ sở giả', slot: 4 },
    refreshKey: 0,
    setBusy: () => undefined,
    goTo: () => undefined,
  }),
}));
vi.mock('./useT2Data', () => ({
  useT2Section: (section: string) => ({
    data: section === 'KET_QUA' ? kq : ts,
    isError: false,
    isFetching: false,
    refetch: () => undefined,
  }),
  useT2Cohort: () => ({
    data: {
      meta: { groups: 4, cols: 3, as_of: '2026-12-21' },
      branches: [{ id: 'b4', code: 'CS4', history_start: null, cohorts: cohort }],
    },
    isError: false,
  }),
}));
vi.mock('../ReportPages', () => ({
  ReportSection: ({ k, children }: { k: string; children?: React.ReactNode }) => (
    <section data-sec={k}>{children}</section>
  ),
}));

const { BranchSections } = await import('./BranchSections');

describe('Chi tiết cơ sở · Kết quả, Tuyển sinh (14.3)', () => {
  it('đổ số DB vào thẻ: KPI, dải phép tính, chiết khấu, phễu, cơ hội mất', () => {
    render(
      <div className="bc">
        <TipProvider>
          <BranchSections />
        </TipProvider>
      </div>,
    );
    expect(screen.getAllByText('Doanh số').length).toBeGreaterThan(0);
    expect(screen.getByText(/Nhân viên giả A chiết khấu 14,2%/)).toBeTruthy();
    expect(
      screen.getByText(/Bước Đã test → Chốt thấp nhất so TB hệ thống: 40% so 55%/),
    ).toBeTruthy();
    expect(screen.getByText(/Mất nhiều nhất vì «lý do giả lớn»: 67%/)).toBeTruthy();
    expect(
      screen.getByText(/Tốc độ chốt ổn định|Các nhóm ngày gần nhất chốt chậm hơn/),
    ).toBeTruthy();
    // Thẻ chưa có dữ liệu thì có nhãn, không vẽ số giả.
    expect(screen.getAllByText('Dữ liệu chưa đủ').length).toBe(2);
    // «HS đã test» và phễu khác định nghĩa: có chú thích dưới mỗi khối.
    expect(screen.getByText(/Phễu tính trên các cơ hội được tạo trong kỳ/)).toBeTruthy();
    expect(
      screen.getAllByText(/HS đã test: học sinh có phiếu test hoàn thành lần đầu trong kỳ/).length,
    ).toBe(2);
  });
});

describe('Phần thuần t2Logic', () => {
  it('đổi phần trăm DB sang tỉ lệ', () => {
    expect(ratio(33.3)).toBeCloseTo(0.333);
    expect(ratio(null)).toBeNull();
  });
  it('bước thấp nhất so TB hệ thống, bỏ bước thiếu số', () => {
    expect(worstStep(ts.metrics.M06_TI_LE_QUA_BUOC.value)?.step).toBe('CHOT');
    expect(
      worstStep([{ step: 'CHOT', value: null, n: 0, system_avg: 50, status: null }]),
    ).toBeNull();
  });
  it('nhãn nhóm cohort theo kiểu kỳ', () => {
    expect(cohortLabel('2026-12-07', 'NGAY')).toBe('07/12');
    expect(cohortLabel('2026-12-07', 'TUAN')).toBe('Tuần 07/12');
    expect(cohortLabel('2026-12-01', 'THANG')).toBe('12/2026');
  });
  it('ngưỡng nhóm nhỏ suy từ cờ của DB; nhóm trước lịch sử có ghi chú', () => {
    expect(smallThreshold(cohort)).toBe(6);
    expect(smallThreshold(cohort.slice(0, 2))).toBe(0);
    expect(heatRows([{ ...cohort[0]!, pre: true }], 'NGAY')[0]?.pre).toBeTruthy();
    expect(heatRows(cohort, 'NGAY')[0]?.vals[2]).toBeCloseTo(0.5);
  });
  it('luỹ kế doanh số: đồng đổi sang triệu trước khi vẽ (lỗi Tester soi #1552: trục ×1.000.000)', () => {
    const c = cumInput([10_000_000, 30_000_000], 500_000_000, 442_857_143);
    expect(c.cum).toEqual([10, 30]);
    expect(c.target).toBe(500);
    expect(c.forecast).toBeCloseTo(442.857, 2);
    expect(cumInput([], null, 0).target).toBe(0);
  });
  it('cohort: nhóm n = 0 không vào trung bình của câu kết luận', () => {
    const empty = {
      start: '2026-11-29',
      n: 0,
      pre: false,
      small: true,
      vals: [0, 0, 0],
      external_l8d: 0,
    };
    expect(cohortTitle([empty, empty, ...cohort], 'ngày', 'chốt')).toBe(
      cohortTitle(cohort, 'ngày', 'chốt'),
    );
  });
  it('câu kết luận cohort: nhóm gần chậm hơn thì báo', () => {
    expect(cohortTitle(cohort, 'ngày', 'chốt')).toBe(
      'Các nhóm ngày gần nhất chốt chậm hơn: sau 2 ngày đạt 20%, trước đó 50%',
    );
    expect(cohortTitle(cohort.slice(0, 2), 'ngày', 'chốt')).toBe('Chưa đủ nhóm để so tốc độ chốt');
  });
});
