// Chat 20:02 22/12 (mig 976): file nhập lead quá dung lượng bị chặn trước khi đọc.
import { describe, expect, it } from 'vitest';
import { tooLarge } from './importFileSize';

describe('dung lượng file nhập lead', () => {
  it('quá số MB tham số thì chặn', () => {
    expect(tooLarge(6 * 1_048_576, 5)).toBe(true);
  });
  it('đúng bằng hoặc nhỏ hơn thì cho qua; chưa có tham số thì không chặn', () => {
    expect(tooLarge(5 * 1_048_576, 5)).toBe(false);
    expect(tooLarge(10, 5)).toBe(false);
    expect(tooLarge(50 * 1_048_576, null)).toBe(false);
  });
});
