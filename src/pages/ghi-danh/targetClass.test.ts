// Soi UX LOP-03: «Xếp thêm» từ một lớp mang lớp đích theo; hộp Xếp lớp chọn sẵn lớp đó khi hợp, không hợp thì nói rõ.
import { describe, expect, it } from 'vitest';
import { addMoreHref } from '../lop/classStudents';
import { targetClassChoice } from './enrollLogic';
import type { MatchingClass } from './enrollTypes';

const base: MatchingClass = {
  id: 'c1',
  code: 'CS9-2627-TOAN-K08-CB-A-002',
  subject_name: 'Toán',
  class_type_name: 'Cơ bản',
  level_name: null,
  grade_code: 'K08',
  group_id: null,
  group_name: null,
  schedule_text: null,
  teacher_name: null,
  seats_left: 5,
  has_sessions: true,
  class_start_date: '2027-01-05',
  weekdays: [2],
  upcoming: [{ date: '2027-01-05', session_no: 1 }],
  clash_sessions: 0,
};

describe('Xếp thêm: đường dẫn mang lớp đích và cơ sở của lớp', () => {
  it('có lớp thì mang mã lớp, mã hiển thị, cơ sở; vẫn bật Chờ xếp lớp', () => {
    const url = new URL(
      addMoreHref('c1', { code: base.code, branch_id: 'b9' }),
      'https://x.invalid',
    );
    expect(url.pathname).toBe('/crm/ghi-danh');
    expect(url.searchParams.get('loc')).toBe('cho-xep-lop');
    expect(url.searchParams.get('lop')).toBe('c1');
    expect(url.searchParams.get('ma-lop')).toBe(base.code);
    expect(url.searchParams.get('co-so')).toBe('b9');
  });
  it('chưa tải xong lớp thì chỉ mở Chờ xếp lớp', () => {
    expect(addMoreHref('c1', undefined)).toBe('/crm/ghi-danh?loc=cho-xep-lop');
  });
});

describe('Hộp Xếp lớp: chọn sẵn lớp đích', () => {
  it('lớp đích hợp và không trùng buổi thì chọn sẵn, không báo', () => {
    expect(targetClassChoice([base], 'c1')).toEqual({ target: base, note: null });
  });
  it('không có lớp đích thì không chọn, không báo', () => {
    expect(targetClassChoice([base], null)).toEqual({ target: null, note: null });
  });
  it('lớp đích không nằm trong lớp hợp với ghi danh thì báo chọn lớp khác', () => {
    const r = targetClassChoice([base], 'khac');
    expect(r.target).toBeNull();
    expect(r.note).toMatch(/không hợp với ghi danh này/);
  });
  it('lớp đích trùng buổi thì không chọn sẵn, báo lý do trùng', () => {
    const r = targetClassChoice([{ ...base, clash_sessions: 2 }], 'c1');
    expect(r.target).toBeNull();
    expect(r.note).toMatch(/Trùng 2 buổi/);
  });
});
