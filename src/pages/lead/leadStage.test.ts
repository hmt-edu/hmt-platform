import { describe, expect, it } from 'vitest';
import { LEAD_STAGE_BAR, blocksBackToFirst, canRestore, selectableSubstages } from './leadStage';

describe('thanh giai đoạn lead (anh Trường 09:27 29/12)', () => {
  it('không co vừa khung (trượt ngang khi thiếu chỗ); vẫn đổi qua lại được', () => {
    expect('fit' in LEAD_STAGE_BAR).toBe(false);
    expect(LEAD_STAGE_BAR.forwardOnly).toBe(false);
  });
});

const catalogs = {
  childrenOf: (_c: string, _p: string, stage: string | null | undefined) =>
    stage === 'C4'
      ? [
          { value: 'C4A', label: 'Cần gửi thêm thông tin' },
          { value: 'C4C', label: 'Đủ điều kiện tạo cơ hội' },
          { value: 'C4D', label: 'Tạo cơ hội thành công' },
        ]
      : stage === 'C2'
        ? [{ value: 'C2A', label: 'Không nghe máy' }]
        : [],
};

describe('nhóm con chọn tay của lead (R-CRM-41)', () => {
  it('C4 chọn được C4A, C4C nhưng không có C4D (hệ thống gắn)', () => {
    expect(selectableSubstages(catalogs, 'C4').map((o) => o.value)).toEqual(['C4A', 'C4C']);
  });
  it('C1 không có nhóm con để chọn', () => {
    expect(selectableSubstages(catalogs, 'C1')).toEqual([]);
  });
  it('Hoàn tác: C4D không, giai đoạn có nhóm con mà cũ trống không, còn lại được', () => {
    expect(canRestore(catalogs, 'C4', 'C4D')).toBe(false);
    expect(canRestore(catalogs, 'C2', null)).toBe(false);
    expect(canRestore(catalogs, 'C2', 'C2A')).toBe(true);
    expect(canRestore(catalogs, 'C1', null)).toBe(true);
  });
});

describe('lead có cơ hội không về C1 (Q-123, mig 945)', () => {
  it('chặn khi có cơ hội và đích là C1 từ giai đoạn khác', () => {
    expect(blocksBackToFirst('C4', 'C1', true)).toBe(true);
  });
  it('không chặn khi chưa có cơ hội, đích khác C1, hoặc đang ở C1', () => {
    expect(blocksBackToFirst('C4', 'C1', false)).toBe(false);
    expect(blocksBackToFirst('C4', 'C3', true)).toBe(false);
    expect(blocksBackToFirst('C1', 'C1', true)).toBe(false);
  });
});
