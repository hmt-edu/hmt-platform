import { describe, expect, it } from 'vitest';
import { needText } from './useParentNeed';

const done = { pending: false, failed: false };

describe('«Nhu cầu» ở hồ sơ phụ huynh', () => {
  it('hiện nhu cầu của cơ hội mới nhất', () => {
    expect(needText({ ...done, need: 'Ôn thi vào lớp 10' })).toBe('Ôn thi vào lớp 10');
  });
  it('không có cơ hội, hoặc ô nhu cầu trống, thì «—»', () => {
    expect(needText({ ...done, need: undefined })).toBe('—');
    expect(needText({ ...done, need: null })).toBe('—');
    expect(needText({ ...done, need: '  ' })).toBe('—');
  });
  it('đang tải hoặc lỗi thì không giả làm «không có»', () => {
    expect(needText({ pending: true, failed: false, need: undefined })).toBe('Đang tải…');
    expect(needText({ pending: false, failed: true, need: undefined })).toBe('Không tải được');
  });
});
