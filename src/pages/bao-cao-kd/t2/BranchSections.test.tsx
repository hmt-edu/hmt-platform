// Kiểm màn Chi tiết cơ sở (14.3) phần Kết quả, Tuyển sinh: dữ liệu giả theo khuôn app.report_business / app.report_cohort.
import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { TipProvider } from '../charts/core';
import { EMPTY_TEXT } from '../stateText';
import {
  closeFormula,
  cohortLabel,
  cohortTitle,
  cumInput,
  gradeLabel,
  heatRows,
  levelShort,
  monthShort,
  ratio,
  smallThreshold,
  staffRows,
  staffTitle,
  worstStep,
} from './t2Logic';
import type {
  CohortGroup,
  KetQua,
  Lop,
  Section,
  StaffTarget,
  TaiTuc,
  TuyenSinh,
} from './useT2Data';

// Tháng đang chạy: giao diện gửi kỳ tới hôm nay nên DB trả days_total = số ngày đã qua (21), không phải 31 ngày của tháng.
const meta = { days_total: 21, days_elapsed: 21, as_of: '2026-12-21' };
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
      online_count: 3,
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
const pk = { cmp: null, status: null, n: null, system_avg: null, series: null };
const tt: Section<TaiTuc> = {
  meta,
  metrics: {
    M09_PHIEU_DEN_LUOT: {
      ...pk,
      value: 20,
      month: '2026-12-01',
      this_month: { chot: 8, lost: 3, stopped: 1, open_cnt: 5, no_ticket: 3 },
      next_month_start: '2027-01-01',
      next_month: { chot: 1, lost: 0, stopped: 0, open_cnt: 12, no_ticket: 4 },
    },
    M10_TAI_TUC: {
      ...pk,
      value: 60,
      status: 'XAU',
      by_dim: {
        reason: [
          { key: 'L5A', name: 'Lý do giả lớn', value: 3 },
          { key: 'QUA_HAN', name: 'Quá hạn chưa chốt', value: 1 },
        ],
        attendance: [
          { key: 'TOT', value: 80, n: 10 },
          { key: 'XAU', value: 30, n: 5 },
        ],
      },
      series: [
        { month: '2026-09-01', value: 75, n: 8 },
        { month: '2026-10-01', value: 70, n: 8 },
        { month: '2026-11-01', value: 65, n: 8 },
        { month: '2026-12-01', value: 60, n: 8 },
      ],
    },
    M11_DS_MOI_PHIEU: {
      ...pk,
      value: 12_000_000,
      cmp: 11_000_000,
      series: [{ month: '2026-12-01', value: 12_000_000, n: 8 }],
    },
    M12_TIEM_NANG: {
      ...pk,
      value: 150_000_000,
      target: 200_000_000,
      detail: { secured: 12_000_000, due_open: 16, rate: 60, per_ticket: 12_000_000, note: null },
    },
  },
};
const lop: Section<Lop> = {
  meta,
  metrics: {
    M13_DANG_HOC: {
      ...pk,
      value: 105,
      start: 100,
      flow: { in: { MOI: 12, QUAY_LAI: 1 }, out: { HET_GIO: 4, DUNG: 3, CHUYEN_DI: 1 } },
    },
    M14_TI_LE_ROI: {
      ...pk,
      value: 8,
      dropout: 3,
      by_dim: {
        tenure: [
          { key: '0–1', value: 4 },
          { key: '2–3', value: 4 },
        ],
      },
    },
    M15_CHUYEN_CAN: {
      ...pk,
      value: 88.5,
      by_dim: {
        grade: [
          { key: 'K06', value: 80, n: 40 },
          { key: 'K07', value: 92, n: 50 },
        ],
      },
      series: [{ week: '2026-12-14', value: 88, n: 90 }],
    },
    M16_LAP_DAY: {
      ...pk,
      value: 70,
      as_of: '2026-12-21',
      buckets: { VANG: 2, DAY: 1, VUA: 5 },
      by_dim: { class: [] },
    },
    QUY_MO_LOP: {
      ...pk,
      value: 10,
      as_of: '2026-12-21',
      group_classes: 10,
      private_classes: 2,
      private_students: 2,
      students: 110,
      avg_size: 10.5,
      fill_pct: 70,
      by_dim: {
        grade: [
          { key: 'K06', label: 'Khối giả 6', classes: 5, students: 60, avg_size: 12, fill_pct: 75 },
          {
            key: 'K07',
            label: 'Khối giả 7',
            classes: 7,
            students: 50,
            avg_size: 8.3,
            fill_pct: 45,
          },
          {
            key: 'K09',
            label: 'Khối giả 9',
            classes: 0,
            private_classes: 2,
            students: 2,
            avg_size: null,
            fill_pct: null,
          },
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

/** Bài khung xương (Soi UX báo cáo dòng 11): phần đang tải, và chưa có cơ sở. */
const loadCtl = vi.hoisted(() => ({ pending: false, noBranch: false }));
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
    branch: loadCtl.noBranch ? null : { id: 'b4', code: 'CS4', name: 'Cơ sở giả', slot: 4 },
    refreshKey: 0,
    setBusy: () => undefined,
    goTo: () => undefined,
  }),
}));
/** Phần gọi số lỗi trong bài (14.5); mặc định không phần nào lỗi. */
const failing = vi.hoisted(() => new Set<string>());
/** Loại lớp Bảng lớp gọi DB (Q-118), ghi lại để kiểm nút lọc. */
const kinds = vi.hoisted(() => [] as (string | null)[]);
vi.mock('./useT2Data', () => ({
  useT2Section: (section: string) => ({
    data:
      failing.has(section) || loadCtl.pending
        ? undefined
        : { KET_QUA: kq, TUYEN_SINH: ts, TAI_TUC: tt, LOP: lop }[section],
    isError: failing.has(section),
    isFetching: false,
    refetch: () => undefined,
  }),
  useFillThresholds: () => ({ data: { low: 50, high: 90 } }),
  useAttendWindowDays: () => ({ data: 30 }), // allow-number: giá trị tham số giả trong bài
  usePotentialMonths: () => ({ data: 6 }), // allow-number: giá trị tham số giả trong bài
  useClassTable: (_limit: number, kind: string | null = null) => {
    kinds.push(kind);
    return {
      data: {
        total: 1,
        rows: [
          {
            id: 'c1',
            code: 'LOP-GIA-1',
            grade_code: 'K06',
            students: 4,
            max_students: 12,
            teacher_name: 'Giáo viên giả',
            fill_pct: 33.3,
            bucket: 'VANG',
            attend_pct: 70,
            homework_pct: null,
            renew_pct: null,
            attend_status: 'XAU',
            renew_status: null,
            bad_count: 2,
          },
          {
            id: 'c2',
            code: 'LOP-GIA-2',
            grade_code: 'K06',
            students: 6,
            max_students: 12,
            teacher_name: null,
            fill_pct: 50,
            bucket: 'VUA',
            attend_pct: null,
            homework_pct: null,
            renew_pct: null,
            attend_status: null,
            renew_status: null,
            bad_count: 0,
          },
        ],
      },
    };
  },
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
      screen.getByText(/Tốc độ chốt ổn định|Các nhóm tuần gần nhất chốt chậm hơn/),
    ).toBeTruthy();
    // Lỗi soi staging 22/12: số ngày chậm nhịp phải tính theo 31 ngày của tháng (21 − 60% × 31 = 2,4), không theo days_total của kỳ.
    expect(screen.getByText('Doanh số đang chậm 2,4 ngày so với nhịp mục tiêu')).toBeTruthy();
    // Nhãn so sánh như bản mẫu: tháng đang chạy so cùng kỳ tháng trước.
    expect(screen.getAllByText(/so cùng kỳ/).length).toBeGreaterThan(0);
    // Thẻ chưa có dữ liệu thì có nhãn, không vẽ số giả.
    expect(screen.getAllByText('Dữ liệu chưa đủ').length).toBe(2);
    // «HS đã test» (theo học lực) và phễu khác định nghĩa: có chú thích dưới khối.
    expect(screen.getByText(/Phễu tính trên các cơ hội được tạo trong kỳ/)).toBeTruthy();
    // Q-117 (mig 936): phễu ghi «trong đó ONLINE» trong cùng thẻ.
    expect(screen.getByText(/trong đó ONLINE: 3/)).toBeTruthy();
    // Soi UX báo cáo Lô 2: khối học lực đổi tên «Phiếu test hoàn thành», chú thích nói rõ khác «Đã test» của phễu.
    expect(screen.getByText('Phiếu test hoàn thành theo học lực')).toBeTruthy();
    expect(screen.getAllByText(/khác «Đã test» của phễu: cơ hội đã qua bước test/).length).toBe(1);
    // Lô 2 (dòng 11, thay cách Chat 01:27 22/12): dải công thức ra đúng số: DS mới = HS mới × DS trên mỗi HS mới.
    const fx = document.querySelector('.fx') as HTMLElement;
    expect(fx.textContent).toContain('=HS mới10');
    expect(fx.textContent).not.toContain('Tỉ lệ chốt');
    expect(fx.textContent).not.toContain('≈');
    expect(fx.textContent).toContain('phễu Đã test → Chốt (cơ hội tạo trong kỳ) ở phần Tuyển sinh');
  });

  // Tester (Báo cáo KD CS2, 25/12): khối «% chiết khấu theo nhân viên» trống mà vẫn kết luận «Chiết khấu đều…».
  it('chiết khấu theo nhân viên không có dòng: trạng thái trống, không có câu kết luận', () => {
    const m4 = kq.metrics.M04_CHIET_KHAU as { by_dim: { staff: unknown[] } };
    const saved = m4.by_dim.staff;
    m4.by_dim.staff = [];
    try {
      render(
        <div className="bc">
          <TipProvider>
            <BranchSections />
          </TipProvider>
        </div>,
      );
      expect(screen.queryByText(/Chiết khấu đều/)).toBeNull();
      expect(screen.queryByText(/chiết khấu .*cao hơn TB cơ sở/)).toBeNull();
      const card = screen.getByText('% chiết khấu theo nhân viên').closest('.card, section, div');
      expect(card?.parentElement?.textContent).toContain(EMPTY_TEXT);
    } finally {
      m4.by_dim.staff = saved;
    }
  });

  it('Tái tục & quy mô, Lớp: số DB vào câu kết luận và bảng lớp', () => {
    render(
      <div className="bc">
        <TipProvider>
          <BranchSections />
        </TipProvider>
      </div>,
    );
    expect(screen.getByText(/Tái tục 60%, dưới ngưỡng và đang giảm/)).toBeTruthy();
    expect(screen.getByText(/Tháng sau thiếu 50 tr tái tục so mục tiêu/)).toBeTruthy();
    expect(
      screen.getByText(
        /Tăng ròng 5 học sinh; ngoài hết giờ, rời nhiều nhất vì «dừng giữa chừng» \(3\)/,
      ),
    ).toBeTruthy();
    expect(screen.getByText(/Khối 6 đi học ít nhất: 80%/)).toBeTruthy();
    expect(
      screen.getByText(
        /Khối giả 6 đông học sinh nhất \(60 lượt\); Khối giả 7 lấp đầy thấp nhất \(45%\)/,
      ),
    ).toBeTruthy();
    expect(screen.getByText('2 lớp vắng nên xem gộp; 1 lớp đông có thể mở thêm')).toBeTruthy();
    expect(screen.getByText('LOP-GIA-1')).toBeTruthy();
    // Cột Giáo viên theo bản mẫu (lỗi soi staging 22/12).
    expect(screen.getByRole('columnheader', { name: 'Giáo viên' })).toBeTruthy();
    expect(screen.getByText('Giáo viên giả')).toBeTruthy();
    // Soi UX BC vòng hai dòng 8: lớp chưa có giáo viên ghi «Chưa phân công», không để gạch.
    expect(screen.getByText('Chưa phân công')).toBeTruthy();
    // Chat chốt 16.6: bảng lớp lấy lớp HÔM NAY, tiêu đề ghi rõ (không theo kỳ đã chọn); chuyên cần ở tiêu đề thẻ là cả kỳ.
    expect(
      screen.getByText('Bảng lớp · Lớp đang chạy hôm nay · chuyên cần 30 ngày gần nhất'),
    ).toBeTruthy();
    expect(screen.getByText(/^Chuyên cần cả kỳ /)).toBeTruthy();
    expect(screen.getByText(/điểm cuối đường là tuần cuối/)).toBeTruthy();
    // Q-118 (mig 936): thẻ Lớp đang chạy có dòng phụ kèm riêng; hàng chỉ có kèm riêng hiện 0 ở cột Số lớp (UX-I05, Ra soát 13:09).
    expect(screen.getByText('Kèm riêng: 2 học sinh đang học kèm')).toBeTruthy();
    // Chat 15:06 22/12 (mig 949): thẻ vẫn hiện số lớp kèm riêng, mất sau mig 936.
    expect(screen.getByText('10 lớp chung · 2 kèm riêng')).toBeTruthy();
    const k9 = screen.getByText('Khối giả 9').closest('tr');
    expect(k9?.querySelectorAll('td')[1]?.textContent).toBe('0');
    // Q-118: Bảng lớp lọc Lớp chung / Kèm riêng, gửi loại lớp xuống DB.
    expect(kinds.at(-1)).toBeNull();
    fireEvent.click(screen.getByRole('radio', { name: 'Kèm riêng' }));
    expect(kinds.at(-1)).toBe('RIENG');
    fireEvent.click(screen.getByRole('radio', { name: 'Lớp chung' }));
    expect(kinds.at(-1)).toBe('NHOM');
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
  it('nhãn khối và tháng ngắn', () => {
    expect(gradeLabel('K06')).toBe('Khối 6');
    expect(gradeLabel('')).toBe('Chưa có khối');
    expect(monthShort('2027-01-01')).toBe('01/27');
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
  it('học lực: nhãn ngắn từ tên nhóm con (chú giải không tràn, như bản mẫu)', () => {
    expect(levelShort('Đã tham gia test, học xuất sắc')).toBe('Xuất sắc');
    expect(levelShort('Đã tham gia test, học trung bình')).toBe('Trung bình');
    expect(levelShort('Tên khác')).toBe('Tên khác');
    expect(levelShort(null)).toBe('Chưa xếp loại');
  });
  it('nhân viên × 3 mục tiêu: tiền đổi sang triệu, trạng thái từ DB, câu đếm người chậm nhịp HS mới (mig 925)', () => {
    const list: StaffTarget[] = [
      {
        key: 'a',
        name: 'Nhân viên giả A',
        hs: 2,
        hs_target: 10,
        hs_status: 'XAU',
        new: 30_000_000,
        new_target: 100_000_000,
        new_status: 'CHU_Y',
        renew: 0,
        renew_target: null,
        renew_status: null,
      },
      {
        key: 'b',
        name: 'Nhân viên giả B',
        hs: 6,
        hs_target: 8,
        hs_status: 'TOT',
        new: 0,
        new_target: null,
        new_status: null,
        renew: 5_000_000,
        renew_target: 10_000_000,
        renew_status: 'TOT',
      },
      {
        key: 'c',
        name: null,
        hs: 1,
        hs_target: null,
        hs_status: null,
        new: 0,
        new_target: null,
        new_status: null,
        renew: 0,
        renew_target: null,
        renew_status: null,
      },
    ];
    expect(staffRows(list)[0]?.cells[1]).toEqual({ v: 30, target: 100, st: 'w' });
    expect(staffRows(list)[0]?.cells[2]?.target).toBeNull();
    expect(staffRows(list)[2]?.name).toBe('Chưa rõ tên');
    expect(staffTitle(list)).toBe('1 / 2 nhân viên đang chậm nhịp HS mới');
    expect(staffTitle([list[2] as StaffTarget])).toBe(
      'Chưa có mục tiêu HS mới của nhân viên trong kỳ',
    );
  });
  it('câu kết luận cohort: nhóm gần chậm hơn thì báo', () => {
    expect(cohortTitle(cohort, 'ngày', 'chốt')).toBe(
      'Các nhóm ngày gần nhất chốt chậm hơn: sau 2 ngày đạt 20%, trước đó 50%',
    );
    expect(cohortTitle(cohort.slice(0, 2), 'ngày', 'chốt')).toBe('Chưa đủ nhóm để so tốc độ chốt');
  });
});

describe('Chi tiết cơ sở · dải công thức theo phễu (Chat 01:27 22/12)', () => {
  it('số chốt bằng HS mới thì không có chú thích; tỉ lệ không vượt 100% như cách cũ', () => {
    const r = closeFormula(ts, 12);
    expect(r).toEqual({ tested: 30, rate: 0.4, closed: 12, gap: false });
    expect(closeFormula(ts, 10).gap).toBe(true);
    expect(closeFormula(undefined, 10)).toEqual({
      tested: null,
      rate: null,
      closed: null,
      gap: false,
    });
  });
});

describe('Chi tiết cơ sở · Nhân viên × 3 mục tiêu (mig 925)', () => {
  it('DB có STAFF_TARGETS thì thẻ có câu kết luận, chân thẻ, không còn nhãn «Dữ liệu chưa đủ» của thẻ này', () => {
    kq.metrics.STAFF_TARGETS = [
      {
        key: 'a',
        name: 'Nhân viên giả A',
        hs: 2,
        hs_target: 10,
        hs_status: 'XAU',
        new: 0,
        new_target: null,
        new_status: null,
        renew: 0,
        renew_target: null,
        renew_status: null,
      },
    ];
    try {
      render(
        <div className="bc">
          <TipProvider>
            <BranchSections />
          </TipProvider>
        </div>,
      );
      const card = screen.getByText('Nhân viên × 3 mục tiêu').closest('.card');
      expect(card?.textContent).toContain('1 / 1 nhân viên đang chậm nhịp HS mới');
      expect(card?.textContent).toContain('Mục tiêu nhân viên do trưởng cơ sở nhập theo tháng');
      expect(card?.textContent).not.toContain('Dữ liệu chưa đủ');
    } finally {
      delete kq.metrics.STAFF_TARGETS;
    }
  });
});

describe('Soi UX BC vòng hai dòng 5: tái tục có DS từ đơn nạp mà chưa có phiếu chốt', () => {
  it('tỉ lệ và DS mỗi phiếu ghi lý do chưa tính được; chân tiềm năng ghi số tháng của toàn hệ thống', () => {
    const m10 = tt.metrics.M10_TAI_TUC;
    const m11 = tt.metrics.M11_DS_MOI_PHIEU;
    const m12 = tt.metrics.M12_TIEM_NANG;
    const saved = { v10: m10.value, v11: m11.value, note: m12.detail.note };
    m10.value = null;
    m11.value = null;
    m12.detail.note = 'DUNG_TI_LE_HE_THONG';
    try {
      render(
        <div className="bc">
          <TipProvider>
            <BranchSections />
          </TipProvider>
        </div>,
      );
      expect(
        screen.getAllByText('Chưa tính được: đơn tái tục nạp chưa gắn phiếu tái tục'),
      ).toHaveLength(2);
      expect(
        screen.getByText(
          'Chưa đủ phiếu gần đây: dùng tỉ lệ và DS mỗi phiếu chốt của toàn hệ thống 6 tháng trước',
        ),
      ).toBeTruthy();
    } finally {
      m10.value = saved.v10;
      m11.value = saved.v11;
      m12.detail.note = saved.note;
    }
  });
});

describe('Chi tiết cơ sở · khung xương khi đang tải (Soi UX báo cáo dòng 11)', () => {
  const mount = () =>
    render(
      <div className="bc">
        <TipProvider>
          <BranchSections />
        </TipProvider>
      </div>,
    );
  it('đang tải số của cơ sở mới: mỗi phần hiện khung xương, không để trống', () => {
    loadCtl.pending = true;
    try {
      mount();
      expect(screen.getAllByRole('status').length).toBe(4);
    } finally {
      loadCtl.pending = false;
    }
  });
  it('chưa có cơ sở (truy vấn tắt): để trống, không hiện khung xương mãi (Tester 19:18)', () => {
    loadCtl.pending = true;
    loadCtl.noBranch = true;
    try {
      mount();
      expect(screen.queryAllByRole('status')).toHaveLength(0);
    } finally {
      loadCtl.pending = false;
      loadCtl.noBranch = false;
    }
  });
});

describe('Chi tiết cơ sở · trạng thái lỗi dùng bộ chữ chung (14.5)', () => {
  it('một phần lỗi: thẻ «Chưa tải được số liệu.» với nút «Tải lại», các phần khác vẫn hiện', () => {
    failing.add('LOP');
    try {
      render(
        <div className="bc">
          <TipProvider>
            <BranchSections />
          </TipProvider>
        </div>,
      );
      const lopSec = document.querySelector('[data-sec="lop"]');
      expect(lopSec?.textContent).toContain('Chưa tải được số liệu.');
      expect(lopSec?.querySelector('button')?.textContent).toBe('Tải lại');
      expect(document.querySelector('[data-sec="ketqua"]')?.textContent).not.toContain(
        'Chưa tải được số liệu.',
      );
    } finally {
      failing.clear();
    }
  });
  it('rời theo số tháng không có em nào: câu trống hiện một lần (lỗi soi staging 22/12)', () => {
    const keep = lop.metrics.M14_TI_LE_ROI.by_dim.tenure ?? [];
    lop.metrics.M14_TI_LE_ROI.by_dim.tenure = [];
    try {
      render(
        <div className="bc">
          <TipProvider>
            <BranchSections />
          </TipProvider>
        </div>,
      );
      const card = screen.getByText('Học sinh rời theo số tháng đã học').closest('.card');
      const n = card?.textContent?.split('Chưa có dữ liệu trong kỳ này.').length ?? 0;
      expect(n - 1).toBe(1);
    } finally {
      lop.metrics.M14_TI_LE_ROI.by_dim.tenure = keep;
    }
  });

  it('chuyên cần theo tuần không có tuần nào có số: không vẽ trục 93%–193% (lỗi soi staging 22/12)', () => {
    const m15 = lop.metrics.M15_CHUYEN_CAN;
    const keep = { value: m15.value, series: m15.series };
    m15.value = null;
    m15.series = [{ week: '2026-12-14', value: null, n: 0 }];
    try {
      render(
        <div className="bc">
          <TipProvider>
            <BranchSections />
          </TipProvider>
        </div>,
      );
      const card = screen.getByText('Chuyên cần theo tuần').closest('.card');
      expect(card?.textContent).not.toMatch(/193%/);
      expect(card?.querySelector('svg')).toBeNull();
    } finally {
      m15.value = keep.value;
      m15.series = keep.series;
    }
  });
});
