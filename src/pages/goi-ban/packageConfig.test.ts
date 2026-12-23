// Soi UX Cấu hình dòng 2: Gói bán dùng khuôn danh sách chung; lọc nhanh Trạng thái, Loại gói, Môn chuyển thành bộ lọc máy chủ.
import { describe, expect, it } from 'vitest';
import { packageFilters } from './packageConfig';

describe('packageFilters', () => {
  it('không chọn gì: chỉ có ô tìm', () => {
    expect(packageFilters('toan', {})).toEqual({ q: 'toan', status: '', type: '', subject: '' });
  });
  it('lọc nhanh mỗi nhóm một giá trị thành bộ lọc máy chủ', () => {
    expect(packageFilters('', { status: ['inactive'], type: ['LC'], subject: ['TOAN'] })).toEqual({
      q: '',
      status: 'inactive',
      type: 'LC',
      subject: 'TOAN',
    });
  });
  it('giá trị trạng thái lạ bị bỏ, không gửi lên máy chủ', () => {
    expect(packageFilters('', { status: ['xoa'] }).status).toBe('');
  });
});
