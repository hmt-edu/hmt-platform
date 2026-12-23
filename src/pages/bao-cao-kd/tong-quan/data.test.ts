import { describe, expect, it } from 'vitest';
import type { ReportBranch } from '../reportContext';
import {
  branchRates,
  cmpLabelOf,
  hasTarget,
  joinBranches,
  lossTable,
  mergeMetrics,
  num,
  pick,
  progressFoot,
  ratio,
  reach,
  st,
} from './data';

const b = (id: string, code: string, slot: number): ReportBranch => ({
  id,
  code,
  name: `Cơ sở ${code}`,
  slot,
});
const branches = [b('a', 'CS1', 1), b('c', 'CS3', 3), b('e', 'CS5', 5)];

describe('Tổng quan công ty: đổi khuôn số của report_business', () => {
  it('số numeric dạng chuỗi đọc được, chữ không phải số thành null', () => {
    expect(num('12.5')).toBe(12.5);
    expect(num(null)).toBeNull();
    expect(num('abc')).toBeNull();
  });
  it('phần trăm của DB (0..100) thành tỉ lệ 0..1', () => {
    expect(ratio(75)).toBe(0.75);
    expect(ratio(null)).toBeNull();
  });
  it('trạng thái TOT/CHU_Y/XAU thành g/w/b, chưa đủ mẫu thì null', () => {
    expect(st('TOT')).toBe('g');
    expect(st('XAU')).toBe('b');
    expect(st(null)).toBeNull();
  });
  it('dòng theo cơ sở xếp theo thứ tự cơ sở của khung, cơ sở không có dòng thì bỏ', () => {
    const rows = [
      { branch_id: 'e', value: 1 },
      { branch_id: 'a', value: 2 },
      { branch_id: 'x', value: 3 },
    ];
    expect(joinBranches(rows, branches).map((x) => x.b.code)).toEqual(['CS1', 'CS5']);
  });
  it('chọn cơ sở yếu nhất bỏ qua giá trị null; highest chọn lớn nhất', () => {
    const items = [
      { k: 'a', v: null },
      { k: 'b', v: 0.4 },
      { k: 'c', v: 0.9 },
    ];
    expect(pick(items, (x) => x.v)?.k).toBe('b');
    expect(pick(items, (x) => x.v, true)?.k).toBe('c');
    expect(pick([{ v: null }], (x) => x.v)).toBeNull();
  });
  it('chưa có mục tiêu thì không có tỉ lệ đạt', () => {
    expect(reach(50, 100)).toBe(0.5);
    expect(reach(50, null)).toBeNull();
    expect(reach(50, 0)).toBeNull();
  });
  it('lỗi «Tái tục & quy mô rỗng»: phần màn lấy được M13–M15 trả trong phần LOP', () => {
    const taiTuc = { M10_TAI_TUC: { value: 70 } };
    const lop = { M13_DANG_HOC: { value: 120 }, M15_CHUYEN_CAN: { value: 91 } };
    const m = mergeMetrics([taiTuc, lop]);
    expect(m.M10_TAI_TUC?.value).toBe(70);
    expect(m.M13_DANG_HOC?.value).toBe(120);
    expect(m.M15_CHUYEN_CAN?.value).toBe(91);
  });
  it('bảng lý do mất: top lý do toàn hệ thống, còn lại và lý do không có tên gộp «Lý do khác»', () => {
    const t = lossTable(
      [
        { total: 6, reasons: { A: 3, B: 2, Z: 1 } },
        { total: 4, reasons: { B: 3, C: 1 } },
      ],
      { A: 'Học phí', B: 'Xa nhà', C: 'Lịch học' },
      2,
    );
    expect(t.all).toBe(10);
    expect(t.lines.map((l) => l.label)).toEqual(['Xa nhà', 'Học phí', 'Lý do khác']);
    expect(t.lines[0]?.sys).toBe(0.5);
    expect(t.lines[2]?.by).toEqual([1 / 6, 1 / 4]);
    expect(t.topOf).toEqual(['A', 'B']);
  });
  it('câu so sánh ở ô KPI nói đúng tháng trước (lỗi cũ: tháng 12 ghi «so cùng kỳ T1»)', () => {
    expect(cmpLabelOf('prev', true, '2026-12')).toBe('so cùng kỳ T11');
    expect(cmpLabelOf('prev', false, '2026-01')).toBe('so T12');
    expect(cmpLabelOf('yoy', true, '2026-12')).toBe('so T12 năm trước');
  });
  it('câu tóm tắt đọc tái tục ở M10_TAI_TUC (lỗi cũ: đọc khoá sai nên không bao giờ hiện «tái tục»)', () => {
    const m = {
      M06_TI_LE_QUA_BUOC: {
        by_branch: [{ branch_id: 'b9', value: [{ step: 'CHOT', value: 58 }] }],
      },
      M10_TAI_TUC: { by_branch: [{ branch_id: 'b9', value: 33 }] },
    };
    expect(branchRates(m, 'b9')).toEqual({ close: 0.58, renew: 0.33 });
    expect(branchRates(m, 'khac')).toEqual({ close: null, renew: null });
  });
});

// Soi UX báo cáo Lô 3 (dòng 6): chưa có mục tiêu thì không vẽ thanh rỗng; chú thích chỉ gọi tên vạch đang vẽ.
describe('khối so mục tiêu', () => {
  it('chưa cơ sở nào có mục tiêu thì là khối «chưa có mục tiêu»', () => {
    expect(hasTarget([{ target: null }, { target: null }])).toBe(false);
    expect(hasTarget([{ target: null }, { target: 100 }])).toBe(true);
  });
  it('chú thích theo đúng nhãn vạch, không nói vạch không vẽ', () => {
    expect(progressFoot(0.7, true)).toBe(
      'Vạch «Mục tiêu»: đạt đủ mục tiêu · vạch «Nhịp hôm nay»: phần mục tiêu lẽ ra đạt tới hôm nay · vạch «TB hệ thống»: cả công ty',
    );
    expect(progressFoot(1, false)).toBe('Vạch «Mục tiêu»: đạt đủ mục tiêu');
  });
});
