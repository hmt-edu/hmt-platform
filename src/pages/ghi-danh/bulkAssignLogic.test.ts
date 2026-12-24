import { describe, expect, it } from 'vitest';
import { assignableIds, precheckLabel, precheckReason } from './bulkAssignLogic';

const r = (id: string, ok: boolean, code: string | null = null, message: string | null = null) => ({
  enrollment_id: id,
  ok,
  code,
  message,
});

describe('Xếp n em vào lớp (LOP-03 dòng 129)', () => {
  it('nhãn kết quả theo mã lỗi máy chủ', () => {
    expect(precheckLabel(r('a', true))).toBe('Xếp được');
    expect(precheckLabel(r('a', false, 'HMT_XEP_LOP_TRUNG_GIO'))).toBe('Trùng giờ');
    expect(precheckLabel(r('a', false, 'HMT_LOP_HET_CHO'))).toBe('Hết chỗ');
    expect(precheckLabel(r('a', false, 'HMT_NGAY_VAO_LOP_SAI'))).toBe('Ngày không hợp');
    expect(precheckLabel(r('a', false, 'HMT_LOP_SAI_KHOI'))).toBe('Không hợp lớp');
  });
  it('lý do bỏ tiền tố «Xếp lớp: »', () => {
    expect(precheckReason(r('a', false, null, 'Xếp lớp: lớp không đúng khối của gói.'))).toBe(
      'lớp không đúng khối của gói.',
    );
  });
  it('chỉ xếp các em Xếp được, giữ thứ tự', () => {
    expect(assignableIds([r('a', true), r('b', false, 'X'), r('c', true)])).toEqual(['a', 'c']);
  });
});
