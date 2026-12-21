import { describe, expect, it } from 'vitest';
import {
  activeSection,
  daysIn,
  monthChoices,
  monthLabel,
  periodOf,
  readFilters,
  reportHref,
  shiftMonth,
  updateLine,
  vnToday,
  writeFilters,
} from './reportNav';

const TODAY = '2026-12-21';
const CODES = ['CS1', 'CS2', 'CS4', 'CS5'];

describe('Báo cáo Kinh doanh: kỳ', () => {
  it('ngày hôm nay lấy theo giờ Việt Nam (UTC 18:00 ngày 20 là ngày 21 ở VN)', () => {
    expect(vnToday(new Date('2026-12-20T18:00:00Z'))).toBe('2026-12-21');
  });

  it('lùi tháng qua năm và số ngày của tháng', () => {
    expect(shiftMonth('2026-01', 1)).toBe('2025-12');
    expect(shiftMonth('2026-12', 11)).toBe('2026-01');
    expect(daysIn('2026-02')).toBe(28);
    expect(daysIn('2028-02')).toBe(29);
    expect(monthLabel('2026-12')).toBe('Tháng 12/2026');
  });

  it('ô Kỳ có tháng đang chạy và 11 tháng trước, mới nhất trước', () => {
    const m = monthChoices(TODAY);
    expect(m).toHaveLength(12);
    expect(m[0]).toBe('2026-12');
    expect(m[11]).toBe('2026-01');
  });

  it('tháng đang chạy tính tới hôm nay, nhịp là phần tháng đã qua', () => {
    const p = periodOf('2026-12', TODAY);
    expect(p).toMatchObject({
      from: '2026-12-01',
      to: '2026-12-21',
      partial: true,
      days: 31,
      elapsed: 21,
    });
    expect(p.pace).toBeCloseTo(21 / 31);
  });

  it('tháng đã hết tính trọn tháng, nhịp bằng 1', () => {
    expect(periodOf('2026-11', TODAY)).toMatchObject({
      from: '2026-11-01',
      to: '2026-11-30',
      partial: false,
      pace: 1,
    });
  });
});

describe('Báo cáo Kinh doanh: bộ lọc trên URL', () => {
  it('URL trống thì tháng đang chạy, so Kỳ trước, cơ sở mặc định', () => {
    expect(readFilters(new URLSearchParams(), TODAY, CODES, 'CS2')).toEqual({
      month: '2026-12',
      cmp: 'prev',
      branch: 'CS2',
    });
  });

  it('đọc đúng kỳ, so cùng kỳ và cơ sở', () => {
    const f = readFilters(new URLSearchParams('ky=2026-10&so=cung-ky&cs=CS5'), TODAY, CODES, 'CS1');
    expect(f).toEqual({ month: '2026-10', cmp: 'yoy', branch: 'CS5' });
  });

  it('chặn: tháng ngoài danh sách chọn và cơ sở người dùng không được xem thì về mặc định', () => {
    const f = readFilters(new URLSearchParams('ky=2024-01&cs=CS3&so=la'), TODAY, CODES, 'CS1');
    expect(f).toEqual({ month: '2026-12', cmp: 'prev', branch: 'CS1' });
  });

  it('ghi URL bỏ giá trị mặc định; Tổng quan công ty không có cơ sở', () => {
    const f = { month: '2026-12', cmp: 'prev' as const, branch: 'CS4' };
    expect(writeFilters(f, TODAY, 't1').toString()).toBe('');
    expect(writeFilters(f, TODAY, 't2').toString()).toBe('cs=CS4');
    expect(reportHref('t2', { ...f, month: '2026-11', cmp: 'yoy' }, TODAY, 'tuyensinh')).toBe(
      '/crm/bao-cao-kd/co-so?cs=CS4&ky=2026-11&so=cung-ky#tuyensinh',
    );
  });
});

describe('Báo cáo Kinh doanh: phần đang xem khi cuộn', () => {
  const tops = [
    { key: 'ketqua' as const, top: -900 },
    { key: 'tuyensinh' as const, top: 90 },
    { key: 'taituc' as const, top: 700 },
    { key: 'lop' as const, top: 1500 },
  ];
  it('phần cuối cùng đã qua vạch là phần đang xem', () => {
    expect(activeSection(tops, 140, false)).toBe('tuyensinh');
  });
  it('cuộn tới đáy trang thì phần cuối', () => {
    expect(activeSection(tops, 140, true)).toBe('lop');
  });
});

describe('Báo cáo Kinh doanh: dòng đầu khung (Chat 00:04 22/12)', () => {
  it('ngày chốt là hôm qua giờ VN; giờ cập nhật theo giờ VN lúc tải xong', () => {
    // 02:15 UTC ngày 22 = 09:15 ngày 22 ở VN.
    expect(updateLine('2026-12-22', new Date('2026-12-22T02:15:00Z'))).toBe(
      'Số liệu đến hết 21/12 · cập nhật 09:15 22/12',
    );
  });
  it('đầu tháng và đầu năm lùi đúng ngày', () => {
    expect(updateLine('2026-12-01', null)).toBe('Số liệu đến hết 30/11');
    expect(updateLine('2027-01-01', null)).toBe('Số liệu đến hết 31/12');
  });
});
