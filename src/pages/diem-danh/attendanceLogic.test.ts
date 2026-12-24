import { describe, expect, it } from 'vitest';
import type { ListState } from '../../list/types';
import {
  nextOpsStatus,
  attendanceFilters,
  boardGroups,
  classGroupLabel,
  isMismatch,
  toggleQuick,
} from './attendanceLogic';
import type { BoardRow } from './attendanceTypes';

const row = (student_id: string, k1: string, k2: string | null = null): BoardRow => ({
  session_id: 'b',
  session_date: '2026-11-27',
  student_id,
  student_code: student_id,
  student_name: student_id,
  start_time: '18:00',
  end_time: '19:30',
  class_id: 'c',
  class_code: 'LOP',
  subject_name: 'Toán',
  grade_code: null,
  parent_name: 'Phụ huynh giả',
  parent_phone: null,
  teacher_name: null,
  cskh_name: null,
  locked: false,
  ops_status_code: null,
  teacher_status_code: null,
  teacher_marked_at: null,
  contact_reason_code: null,
  contact_reason_name: null,
  ops_note: null,
  teacher_note: null,
  k1,
  k2,
});

describe('màn Điểm danh', () => {
  it('nhóm hai cấp giữ thứ tự máy chủ, số đếm lấy của cả bộ lọc', () => {
    const tree = boardGroups(
      [row('a', 'd2', 'L1'), row('b', 'd2', 'L2'), row('c', 'd1', 'L1')],
      [
        { k1: 'd1', k2: 'L1', count: 4 },
        { k1: 'd2', k2: 'L1', count: 2 },
        { k1: 'd2', k2: 'L2', count: 3 },
      ],
      ['date', 'class'],
      (_, key) => key,
    );
    expect(
      tree.map((g) => [g.label, g.count, g.children.map((c) => [c.label, c.count, c.rows.length])]),
    ).toEqual([
      [
        'd2',
        5,
        [
          ['L1', 2, 1],
          ['L2', 3, 1],
        ],
      ],
      ['d1', 4, [['L1', 4, 1]]],
    ]);
  });
  it('ba tầng Phụ trách › Giờ bắt đầu › Lớp: dòng ở tầng lá, số đếm từng tầng (mig 1079)', () => {
    const r3 = (id: string, k1: string, k2: string, k3: string) => ({ ...row(id, k1, k2), k3 });
    const tree = boardGroups(
      [r3('a', 'An', '16:00', 'L1'), r3('b', 'An', '18:00', 'L2'), r3('c', '', '16:00', 'L3')],
      [
        { k1: 'An', k2: '16:00', k3: 'L1', count: 2 },
        { k1: 'An', k2: '18:00', k3: 'L2', count: 1 },
        { k1: '', k2: '16:00', k3: 'L3', count: 4 },
      ],
      ['cskh', 'start_time', 'class'],
      (f, k) => (f === 'cskh' && k === '' ? 'Chưa giao' : k),
    );
    expect(
      tree.map((g) => [
        g.label,
        g.count,
        g.children.map((t) => [
          t.label,
          t.count,
          t.children.map((c) => [c.label, c.count, c.rows.length]),
        ]),
      ]),
    ).toEqual([
      [
        'An',
        3,
        [
          ['16:00', 2, [['L1', 2, 1]]],
          ['18:00', 1, [['L2', 1, 1]]],
        ],
      ],
      ['Chưa giao', 4, [['16:00', 4, [['L3', 4, 1]]]]],
    ]);
    expect(tree[0]?.children[0]?.children[0]?.key).toBe('g:cskh=An/start_time=16:00/class=L1');
  });
  it('một cấp: dòng nằm ngay trong nhóm; không nhóm thì không có cây', () => {
    const rows = [row('a', 'x'), row('b', 'x')];
    expect(
      boardGroups(rows, [{ k1: 'x', k2: null, count: 2 }], ['class'], (_, k) => k)[0]?.rows,
    ).toHaveLength(2);
    expect(boardGroups(rows, [], [], (_, k) => k)).toEqual([]);
  });
  it('lệch chỉ khi hai cột đều có và khác nhau', () => {
    const base = row('a', 'x');
    expect(isMismatch({ ...base, ops_status_code: 'CO_MAT' })).toBe(false);
    expect(isMismatch({ ...base, ops_status_code: 'CO_MAT', teacher_status_code: 'DI_MUON' })).toBe(
      true,
    );
  });
});

const base: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: ['date', 'class'],
  columns: [],
  dateField: 'session_date',
  datePreset: 'today',
};

describe('thanh công cụ K03 → bộ lọc máy chủ', () => {
  const today = '2026-11-30';
  it('mốc ngày và điều kiện Filters thành tham số app.attendance_board', () => {
    const f = attendanceFilters(
      {
        ...base,
        datePreset: 'range:2026-11-24:2026-11-30',
        quick: { quick: ['LECH'] },
        conditions: [
          { id: '1', field: 'class', op: 'eq', value: 'lop-1' },
          { id: '2', field: 'teacher', op: 'eq', value: ['gv-1'] },
          { id: '3', field: 'cskh', op: 'ne', value: 'bo-qua' },
        ],
      },
      today,
    );
    expect(f).toEqual({
      from: '2026-11-24',
      to: '2026-11-30',
      class_id: 'lop-1',
      teacher_id: 'gv-1',
      quick: ['LECH'],
      group: ['date', 'class'],
    });
  });
  it('ô tìm gửi khoá q (bỏ khoảng trắng hai đầu), trống thì không gửi', () => {
    expect(attendanceFilters({ ...base, search: '  em a ' }, today).q).toBe('em a');
    expect(attendanceFilters({ ...base, search: '   ' }, today).q).toBeUndefined();
  });
  it('«Tất cả thời gian» coi là hôm nay (máy chủ giới hạn số ngày)', () => {
    expect(attendanceFilters({ ...base, datePreset: '' }, today)).toMatchObject({
      from: today,
      to: today,
    });
  });
  it('bấm số đếm bật/tắt lọc nhanh', () => {
    const on = toggleQuick(base, 'VANG');
    expect(on.quick.quick).toEqual(['VANG']);
    expect(toggleQuick(on, 'VANG').quick.quick).toEqual([]);
  });
  it('nhãn nhóm Lớp «Toán K09 · mã lớp»', () => {
    const r = { ...row('a', 'LOP'), grade_code: 'K09' };
    expect(classGroupLabel([r], 'LOP')).toBe('Toán K09 · LOP');
    expect(classGroupLabel([], 'KHAC')).toBe('KHAC');
  });
});

describe('Lệch (R-DD-06), cùng định nghĩa với nhãn buổi ở máy chủ (session_progress, attendance_board)', () => {
  it('giáo viên Có mặt, vận hành Vắng có phép: Lệch', () => {
    expect(
      isMismatch({
        ...row('a', 'x'),
        teacher_status_code: 'CO_MAT',
        ops_status_code: 'VANG_CO_PHEP',
      }),
    ).toBe(true);
  });
  it('một bên chưa tích: không Lệch; hai bên giống nhau: không Lệch', () => {
    expect(isMismatch({ ...row('a', 'x'), teacher_status_code: 'CO_MAT' })).toBe(false);
    expect(
      isMismatch({ ...row('a', 'x'), teacher_status_code: 'CO_MAT', ops_status_code: 'CO_MAT' }),
    ).toBe(false);
  });
});

describe('Ô Vận hành bỏ chọn (dòng 106, Chat chốt 22/12)', () => {
  it('bấm lại ô đang chọn thì xoá về trống; bấm ô khác thì đổi', () => {
    expect(nextOpsStatus('CO_MAT', 'CO_MAT')).toBe('');
    expect(nextOpsStatus('CO_MAT', 'VANG')).toBe('VANG');
    expect(nextOpsStatus(null, 'CO_MAT')).toBe('CO_MAT');
  });
});
