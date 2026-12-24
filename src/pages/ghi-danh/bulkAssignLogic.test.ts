import { describe, expect, it } from 'vitest';
import { assignableIds, assignDateOptions, precheckLabel, precheckReason } from './bulkAssignLogic';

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

describe('assignDateOptions: mỗi ngày một lựa chọn', () => {
  it('lớp hai buổi cùng ngày: gộp thành một lựa chọn, ghi cả hai số buổi', () => {
    const o = assignDateOptions([
      { date: '2026-12-29', session_no: 3 },
      { date: '2026-12-29', session_no: 4 },
      { date: '2026-12-31', session_no: 5 },
    ]);
    expect(o.map((x) => x.value)).toEqual(['2026-12-29', '2026-12-31']);
    expect(o[0]?.label).toMatch(/^29\/12 · .*buổi 3, 4$/);
    expect(o[1]?.label).toMatch(/buổi 5$/);
  });
  it('buổi chưa đánh số: không ghi số buổi', () => {
    expect(assignDateOptions([{ date: '2026-12-29', session_no: null }])[0]?.label).not.toMatch(
      /buổi/,
    );
  });
});
