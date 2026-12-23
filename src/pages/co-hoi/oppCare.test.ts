import { describe, expect, it } from 'vitest';
import {
  careChoiceLine,
  renewBranchOptions,
  renewToast,
  stoppedLine,
  willCancelLines,
} from './oppCare';

describe('Dừng chăm sóc: những gì huỷ kèm', () => {
  it('chỉ liệt kê loại có số, mỗi loại một dòng', () => {
    expect(willCancelLines({ appointments: 2, tests: 0, quotations: 1, orders: 0 })).toEqual([
      '2 lịch hẹn chưa làm',
      '1 báo giá đang mở',
    ]);
  });
  it('không có gì thì rỗng', () => {
    expect(willCancelLines({ appointments: 0, tests: 0, quotations: 0, orders: 0 })).toEqual([]);
  });
});

describe('Dòng báo cơ hội đang dừng chăm sóc', () => {
  it('ghép nhóm › lý do, ngày, người', () => {
    expect(
      stoppedLine(
        {
          group_code: 'HOC_PHI',
          group_name: 'Học phí',
          reason_code: 'KHONG_PHU_HOP_HOC_PHI',
          reason_name: 'Không phù hợp học phí',
          note: null,
          stopped_at: '2026-12-18T15:00:00Z',
          stopped_by_name: 'Sale Một',
        },
        '18/12/2026 22:00',
      ),
    ).toBe('Đã dừng chăm sóc · Học phí › Không phù hợp học phí · 18/12/2026 22:00 · Sale Một');
  });
});

describe('Câu báo Tái khai thác', () => {
  it('một cơ hội, không bỏ qua: nêu mã cơ hội mới', () => {
    expect(
      renewToast({ created: [{ from_code: 'CO1', id: 'x', code: 'CO2' }], skipped: [] }),
    ).toEqual({ tone: 'success', title: 'Đã tái khai thác thành cơ hội CO2.' });
  });
  it('có dòng bỏ qua: «n đã tái khai thác, m bỏ qua», mỗi dòng có mã cơ hội trước lý do', () => {
    const r = renewToast({
      created: [{ from_code: 'CO1', id: 'x', code: 'CO2' }],
      skipped: [
        {
          id: 'a',
          code: 'CO3',
          error_code: 'HMT_CO_HOI_CO_DON_DA_DUYET',
          reason: 'Có đơn đã duyệt',
        },
        {
          id: 'b',
          code: 'CO4',
          error_code: 'HMT_CO_HOI_CO_DON_DA_DUYET',
          reason: 'Có đơn đã duyệt',
        },
      ],
    });
    expect(r).toEqual({
      tone: 'warning',
      title: '1 đã tái khai thác, 2 bỏ qua: CO3: Có đơn đã duyệt; CO4: Có đơn đã duyệt.',
    });
  });
});

describe('Tái khai thác hàng loạt: cơ sở chọn người phụ trách chung', () => {
  const branches = [
    { id: 'b1', code: 'CS1', name: 'Một' },
    { id: 'b2', code: 'CS2', name: 'Hai' },
  ];
  it('chỉ cơ sở của các cơ hội đã chọn, không lặp', () => {
    expect(renewBranchOptions(branches, ['CS2', 'CS2'])).toEqual([
      { value: 'b2', label: 'CS2 Hai' },
    ]);
    expect(renewBranchOptions(branches, ['CS1', 'CS2'])).toHaveLength(2);
  });
});

describe('Soi UX Tuyển sinh dòng 38: dải đang dừng nói rõ hai lối ra', () => {
  it('có quyền tạo cơ hội: nói cả Chăm sóc lại và Tái khai thác', () => {
    const line = careChoiceLine(true);
    expect(line).toContain('mở lại chính cơ hội này');
    expect(line).toContain('tạo cơ hội mới từ L1');
  });
  it('không có quyền tạo cơ hội: chỉ nói Chăm sóc lại', () => {
    expect(careChoiceLine(false)).not.toContain('Tái khai thác');
  });
});
