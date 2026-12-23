import { describe, expect, it } from 'vitest';
import { btvnLmsLink, btvnLmsNote } from './btvnLms';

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
  it('buổi cuối: báo chưa tự tạo bài khi có BTVN', () => {
    expect(btvnLmsNote('KHONG_CO_BUOI_SAU', true)?.text).toContain('chưa tự tạo bài');
    expect(btvnLmsNote('KHONG_CO_BUOI_SAU', false)).toBeNull();
  });
  it('đã có bài giao riêng: báo không tạo thêm', () => {
    expect(btvnLmsNote('GIAO_TAY', true)?.text).toContain('không tạo thêm');
  });
});

describe('lối vào mục Giao bài từ GV-06 (C-1205-15)', () => {
  it('buổi đã có bài: mở đúng bài, chưa biết mã thì mở danh sách của lớp', () => {
    expect(btvnLmsLink('DA_TAO', 'L1', 'S1', 'A1')?.to).toBe('/gv/lop/L1/bai-giao/A1');
    expect(btvnLmsLink('DA_CO_EM_NOP', 'L1', 'S1', null)?.to).toBe('/gv/lop/L1/bai-giao');
    expect(btvnLmsLink('GIAO_TAY', 'L1', 'S1', 'A2')?.to).toBe('/gv/lop/L1/bai-giao/A2');
  });
  it('chưa có buổi sau: mở form Giao bài đã chọn sẵn buổi này', () => {
    expect(btvnLmsLink('KHONG_CO_BUOI_SAU', 'L1', 'S1', null)?.to).toBe(
      '/gv/lop/L1/bai-giao/moi?buoi=S1',
    );
  });
  it('cơ sở tắt Học tập, sẵn sàng tạo, thiếu lớp hoặc chưa có trạng thái: không hiện lối vào', () => {
    expect(btvnLmsLink('TAT', 'L1', 'S1', null)).toBeNull();
    expect(btvnLmsLink('SAN_SANG', 'L1', 'S1', null)).toBeNull();
    expect(btvnLmsLink('DA_TAO', null, 'S1', 'A1')).toBeNull();
    expect(btvnLmsLink(undefined, 'L1', 'S1', null)).toBeNull();
  });
});
