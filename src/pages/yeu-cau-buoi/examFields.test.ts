import { describe, expect, it } from 'vitest';
import { EMPTY_EXAM, examChargeNote, examRpcArgs, validateExam } from './examFields';

describe('kiểm nhập ô Buổi kiểm tra (A25)', () => {
  it('để trống điểm tối đa: hợp lệ (máy chủ lấy mặc định)', () => {
    expect(validateExam(EMPTY_EXAM)).toEqual({});
  });
  it('điểm tối đa phải lớn hơn 0', () => {
    expect(validateExam({ ...EMPTY_EXAM, maxScore: '0' }).maxScore).toBeDefined();
    expect(validateExam({ ...EMPTY_EXAM, maxScore: 'abc' }).maxScore).toBeDefined();
    expect(validateExam({ ...EMPTY_EXAM, maxScore: '10' })).toEqual({});
  });
  it('tham số gửi máy chủ: luôn là điểm tổng (Q-58); trống thì null', () => {
    expect(examRpcArgs({ ...EMPTY_EXAM, scope: ' Hàm số ', maxScore: '2,5' })).toEqual({
      p_scope: 'Hàm số',
      p_max_score: 2.5,
      p_mode: 'TONG',
      p_max_memory: 0,
      p_max_understand: 0,
      p_max_apply: 0,
      p_type_code: 'KIEM_TRA',
    });
    expect(examRpcArgs(EMPTY_EXAM).p_max_score).toBeNull();
  });
  it('gửi đúng loại kiểm tra đã chọn (giữa kỳ, cuối kỳ; A25)', () => {
    expect(examRpcArgs({ ...EMPTY_EXAM, typeCode: 'KT_GIUA_KY' }).p_type_code).toBe('KT_GIUA_KY');
  });
  it('câu giải thích tính giờ theo loại yêu cầu', () => {
    expect(examChargeNote('CUNG_CO')).toContain('trừ giờ như buổi Chính');
    expect(examChargeNote('HOC_BU')).toContain('không trừ giờ');
  });
});
