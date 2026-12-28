import { fireEvent, render, screen } from '@testing-library/react';
import type { ReactNode } from 'react';
import { describe, expect, it } from 'vitest';
import {
  HBarsChart,
  ProgressChart,
  Stack100Chart,
  StackColsChart,
  StaffChart,
  StepRatesChart,
} from './bars';
import { TipProvider } from './core';
import {
  branchSlot,
  deltaOf,
  fMoney,
  fP,
  fTr,
  fTrAx,
  fTrN,
  nice,
  niceCount,
  statusOf,
} from './format';
import { HeatGrid } from './heat';
import { CumChart, LinesChart, SparkChart } from './lines';
import { DeltaPill, KpiStrip, Seg } from './parts';
import { DotsChart, FunnelChart, SmallMultiples12, StripChart, WaterfallChart } from './shapes';

const inBc = (node: ReactNode) =>
  render(
    <div className="bc">
      <TipProvider>{node}</TipProvider>
    </div>,
  );

describe('Định dạng số của báo cáo', () => {
  it('tiền theo triệu và tỷ', () => {
    expect(fTr(12.34)).toBe('12,3 tr');
    expect(fTr(40)).toBe('40 tr');
    expect(fTr(1250)).toBe('1,25 tỷ');
    expect(fTrAx(1500)).toBe('1,5 tỷ');
    expect(fTrAx(0)).toBe('0');
    expect(fMoney(8_500_000)).toBe('8,5 tr');
    expect(fP(0.425)).toBe('43%');
    expect(fP(0.425, 1)).toBe('42,5%');
  });

  it('số triệu không đơn vị giữ một chữ số lẻ (nhãn cột Thu nợ, soi local 24/12: 4,5 tr hiện thành 5)', () => {
    expect(fTrN(4.5)).toBe('4,5');
    expect(fTrN(6)).toBe('6');
    expect(fTrN(0.04)).toBe('0');
  });

  it('cột chồng: nhãn tổng theo cách định dạng truyền vào, mặc định số nguyên', () => {
    const defs = [{ name: 'Thu nợ', color: () => 'var(--acc)', tc: '#fff' }];
    const { container, unmount } = inBc(
      <StackColsChart noCs defs={defs} fmt={fTrN} groups={[{ name: 'T12', parts: [4.5] }]} />,
    );
    expect([...container.querySelectorAll('text.tv')].map((t) => t.textContent)).toContain('4,5');
    unmount();
    const plain = inBc(
      <StackColsChart noCs defs={defs} groups={[{ name: 'T12', parts: [4.5] }]} />,
    );
    expect([...plain.container.querySelectorAll('text.tv')].map((t) => t.textContent)).toContain(
      '5',
    );
  });

  it('mốc trục đẹp phủ được giá trị lớn nhất', () => {
    expect(nice(93)).toEqual([0, 25, 50, 75, 100]);
    const t = nice(1234, 4);
    expect(t[t.length - 1]).toBeGreaterThanOrEqual(1234);
  });

  it('nhãn trục không lặp khi số nhỏ (lỗi soi staging 22/12: «1 tr, 1 tr, 1 tr», «0, 1, 1»)', () => {
    const money = nice(1, 4).map(fTrAx);
    expect(new Set(money).size).toBe(money.length);
    expect(fTrAx(0.25)).toBe('0,25 tr');
    expect(niceCount(1, 3)).toEqual([0, 1]);
    expect(niceCount(2, 3)).toEqual([0, 1, 2]);
    expect(niceCount(20, 3)).toEqual(nice(20, 3));
  });

  it('trạng thái từ app.bckd_rate_status; chưa đủ mẫu thì không chấm', () => {
    expect(statusOf('TOT')).toBe('g');
    expect(statusOf('CHU_Y')).toBe('w');
    expect(statusOf('XAU')).toBe('b');
    expect(statusOf(null)).toBeNull();
  });

  it('thay đổi so với kỳ trước: tăng tốt thì xanh, theo điểm thì ghi «điểm», sát nhau thì «= 0»', () => {
    expect(deltaOf(110, 100)).toEqual({ cls: 'g', text: '10%', arrow: '▲' });
    expect(deltaOf(110, 100, false)).toMatchObject({ cls: 'b' });
    expect(deltaOf(0.42, 0.45, true, 'pp')).toEqual({ cls: 'b', text: '3,0 điểm', arrow: '▼' });
    expect(deltaOf(100.2, 100)).toMatchObject({ cls: 'n' });
    expect(deltaOf(5, null)).toBeNull();
    expect(deltaOf(5, 0)).toBeNull();
  });
});

describe('Bộ biểu đồ dùng chung: dựng được và có tooltip', () => {
  it('tiến độ theo cơ sở: rê vào một hàng thì hiện tooltip của hàng đó', () => {
    inBc(
      <ProgressChart
        rows={[
          {
            cs: 1,
            name: 'Cơ sở Giả Một',
            v: 0.8,
            st: 'w',
            val: '1,1 tỷ',
            pct: '80%',
            tip: { title: 'Cơ sở Giả Một', rows: [{ n: 'Đạt', v: '80%' }] },
          },
          {
            cs: 2,
            name: 'Cơ sở Giả Hai',
            v: 1.05,
            st: 'g',
            val: '900 tr',
            pct: '105%',
            tip: { title: 'Cơ sở Giả Hai' },
          },
        ]}
        pace={0.68}
        avg={0.9}
      />,
    );
    expect(screen.getByText('Cơ sở Giả Một')).toBeTruthy();
    expect(screen.getByText(/Nhịp hôm nay 68%/)).toBeTruthy();
    const row = screen.getByText('Cơ sở Giả Một').closest('g');
    expect(row?.getAttribute('data-cs')).toBe('1');
    fireEvent.pointerMove(row as Element, { clientX: 10, clientY: 10 });
    const tip = screen.getByRole('tooltip', { hidden: true });
    expect(tip.className).toContain('on');
    expect(tip.textContent).toContain('Đạt');
  });

  it('các biểu đồ còn lại dựng không lỗi với số giả', () => {
    const steps = [
      { name: 'Lead', short: 'L', v: 300 },
      { name: 'Đã test', short: 'T', v: 60 },
      { name: 'Chốt', short: 'C', v: 30 },
    ];
    const defs = [
      { name: 'Mới', color: () => 'var(--acc)', tc: '#fff' },
      { name: 'Tái tục', color: () => 'var(--cmp)', tc: '#fff' },
    ];
    inBc(
      <>
        <HBarsChart
          rows={[{ name: 'Giới thiệu', v: 12, lab: '12' }]}
          refs={[{ v: 10, label: 'TB 10' }]}
        />
        <Stack100Chart defs={defs} rows={[{ name: 'CS1', parts: [3, 1], cs: 1 }]} />
        <StackColsChart defs={defs} groups={[{ name: 'Lớp 6–7', parts: [4, 2] }]} />
        <StepRatesChart steps={[{ from: 'Lead', to: 'Hẹn test', rate: 0.5, avg: 0.55, st: 'w' }]} />
        <StaffChart
          cols={[{ label: 'HS mới', fmt: String }]}
          rows={[{ name: 'Nhân viên Giả', cells: [{ v: 3, target: 5, st: 'b' }] }]}
          pace={0.6}
        />
        <LinesChart
          series={[
            { name: 'CS1', cs: 1, values: [1, 2, 3] },
            { name: 'Kỳ trước', dash: true, values: [1, 1, 2] },
          ]}
          labels={['T10', 'T11', 'T12']}
          yFmt={String}
          vFmt={String}
        />
        <SparkChart values={[1, 3, 2]} color="var(--acc)" fmt={String} labels={['a', 'b', 'c']} />
        <CumChart
          cum={[10, 25, 40]}
          target={500}
          forecast={420}
          daysInMonth={31}
          month={12}
          partial
        />
        <FunnelChart steps={steps} max={300} cs={2} avgRates={[0.25, 0.45]} />
        <DotsChart
          rows={[
            { name: 'Tỉ lệ chốt', avg: 0.5, vals: [{ cs: 1, name: 'CS1', v: 0.42, bad: true }] },
          ]}
          ticks={[0, 0.5, 1]}
        />
        <WaterfallChart
          steps={[
            { name: 'Đầu kỳ', v: 300, t: 's' },
            { name: 'Vào', v: 40, t: 'i' },
            { name: 'Hết gói, không tái tục', v: 25, t: 'o' },
            { name: 'Cuối kỳ', v: 315, t: 'e' },
          ]}
        />
        <StripChart
          classes={[{ name: 'Lớp Giả 1', fill: 0.4, size: '8 / 20', attendance: 0.9 }]}
          low={0.5}
          high={0.9}
        />
        <SmallMultiples12
          panels={[
            {
              cs: 1,
              name: 'CS1',
              sub: '12 tháng',
              months: [{ label: 'T12', moi: 40, tt: 60, target: 120, forecast: 130 }],
            },
          ]}
        />
      </>,
    );
    expect(screen.getByText('Mục tiêu 500 tr')).toBeTruthy();
    expect(screen.getByText('Dưới 50%: cân nhắc gộp lớp')).toBeTruthy();
    expect(screen.getByText('Cuối kỳ')).toBeTruthy();
  });

  it('Soi UX BC vòng hai (dòng 1): dải lấp đầy ghi số lớp máy chủ đếm theo nhóm, không đếm từng chấm', () => {
    // Ba chấm (Đại, Hình của cùng nhóm và một lớp khác) nhưng máy chủ đếm 2 lớp: 1 vắng, 1 vừa.
    inBc(
      <StripChart
        classes={[
          { name: 'Lớp Giả Đại', fill: 0.3, size: '3 / 10', attendance: null },
          { name: 'Lớp Giả Hình', fill: 0.4, size: '4 / 10', attendance: null },
          { name: 'Lớp Giả 2', fill: 0.6, size: '6 / 10', attendance: null },
        ]}
        low={0.5}
        high={0.9}
        counts={[1, 1, 0]}
      />,
    );
    expect(screen.getAllByText('1 lớp')).toHaveLength(2);
    expect(screen.getByText('0 lớp')).toBeTruthy();
    expect(screen.queryByText('2 lớp')).toBeNull();
  });

  it('bản đồ nhiệt: ô chưa đủ kỳ có vân, nhóm nhỏ thì mờ và ghi «nhóm nhỏ»', () => {
    const { container } = inBc(
      <HeatGrid
        rows={[
          { label: 'Tuần 1', n: 40, vals: [0.1, 0.3, null] },
          { label: 'Tuần 2', n: 6, vals: [0.05, null, null] },
        ]}
        cols={3}
        colPrefix="T"
        smallBelow={10}
        valueLabel="Đã chốt luỹ kế"
      />,
    );
    expect(container.querySelectorAll('.c.na')).toHaveLength(3);
    expect(screen.getByText('nhóm nhỏ')).toBeTruthy();
    expect(screen.getByText('30%')).toBeTruthy();
  });

  it('dải KPI, pill thay đổi, ô chuyển', () => {
    let picked = '';
    inBc(
      <>
        <KpiStrip
          items={[
            {
              label: 'Doanh số',
              icon: null,
              value: 800,
              target: 1000,
              pace: 0.68,
              status: 'g',
              fmt: fTr,
              hero: true,
            },
          ]}
        />
        <DeltaPill cur={0.42} prev={0.45} kind="pp" />
        <Seg
          label="Đơn vị"
          options={
            [
              ['d', 'Ngày'],
              ['w', 'Tuần'],
            ] as const
          }
          value="d"
          onChange={(v) => (picked = v)}
        />
      </>,
    );
    expect(screen.getByText('Doanh số')).toBeTruthy();
    expect(screen.getByText('nhịp 68%')).toBeTruthy();
    expect(screen.getByText('▼ 3,0 điểm')).toBeTruthy();
    fireEvent.click(screen.getByRole('radio', { name: 'Tuần' }));
    expect(picked).toBe('w');
  });
});

describe('Ô màu cơ sở cố định theo mã (Chat 17:27 21/12)', () => {
  it('màu đi theo số trong mã, không theo thứ tự hiện', () => {
    expect(branchSlot('CS1')).toBe(1);
    expect(branchSlot('CS5')).toBe(5);
    expect(branchSlot('CS6')).toBe(6);
  });
  it('mã quá số ô thì quay vòng theo số mã; mã không có số thì ô 1', () => {
    expect(branchSlot('CS7')).toBe(1);
    expect(branchSlot('VP')).toBe(1);
  });
});

describe('Đường số đếm (học sinh đang học 12 tháng)', () => {
  it('đặt đáy 0 thì trục không lùi xuống số âm (staging 22/12 hiện -200)', () => {
    const { container } = inBc(
      <LinesChart
        series={[{ name: 'CS2', cs: 2, values: [0, 50, 200, 396] }]}
        labels={['T9', 'T10', 'T11', 'T12']}
        yMin={0}
        yFmt={String}
        vFmt={String}
      />,
    );
    const ticks = [...container.querySelectorAll('text')].map((t) => t.textContent ?? '');
    expect(ticks.some((t) => t.startsWith('-') || t.startsWith('−'))).toBe(false);
    expect(ticks).toContain('0');
  });
});

// Soi UX báo cáo dòng 7 (Chat 20:49 23/12): Chuyên cần chỉ có vạch ngưỡng 85% thì thang co về một điểm và nới thành 85–185%.
describe('Đường Chuyên cần (tỉ lệ)', () => {
  const ticksOf = (container: HTMLElement) =>
    [...container.querySelectorAll('text')].map((t) => t.textContent ?? '');
  it('tái hiện: không có số, chỉ có vạch ngưỡng, không đặt trần thì trục lên 185%', () => {
    const { container } = inBc(
      <LinesChart
        series={[{ name: 'CS1', cs: 1, values: [null, null] }]}
        labels={['T11', 'T12']}
        refs={[{ v: 0.85, label: 'Ngưỡng' }]}
        yFmt={(v) => fP(v)}
        vFmt={(v) => fP(v)}
      />,
    );
    expect(ticksOf(container)).toContain(fP(1.85));
  });
  it('đặt trần 100% thì trục không vượt 100%', () => {
    const { container } = inBc(
      <LinesChart
        series={[{ name: 'CS1', cs: 1, values: [0.9, 0.95] }]}
        labels={['T11', 'T12']}
        refs={[{ v: 0.85, label: 'Ngưỡng' }]}
        yMax={1}
        yFmt={(v) => fP(v)}
        vFmt={(v) => fP(v)}
      />,
    );
    const ticks = ticksOf(container);
    expect(ticks).toContain(fP(1));
    expect(
      ticks
        .filter((t) => /^\d+%$/.test(t))
        .map((t) => parseInt(t, 10))
        .every((n) => n <= 100),
    ).toBe(true);
  });
});

describe('Thanh ngang trong thẻ cao tự động (Tester 10:16 28/12)', () => {
  const rows = ['Facebook Ads', 'Giới thiệu', 'Walk-in', 'Hotline', 'Upsale'].map((name, i) => ({
    name,
    v: i + 1,
    lab: String(i + 1),
  }));
  it('có rowH thì ô vẽ cao theo số thanh, không giãn theo thẻ', () => {
    const { container } = inBc(<HBarsChart noCs rows={rows} rowH={28} />);
    const plot = container.querySelector<HTMLDivElement>('.plot');
    // 5 thanh × 28px + lề trên 4 + lề dưới 4 (không có vạch tham chiếu).
    expect(plot?.style.height).toBe('148px');
    expect(plot?.style.flex).toBe('0 0 auto');
  });
  it('không có rowH thì giữ cách cũ (giãn theo thẻ cố định chiều cao)', () => {
    const { container } = inBc(<HBarsChart noCs rows={rows} />);
    expect(container.querySelector<HTMLDivElement>('.plot')?.style.height).toBe('');
  });
});
