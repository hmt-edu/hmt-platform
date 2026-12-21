// Kiểm hai phần «Tái tục & quy mô», «Lớp» của Tổng quan công ty (14.2): dữ liệu giả theo khuôn app.report_business T1 (mig 918).
import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { TipProvider } from '../charts/core';
import type { ReportBranch } from '../reportContext';
import type { Lop, T1Section, TaiTuc } from './taiTucLopData';
import { barWidth, byBranch, fPct, pick, scaleTitle, signed } from './taiTucLopLogic';

const B: ReportBranch[] = [
  { id: 'b1', code: 'CS1', name: 'Cơ sở giả Một', slot: 1 },
  { id: 'b2', code: 'CS2', name: 'Cơ sở giả Hai', slot: 2 },
];
const meta = { days_total: 31, days_elapsed: 21, as_of: '2026-12-21' };
const due = (chot: number, lost: number, stopped = 0) => ({
  chot,
  lost,
  stopped,
  open_cnt: 2,
  no_ticket: 1,
});

const tt: T1Section<TaiTuc> = {
  meta,
  metrics: {
    M09_PHIEU_DEN_LUOT: {
      value: 30,
      cmp: null,
      status: null,
      n: null,
      by_branch: [
        { branch_id: 'b1', this_month: due(8, 2, 1), next_month: null },
        { branch_id: 'b2', this_month: due(6, 5), next_month: null },
      ],
    },
    M10_TAI_TUC: {
      value: 66.7,
      cmp: 70,
      status: 'CHU_Y',
      n: 21,
      by_branch: [
        { branch_id: 'b1', value: 80, n: 10, cmp: 75, status: 'TOT' },
        { branch_id: 'b2', value: 54.5, n: 11, cmp: 60, status: 'XAU' },
      ],
      series: [{ month: '2026-12-01', value: 66.7, n: 21 }],
    },
    M11_DS_MOI_PHIEU: {
      value: 6_000_000,
      cmp: null,
      status: null,
      n: 14,
      by_branch: [
        { branch_id: 'b1', value: 7_000_000, n: 8, cmp: null },
        { branch_id: 'b2', value: 4_500_000, n: 6, cmp: null },
      ],
    },
    M12_TIEM_NANG: {
      value: 90_000_000,
      cmp: null,
      status: 'CHU_Y',
      n: null,
      target: 100_000_000,
      by_branch: [
        {
          branch_id: 'b1',
          value: 60_000_000,
          target: 50_000_000,
          due_open: 9,
          secured: 0,
          note: null,
        },
        {
          branch_id: 'b2',
          value: 30_000_000,
          target: 50_000_000,
          due_open: 6,
          secured: 0,
          note: null,
        },
      ],
    },
  },
};

const lop: T1Section<Lop> = {
  meta,
  metrics: {
    M13_DANG_HOC: {
      value: 190,
      cmp: 185,
      status: null,
      n: null,
      start: 188,
      series: [{ month: '2026-12-01', value: 190 }],
      by_branch: [
        { branch_id: 'b1', value: 110, start: 100, in: 15, out: 5 },
        { branch_id: 'b2', value: 80, start: 88, in: 2, out: 10 },
      ],
    },
    M14_TI_LE_ROI: {
      value: 8,
      cmp: null,
      status: 'XAU',
      n: 188,
      by_branch: [
        { branch_id: 'b1', value: 5, n: 100, dropout: 1, status: 'TOT' },
        { branch_id: 'b2', value: 11.4, n: 88, dropout: 4.5, status: 'XAU' },
      ],
    },
    M15_CHUYEN_CAN: {
      value: 88,
      cmp: null,
      status: 'CHU_Y',
      n: 900,
      series: [{ week: '2026-12-14', value: 88, n: 300 }],
      by_branch: [
        { branch_id: 'b1', value: 92, n: 500, status: 'TOT' },
        { branch_id: 'b2', value: 83.5, n: 400, status: 'XAU' },
      ],
    },
    M16_LAP_DAY: {
      value: 70,
      cmp: null,
      status: null,
      n: 12,
      buckets: {},
      by_branch: [
        { branch_id: 'b1', value: 75, VANG: 1, VUA: 5, DAY: 1, CHUA_DAT: 0 },
        { branch_id: 'b2', value: 60, VANG: 3, VUA: 2, DAY: 0, CHUA_DAT: 2 },
      ],
    },
    QUY_MO_LOP: {
      value: 14,
      group_classes: 12,
      private_classes: 2,
      students: 196,
      avg_size: 15.5,
      fill_pct: 70,
      by_dim: {
        grade: [
          { key: 'L6', label: 'Lớp 6', classes: 6, students: 120, avg_size: 18, fill_pct: 80 },
          { key: 'L9', label: 'Lớp 9', classes: 8, students: 76, avg_size: 9.5, fill_pct: 45 },
        ],
        mode: [
          {
            key: 'TL',
            label: 'Tại lớp',
            classes: 14,
            students: 196,
            avg_size: null,
            fill_pct: null,
          },
        ],
      },
    },
  },
};

vi.mock('../reportContext', () => ({
  useReport: () => ({ branches: B, month: '2026-12' }),
}));
vi.mock('../../../lib/db', () => ({
  useIntSetting: (key: string) =>
    ({
      bc_renew_bad_pct: 65,
      bc_attend_good_pct: 90,
      bc_attend_bad_pct: 85,
      bc_dropout_bad_pct: 3,
      bc_fill_low_pct: 50,
      bc_fill_high_pct: 90,
    })[key] ?? null,
}));

const { TaiTucT1Cards } = await import('./TaiTucT1');
const { LopT1Cards } = await import('./LopT1');

const wrap = (node: React.ReactNode) =>
  render(
    <div className="bc">
      <TipProvider>{node}</TipProvider>
    </div>,
  );

describe('Tổng quan công ty · Tái tục & quy mô, Lớp (14.2)', () => {
  it('ghép by_branch theo thứ tự cơ sở của khung, bỏ cơ sở DB không trả', () => {
    const rows = byBranch(
      [
        { branch_id: 'b2', v: 1 },
        { branch_id: 'x', v: 9 },
      ],
      B,
    );
    expect(rows.map((r) => r.branch.code)).toEqual(['CS2']);
    expect(
      pick(
        byBranch(
          [
            { branch_id: 'b1', v: null },
            { branch_id: 'b2', v: 3 },
          ],
          B,
        ),
        (d) => d.v,
        -1,
      )?.branch.code,
    ).toBe('CS2');
    expect(fPct(54.5)).toBe('55%');
    expect(signed(-3)).toBe('−3');
    expect(barWidth(0, 0)).toBe('2%');
  });

  it('Tái tục & quy mô: câu kết luận lấy từ số và trạng thái của DB', () => {
    wrap(<TaiTucT1Cards tt={tt} lop={lop} />);
    expect(screen.getByText('Cơ sở giả Hai đã mất 5 phiếu, nhiều nhất hệ thống')).toBeTruthy();
    expect(
      screen.getByText('1 phiếu đóng do học sinh dừng học, không tính vào tỉ lệ'),
    ).toBeTruthy();
    expect(
      screen.getByText('Cơ sở giả Hai tái tục 55%, dưới ngưỡng, thấp nhất hệ thống'),
    ).toBeTruthy();
    expect(screen.getByText('Tỉ lệ tái tục · ngưỡng 65%')).toBeTruthy();
    expect(screen.getByText(/Cơ sở giả Hai bán gói tái tục nhỏ nhất: 4,5/)).toBeTruthy();
    expect(screen.getByText('Cơ sở giả Hai chỉ có 60% mục tiêu tái tục tháng sau')).toBeTruthy();
    expect(screen.getByText('Cơ sở giả Hai có 4,5% học sinh dừng giữa chừng')).toBeTruthy();
    expect(screen.getByText('Cơ sở giả Hai giảm ròng 8 học sinh trong kỳ')).toBeTruthy();
    expect(screen.getByText('Chuyên cần Cơ sở giả Hai thấp nhất hệ thống, còn 83,5%')).toBeTruthy();
    expect(screen.getByText('Chuyên cần trong kỳ · theo tuần · dải 85–90%')).toBeTruthy();
  });

  it('Tái tục & quy mô: chưa có số LOP thì chỉ hiện bốn thẻ phiếu', () => {
    const { container } = wrap(<TaiTucT1Cards tt={tt} lop={undefined} />);
    expect(container.querySelectorAll('.card')).toHaveLength(4);
  });

  it('Lớp: Quy mô lớp theo chiều, đổi chiều thì đổi bảng; % lấp đầy theo mức ở Cài đặt', () => {
    wrap(<LopT1Cards lop={lop} />);
    expect(
      screen.getByText('Lớp 6 đông học sinh nhất (120 lượt); Lớp 9 lấp đầy thấp nhất (45%)'),
    ).toBeTruthy();
    expect(screen.getByText('15,5')).toBeTruthy();
    expect(screen.getByText('45%').className).toContain('bt');
    fireEvent.click(screen.getByRole('radio', { name: 'Hình thức' }));
    expect(screen.getByText('Tại lớp')).toBeTruthy();
    expect(screen.getAllByText('—').length).toBeGreaterThanOrEqual(2);
    expect(screen.getByText('Cơ sở giả Hai có 3 lớp dưới 50% sĩ số, nên xem gộp lớp')).toBeTruthy();
    expect(screen.getByText('2 lớp chưa đặt sĩ số tối đa, không vào ba mức')).toBeTruthy();
  });

  it('câu kết luận Quy mô lớp khi không có lớp', () => {
    expect(scaleTitle([])).toBe('Chưa có lớp đang chạy');
  });
});
