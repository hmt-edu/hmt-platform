// «Nhu cầu» ở hồ sơ phụ huynh (canvas a8d7 KH02_360): chữ hiện theo trạng thái tải.
import { describe, expect, it } from 'vitest';
import { needText } from './parentNeed';

const base = { allowed: true, pending: false, failed: false, need: 'Ôn thi giả' };

describe('«Nhu cầu» ở hồ sơ phụ huynh', () => {
  it('hiện nhu cầu của cơ hội mới nhất', () => {
    expect(needText(base)).toBe('Ôn thi giả');
  });
  it('chưa có cơ hội hoặc ô trống thì «—»', () => {
    expect(needText({ ...base, need: undefined })).toBe('—');
    expect(needText({ ...base, need: '   ' })).toBe('—');
  });
  it('không có quyền Cơ hội · Xem thì «—», không gọi máy chủ', () => {
    expect(needText({ ...base, allowed: false, pending: true })).toBe('—');
  });
  it('đang tải và lỗi nói rõ, không giả làm «không có»', () => {
    expect(needText({ ...base, pending: true })).toBe('Đang tải…');
    expect(needText({ ...base, failed: true })).toBe('Không tải được');
  });
});
