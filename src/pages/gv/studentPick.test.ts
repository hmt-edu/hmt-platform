import { describe, expect, it } from 'vitest';
import { nextUnfinished } from './studentPick';

describe('«Sang em chưa xong kế tiếp» (thanh chọn em, Chat 08/12 23:50)', () => {
  it('tìm em còn thiếu sau em đang xem, vòng lại đầu; bỏ qua em xong và em vắng', () => {
    expect(nextUnfinished(['missing', 'done', 'absent', 'missing'], 0)).toBe(3);
    expect(nextUnfinished(['missing', 'done', 'absent', 'done'], 1)).toBe(0);
    expect(nextUnfinished(['done', 'absent'], 0)).toBeNull();
  });
});
