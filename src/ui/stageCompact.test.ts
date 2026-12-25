// Soát khổ 1280/1440 (Chat 11:52 25/12): thanh C1–C4 hồ sơ Lead cắt «C2 Chưa …», «C3 Khôn…». Nhãn bị cắt thì rút gọn
// (bước hiện tại, bước kế ghi tên; bước khác chỉ mã); khung đủ chỗ thì đầy đủ lại.
import { describe, expect, it } from 'vitest';
import { nextStageNeed } from './stageCompact';

describe('thanh giai đoạn co vừa khung: rút gọn khi nhãn bị cắt', () => {
  it('đầy đủ mà không nhãn nào bị cắt: giữ đầy đủ', () => {
    expect(nextStageNeed({ need: null, viewWidth: 760, deficits: [0, 0, 0, 0] })).toBeNull();
  });
  it('lệch 1px do làm tròn: không rút gọn', () => {
    expect(nextStageNeed({ need: null, viewWidth: 760, deficits: [0, 0.6, 0, 0] })).toBeNull();
  });
  it('nhãn bị cắt (1280: khung 570px): rút gọn, nhớ bề rộng cần để đầy đủ', () => {
    expect(nextStageNeed({ need: null, viewWidth: 570, deficits: [0, 72, 64, 0] })).toBe(706);
  });
  it('đang rút gọn, khung vẫn hẹp hơn bề rộng cần: giữ rút gọn', () => {
    expect(nextStageNeed({ need: 706, viewWidth: 700, deficits: [] })).toBe(706);
  });
  it('đang rút gọn, khung rộng ra đủ chỗ: đầy đủ lại', () => {
    expect(nextStageNeed({ need: 706, viewWidth: 760, deficits: [] })).toBeNull();
  });
});
