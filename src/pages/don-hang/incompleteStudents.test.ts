// Mig 1105: khung «Có học sinh chưa đủ thông tin» chỉ đúng chỗ bổ sung của từng dòng. Dữ liệu giả.
import { describe, expect, it } from 'vitest';
import { incompleteStudents } from './incompleteStudents';
import type { OrderLine } from './orderTypes';

const line = (p: Partial<OrderLine>): OrderLine =>
  ({
    line_no: 1,
    student_id: null,
    student_name: 'Em Giả Toán',
    student_birth_year: 2013,
    student_code: null,
    student_complete: true,
    ...p,
  }) as OrderLine;

describe('incompleteStudents', () => {
  it('dòng đơn tái tục (có hồ sơ học sinh) thiếu năm sinh: chỉ về hồ sơ học sinh', () => {
    const r = incompleteStudents([
      line({
        line_no: 1,
        student_id: 'hs-1',
        student_code: 'HS-0001',
        student_birth_year: null,
        student_complete: false,
      }),
    ]);
    expect(r.profile).toEqual([
      { line_no: 1, student_id: 'hs-1', label: 'Em Giả Toán', missing: 'năm sinh' },
    ]);
    expect(r.opportunity).toEqual([]);
  });
  it('em chỉ ở danh sách em của cơ hội: chỉ về cơ hội', () => {
    const r = incompleteStudents([
      line({ line_no: 2, student_name: null, student_birth_year: null, student_complete: false }),
      line({ line_no: 3 }),
    ]);
    expect(r.profile).toEqual([]);
    expect(r.opportunity).toEqual([2]);
  });
  it('dòng đủ thông tin không hiện', () => {
    expect(incompleteStudents([line({ student_id: 'hs-2' })])).toEqual({
      profile: [],
      opportunity: [],
    });
  });
});
