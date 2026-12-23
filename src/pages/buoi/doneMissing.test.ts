import { describe, expect, it } from 'vitest';
import { missingTarget } from './doneMissing';

describe('Hộp «Chưa đánh dấu Done được»: mỗi điều thiếu dẫn tới chỗ làm (khung BUOI02_done_thieu)', () => {
  it('thiếu điểm danh mở tab Điểm danh; thiếu nhận xét, chấm, BTVN mở trang nhận xét; câu lạ không có liên kết', () => {
    expect(missingTarget('Giáo viên chưa điểm danh 3 em.')).toBe('attendance');
    expect(missingTarget('Còn 4 ô nhận xét chưa đánh giá.')).toBe('review');
    expect(missingTarget('Giáo viên chưa chấm BTVN buổi trước cho 2 em.')).toBe('review');
    expect(missingTarget('Giáo viên chưa chấm điểm kiểm tra 1 em.')).toBe('review');
    expect(missingTarget('Chưa có nội dung buổi.')).toBeNull();
  });
});
