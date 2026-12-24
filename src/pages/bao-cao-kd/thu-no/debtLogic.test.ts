import { describe, expect, it } from 'vitest';
import { screenHref, screenOfPath, type ReportFilters } from '../reportNav';
import {
  agingTitle,
  bandLabels,
  collectedTitle,
  gradeText,
  overdueTone,
  staffName,
  staffParts,
  staffTitle,
} from './debtLogic';
import type { DebtReport } from './useDebtReport';

const M = 1_000_000;
function report(over: Partial<DebtReport> = {}): DebtReport {
  return {
    meta: {
      tier: 'T2',
      as_of: '2026-12-24',
      month: '2026-12-01',
      prev_month: '2026-11-01',
      band_1_days: 30,
      band_2_days: 60,
      branches: [],
    },
    totals: {
      owed: 112 * M,
      owed_students: 31,
      overdue: 50 * M,
      collected: 74 * M,
      collected_students: 18,
      collected_prev: 61 * M,
      ontime_rate: 0.71,
      ontime_rate_prev: 0.66,
    },
    aging: [
      { band: 'CHUA_DEN_HAN', owed: 62 * M },
      { band: 'MOC_1', owed: 28 * M },
      { band: 'MOC_2', owed: 14 * M },
      { band: 'TREN_MOC_2', owed: 8 * M },
    ],
    by_staff: [
      {
        staff_id: 'a',
        staff_name: 'Giả A',
        owed: 37 * M,
        bands: { CHUA_DEN_HAN: 24 * M, MOC_1: 9 * M, MOC_2: 3 * M, TREN_MOC_2: 1 * M },
      },
      {
        staff_id: 'c',
        staff_name: 'Giả C',
        owed: 38 * M,
        bands: { CHUA_DEN_HAN: 18 * M, MOC_1: 9 * M, MOC_2: 6 * M, TREN_MOC_2: 5 * M },
      },
    ],
    by_branch: [],
    collected_months: [],
    top_overdue: [],
    ...over,
  };
}

describe('Thu nợ (BC-1, mig 1077)', () => {
  it('nhãn bốn nhóm tuổi nợ theo hai mốc của tham số', () => {
    expect(bandLabels(30, 60)).toEqual({
      CHUA_DEN_HAN: 'Chưa đến hạn',
      MOC_1: '1–30 ngày',
      MOC_2: '31–60 ngày',
      TREN_MOC_2: 'Trên 60 ngày',
    });
    expect(bandLabels(15, 45).MOC_2).toBe('16–45 ngày');
  });

  it('tiêu đề tuổi nợ nói số trên mốc 2; không có thì nói đã quá hạn hoặc chưa có', () => {
    expect(agingTitle(report())).toBe('8 tr đã quá hạn trên 60 ngày, cần gọi trước');
    const r = report({ aging: [{ band: 'MOC_1', owed: 5 * M }] });
    expect(agingTitle(r)).toContain('chưa khoản nào trên 60 ngày');
    expect(agingTitle(report({ aging: [], totals: { ...report().totals, overdue: 0 } }))).toBe(
      'Chưa có khoản nào quá hạn',
    );
  });

  it('nhân viên giữ nhiều nợ trên mốc 2 nhất lên tiêu đề', () => {
    expect(staffTitle(report(), staffName)).toBe('Giả C giữ 5 tr trong 8 tr nợ trên 60 ngày');
    expect(staffParts(report().by_staff[0]!)).toEqual([24 * M, 9 * M, 3 * M, 1 * M]);
    expect(staffName({ staff_name: null })).toBe('Chưa rõ người phụ trách');
  });

  it('nợ thu được: «cao nhất k tháng» khi cao hơn liền từ 3 tháng', () => {
    const m = (a: number[]) =>
      a.map((v, i) => ({ month: `2026-${String(7 + i).padStart(2, '0')}-01`, amount: v * M }));
    expect(collectedTitle(m([58, 79, 52, 48, 61, 74]))).toBe(
      'Tháng 12 thu 74 tr, cao nhất 4 tháng',
    );
    expect(collectedTitle(m([58, 79, 52, 48, 80, 74]))).toBe('Tháng 12 thu 74 tr');
    expect(collectedTitle([])).toBe('Chưa có dữ liệu');
  });

  it('tô số ngày quá hạn: quá mốc 2 đỏ, quá mốc 1 vàng', () => {
    expect(overdueTone(74, 30, 60)).toBe('b');
    expect(overdueTone(41, 30, 60)).toBe('w');
    expect(overdueTone(22, 30, 60)).toBe('');
    expect(gradeText(9)).toBe('Lớp 9');
    expect(gradeText(null)).toBe('—');
  });

  it('đường dẫn Thu nợ nằm dưới loại báo cáo, giữ bộ lọc', () => {
    const f: ReportFilters = { month: '2026-12', cmp: 'prev', branch: 'CS4' };
    expect(screenHref('t2', 'thu-no', f, '2026-12-24')).toMatch(
      /^\/crm\/bao-cao-kd\/co-so\/thu-no/,
    );
    expect(screenHref('t1', 'thu-no', f, '2026-12-24')).toMatch(
      /^\/crm\/bao-cao-kd\/tong-quan\/thu-no/,
    );
    expect(screenOfPath('/crm/bao-cao-kd/co-so/thu-no')).toBe('thu-no');
    expect(screenOfPath('/crm/bao-cao-kd/co-so')).toBeNull();
  });
});
