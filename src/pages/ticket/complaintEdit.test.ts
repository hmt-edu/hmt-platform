// Soi UX CSKH dòng 34 (khung SOI2_CS07_sua): phần riêng khiếu nại sửa chung nút Sửa của trang. Gói gửi máy chủ chỉ gồm ô có đổi,
// để nhật ký ghi đúng trường đổi; không đổi gì thì không gọi hàm.
import { describe, expect, it } from 'vitest';
import { complaintOf, complaintPatch } from './complaintEdit';

const base = complaintOf({
  accused_user_id: 'gv-1',
  complaint_date: '2026-12-20',
  customer_wish: 'Học bù buổi Toán 6',
  root_cause: null,
  compensation_note: null,
});

describe('phần riêng khiếu nại trong chế độ Sửa chung', () => {
  it('giá trị ban đầu lấy từ ticket, ô chưa có là rỗng', () => {
    expect(base).toEqual({
      accused: 'gv-1',
      date: '2026-12-20',
      wish: 'Học bù buổi Toán 6',
      cause: '',
      compensation: '',
    });
  });

  it('không đổi gì: không gửi', () => {
    expect(complaintPatch(base, { ...base })).toBeNull();
  });

  it('chỉ gửi ô có đổi; xoá người bị khiếu nại, ngày thì gửi null', () => {
    expect(complaintPatch(base, { ...base, cause: 'Giáo viên dạy nhanh' })).toEqual({
      root_cause: 'Giáo viên dạy nhanh',
    });
    expect(complaintPatch(base, { ...base, accused: '', date: '' })).toEqual({
      accused_user_id: null,
      complaint_date: null,
    });
  });
});
