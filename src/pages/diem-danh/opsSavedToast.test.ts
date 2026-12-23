import { describe, expect, it } from 'vitest';
import { opsSavedToast } from './opsSavedToast';

const statuses = [
  { value: 'CO_MAT', label: 'Có mặt' },
  { value: 'VANG', label: 'Vắng' },
];

describe('Soi UX Đào tạo dòng 64: lưu điểm danh có toast và Hoàn tác', () => {
  it('đổi từ Vắng sang Có mặt: toast ghi tên em, trạng thái mới; Hoàn tác về Vắng', () => {
    expect(opsSavedToast('Em Giả A', 'CO_MAT', 'VANG', statuses)).toEqual({
      title: 'Đã lưu điểm danh Em Giả A: Có mặt',
      undoCode: 'VANG',
    });
  });
  it('trước đó trống: Hoàn tác xoá về trống', () => {
    expect(opsSavedToast('Em Giả A', 'VANG', null, statuses).undoCode).toBe('');
  });
  it('bấm lại ô đang chọn (xoá về trống): toast «Đã bỏ», Hoàn tác về trạng thái cũ', () => {
    expect(opsSavedToast('Em Giả A', '', 'CO_MAT', statuses)).toEqual({
      title: 'Đã bỏ điểm danh Em Giả A',
      undoCode: 'CO_MAT',
    });
  });
});
