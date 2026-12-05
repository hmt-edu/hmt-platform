import { describe, expect, it } from 'vitest';
import { btvnLmsNote } from './btvnLms';

describe('chú thích BTVN thành bài Cổng học tập (A-1205-05)', () => {
  it('cơ sở chưa bật Học tập hoặc chưa có trạng thái: không hiện gì', () => {
    expect(btvnLmsNote('TAT', true)).toBeNull();
    expect(btvnLmsNote(undefined, true)).toBeNull();
  });
  it('sẽ tự tạo: chỉ nhắc khi đã nhập BTVN', () => {
    expect(btvnLmsNote('SAN_SANG', true)?.text).toContain('sẽ thành bài');
    expect(btvnLmsNote('SAN_SANG', false)).toBeNull();
  });
  it('đã có em nộp: cảnh báo nội dung bài không đổi (kể cả khi xoá BTVN)', () => {
    const note = btvnLmsNote('DA_CO_EM_NOP', false);
    expect(note?.tone).toBe('warning');
    expect(note?.text).toContain('không đổi');
  });
  it('buổi cuối: nhắc vào Giao bài chọn hạn khi có BTVN', () => {
    expect(btvnLmsNote('KHONG_CO_BUOI_SAU', true)?.text).toContain('chọn hạn');
    expect(btvnLmsNote('KHONG_CO_BUOI_SAU', false)).toBeNull();
  });
  it('đã có bài giao riêng: báo không tạo thêm', () => {
    expect(btvnLmsNote('GIAO_TAY', true)?.text).toContain('không tạo thêm');
  });
});
