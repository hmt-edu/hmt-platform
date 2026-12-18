import { describe, expect, it } from 'vitest';
import { originText, updatedText, type RecordOrigin } from './useRecordOrigin';

const base: RecordOrigin = {
  origin_type: 'PHIEU_TEST',
  origin_code: 'PKT-GIA-1',
  created_at: '2026-11-10T03:00:00Z',
  updated_at: '2026-11-12T03:30:00Z',
  updated_by_name: 'Nhân viên giả',
};

describe('nguồn tạo hồ sơ', () => {
  it('ghi loại nguồn, mã và ngày tạo', () => {
    expect(originText(base)).toBe('Tạo tự động từ phiếu test PKT-GIA-1 ngày 10/11/2026');
    expect(originText({ ...base, origin_type: 'HOC_THU', origin_code: 'CH-GIA-2' })).toBe(
      'Tạo tự động từ buổi học thử của cơ hội CH-GIA-2 ngày 10/11/2026',
    );
    expect(originText({ ...base, origin_type: 'NHAP_DU_LIEU', origin_code: null })).toBe(
      'Nhập từ dữ liệu cũ ngày 10/11/2026',
    );
  });
  it('không xác định được thì «—»', () => {
    expect(originText({ ...base, origin_type: null, origin_code: null })).toBe('—');
  });
  it('cập nhật lần cuối: có tên người sửa thì ghi, không có thì chỉ giờ', () => {
    expect(updatedText(base)).toBe('12/11/2026 10:30 bởi Nhân viên giả');
    expect(updatedText({ ...base, updated_by_name: null })).toBe('12/11/2026 10:30');
  });
});
