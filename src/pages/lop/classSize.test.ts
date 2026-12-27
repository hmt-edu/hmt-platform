import { describe, expect, it } from 'vitest';
import { classSizeFromStudents, classSizeText, recordSizeText } from './classLabels';

describe('Sĩ số lớp không tính em Bảo lưu (Q-205, mig 1123)', () => {
  it('không có em bảo lưu thì chỉ hiện số', () => {
    expect(classSizeText(6, 0)).toBe('6');
    expect(classSizeText(6, undefined)).toBe('6');
  });
  it('có em bảo lưu thì ghi riêng', () => {
    expect(classSizeText(6, 1)).toBe('6, bảo lưu 1');
  });
  it('kèm sĩ số tối đa khi lớp đặt sĩ số', () => {
    expect(classSizeText(6, 1, 20)).toBe('6/20, bảo lưu 1');
    expect(classSizeText(6, 0, 20)).toBe('6/20');
  });
  it('kèm đơn vị khi không có sĩ số tối đa', () => {
    expect(classSizeText(6, 1, 0, 'học sinh')).toBe('6 học sinh, bảo lưu 1');
  });
  it('hồ sơ lớp tách em bảo lưu khỏi sĩ số, cùng phép với danh sách', () => {
    const students = [
      { enrollment_status: 'DANG_HOC' },
      { enrollment_status: 'DA_XEP_LOP' },
      { enrollment_status: 'BAO_LUU' },
    ];
    expect(classSizeFromStudents(students)).toEqual({ active: 2, onHold: 1 });
    expect(recordSizeText(students)).toBe('2, bảo lưu 1');
    expect(recordSizeText([])).toBe('0');
  });
});
