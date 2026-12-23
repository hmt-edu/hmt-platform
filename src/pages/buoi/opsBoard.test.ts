import { describe, expect, it } from 'vitest';
import { attendanceSummary, changeOne, isMismatch, markRestPresent, statusOf } from './opsBoard';
import type { OpsStudent } from './sessionTypes';

const st = (id: string, ops: string | null, teacher: string | null = null): OpsStudent => ({
  student_id: id,
  student_code: `HS${id}`,
  full_name: `Em ${id}`,
  ops_status_code: ops,
  contact_reason_code: null,
  ops_note: null,
  teacher_status_code: teacher,
});

describe('BUOI15 điểm danh bấm là lưu (khung Soi UX 2)', () => {
  it('câu tóm tắt đếm có mặt, muộn, vắng và số em còn chưa điểm danh', () => {
    expect(
      attendanceSummary(['CO_MAT', 'CO_MAT', 'DI_MUON', 'VANG_CO_PHEP', 'VANG_KHONG_PHEP', null]),
    ).toBe('2 có mặt, 1 muộn, 2 vắng · còn 1 chưa điểm danh');
    expect(attendanceSummary([null, null])).toBe('Còn 2 chưa điểm danh');
    expect(attendanceSummary([])).toBe('');
  });

  it('bấm một nút chỉ gửi em đó, giữ trạng thái cũ để Hoàn tác; bấm lại nút đang chọn thì không gửi', () => {
    const a = st('a', null);
    expect(changeOne(a, {}, 'CO_MAT')).toEqual({
      next: [{ student_id: 'a', status_code: 'CO_MAT' }],
      prev: [{ student_id: 'a', status_code: null }],
    });
    expect(changeOne(a, { a: 'DI_MUON' }, 'DI_MUON')).toBeNull();
  });

  it('«Còn lại: Có mặt» chỉ đổi em chưa chọn (kể cả bản vừa bấm chưa tải lại)', () => {
    const list = [st('a', null), st('b', 'VANG_CO_PHEP'), st('c', null)];
    const change = markRestPresent(list, { c: 'DI_MUON' });
    expect(change?.next).toEqual([{ student_id: 'a', status_code: 'CO_MAT' }]);
    expect(change?.prev).toEqual([{ student_id: 'a', status_code: null }]);
    expect(markRestPresent([st('a', 'CO_MAT')], {})).toBeNull();
  });

  it('lệch với giáo viên khi cả hai đã có và khác nhau; giống nhau thì hết lệch ngay', () => {
    const a = st('a', 'CO_MAT', 'VANG_KHONG_PHEP');
    expect(isMismatch(a, {})).toBe(true);
    expect(isMismatch(a, { a: 'VANG_KHONG_PHEP' })).toBe(false);
    expect(isMismatch(st('b', null, 'CO_MAT'), {})).toBe(false);
    expect(statusOf(a, { a: null })).toBeNull();
  });
});
