import { describe, expect, it } from 'vitest';
import {
  EMPTY_ENROLL_STATE,
  ENROLL_GROUP_FIELD_OF,
  buildEnrollFilters,
  enrollGroupFilter,
} from './enrollFilters';

describe('Group By Ghi danh (Kho #17)', () => {
  it('trường nhóm: hình thức học, lớp, tình trạng; thêm cơ sở, môn, khối (mig 991)', () => {
    expect(Object.keys(ENROLL_GROUP_FIELD_OF)).toEqual([
      'mode',
      'class',
      'status',
      'branch',
      'subject',
      'grade',
    ]);
  });
  it('Soi UX Đào tạo dòng 39: mở nhóm Cơ sở, Môn, Khối lọc đúng; Khối «Chưa có» là chưa có lớp', () => {
    expect(enrollGroupFilter('branch', 'b1')).toEqual({ branch_id: 'b1' });
    expect(enrollGroupFilter('subject', 'TOAN')).toEqual({ subject_code: ['TOAN'] });
    expect(enrollGroupFilter('grade', 'K08')).toEqual({ grade_code: ['K08'] });
    expect(enrollGroupFilter('grade', '')).toEqual({ no_class: true });
    expect(enrollGroupFilter('subject', '')).toEqual({});
  });
  it('mở nhóm lọc đúng theo khoá', () => {
    expect(enrollGroupFilter('mode', 'OFF')).toEqual({ delivery_mode_code: ['OFF'] });
    expect(enrollGroupFilter('class', 'abc')).toEqual({ class_id: 'abc' });
    expect(enrollGroupFilter('status', 'DANG_HOC')).toEqual({ status: ['DANG_HOC'] });
  });
  it('nhóm «Chưa có»: lớp trống nghĩa là chưa có lớp; trường khác không lọc thêm', () => {
    expect(enrollGroupFilter('class', '')).toEqual({ no_class: true });
    expect(enrollGroupFilter('mode', '')).toEqual({});
    expect(enrollGroupFilter('status', '')).toEqual({});
  });
});

describe('Filters Môn, Khối (Soi UX Đào tạo dòng 39, mig 991)', () => {
  it('điều kiện Môn, Khối gửi mảng mã lên máy chủ', () => {
    const state = {
      ...EMPTY_ENROLL_STATE,
      conditions: [
        { id: '1', field: 'subject', op: 'in' as const, value: ['TOAN', 'VAN'] },
        { id: '2', field: 'grade', op: 'in' as const, value: 'K08' },
      ],
    };
    expect(buildEnrollFilters(state, [])).toEqual({
      subject_code: ['TOAN', 'VAN'],
      grade_code: ['K08'],
    });
  });
  it('không chọn Môn, Khối thì không gửi', () => {
    expect(buildEnrollFilters(EMPTY_ENROLL_STATE, [])).toEqual({});
  });
});
