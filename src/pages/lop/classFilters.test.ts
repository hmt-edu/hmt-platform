import { describe, expect, it } from 'vitest';
import type { ListState } from '../../list/types';
import {
  acceptClassSort,
  buildClassFilters,
  MISSING_SCHEDULE,
  MISSING_TEACHER,
  classGroupFilter,
  classOptionBranch,
  classSortParam,
  classTypeGroupKey,
  OFF_QUICK_VALUE,
} from './classFilters';
import { scheduleSlots } from './classConfig';
const empty: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: '',
  datePreset: '',
};

describe('Bộ lọc danh sách lớp (LOP-01)', () => {
  it('không lọc gì thì rỗng', () => {
    expect(buildClassFilters(empty)).toEqual({});
  });

  it('tìm theo mã lớp hoặc mã cũ, cắt khoảng trắng (R-LOP-15)', () => {
    expect(buildClassFilters({ ...empty, search: '  4M1 ' })).toEqual({ search: '4M1' });
  });

  it('lọc nhanh tình trạng duyệt và vận hành', () => {
    const f = buildClassFilters({
      ...empty,
      quick: { status: ['DA_DUYET', 'NHAP'], operating: ['DANG_HOC'] },
    });
    expect(f).toEqual({ status: ['DA_DUYET', 'NHAP'], operating: ['DANG_HOC'] });
  });

  it('điều kiện: cơ sở, môn, khối, phân loại; bỏ qua phép khác máy chủ chưa hiểu', () => {
    const f = buildClassFilters({
      ...empty,
      conditions: [
        { id: '1', field: 'branch', op: 'eq', value: 'b1' },
        { id: '2', field: 'subject', op: 'eq', value: 'TOAN' },
        { id: '3', field: 'grade', op: 'ne', value: 'K08' },
        { id: '4', field: 'type', op: 'eq', value: 'CB' },
      ],
    });
    expect(f).toEqual({ branch_id: 'b1', subject_code: 'TOAN', class_type_code: 'CB' });
  });

  it('mig 775: điều kiện Hình thức tổ chức gửi org_code', () => {
    const f = buildClassFilters({
      ...empty,
      conditions: [
        { id: '1', field: 'org', op: 'eq', value: 'RIENG' },
        { id: '2', field: 'type', op: 'eq', value: 'NC' },
      ],
    });
    expect(f).toEqual({ org_code: 'RIENG', class_type_code: 'NC' });
  });

  it('mig 775: Favorites cũ «Phân loại = Lớp riêng» gửi bằng org_code, mở nhóm Phân loại không ghi đè', () => {
    const lr = (extra: { id: string; field: string; op: 'eq'; value: string }[] = []) =>
      buildClassFilters({
        ...empty,
        conditions: [{ id: '1', field: 'type', op: 'eq', value: 'LR' }, ...extra],
      });
    expect(lr()).toEqual({ org_code: 'RIENG' });
    expect({ ...lr(), ...classGroupFilter('type', 'CB') }).toEqual({
      org_code: 'RIENG',
      class_type_code: 'CB',
    });
    // Lọc Lớp chung cùng Lớp riêng: giữ nguyên để máy chủ trả rỗng đúng nghĩa.
    expect(lr([{ id: '2', field: 'org', op: 'eq', value: 'CHUNG' }])).toEqual({
      org_code: 'CHUNG',
      class_type_code: 'LR',
    });
  });

  it('mig 775: khoá nhóm Phân loại theo cấp thật, lớp riêng chưa có cấp ở nhóm riêng', () => {
    expect(classTypeGroupKey({ class_type_code: 'NC' })).toBe('NC');
    expect(classTypeGroupKey({ class_type_code: 'LR', private_type_code: 'CB' })).toBe('CB');
    expect(classTypeGroupKey({ class_type_code: 'LR', private_type_code: null })).toBe(
      'LR_CHUA_CAP',
    );
  });

  it('sắp xếp: mặc định theo mã tăng dần', () => {
    expect(classSortParam(null, null)).toBe('code_asc');
    expect(classSortParam('code', 'desc')).toBe('code_desc');
    expect(classSortParam('start', 'desc')).toBe('start_desc');
  });
  it('sắp xếp theo Môn, Cơ sở, Sĩ số, Khai giảng hai chiều (mig 1015); cột khác về mặc định', () => {
    expect(classSortParam('subject', 'asc')).toBe('subject_asc');
    expect(classSortParam('branch', 'desc')).toBe('branch_desc');
    expect(classSortParam('size', 'desc')).toBe('size_desc');
    expect(classSortParam('start', 'asc')).toBe('start_asc');
    expect(classSortParam('room', 'asc')).toBe('code_asc');
  });
});

describe('scheduleSlots (lịch học ở danh sách Lớp, T13 một ô một thông tin)', () => {
  const t = (weekday: number, room?: string | null, start = '18:00:00') => ({
    weekday,
    start_time: start,
    end_time: '19:30:00',
    teacher_name: 'GV A',
    room_name: room ?? null,
  });
  it('mỗi khung một dòng tách Thứ, Giờ, Phòng; sắp theo thứ rồi giờ; không ghép giáo viên', () => {
    expect(scheduleSlots([t(5, 'P201'), t(1, 'P202')])).toEqual([
      { day: 'Thứ 2', time: '18:00–19:30', room: 'P202' },
      { day: 'Thứ 6', time: '18:00–19:30', room: 'P201' },
    ]);
  });
  it('khung chưa có phòng thì phòng là «—»', () => {
    expect(scheduleSlots([t(2)])).toEqual([{ day: 'Thứ 3', time: '18:00–19:30', room: '\u00a0' }]);
  });
});

describe('classGroupFilter (bộ lọc của một nhóm Group By)', () => {
  it('ánh xạ trường nhóm sang bộ lọc của list_classes', () => {
    expect(classGroupFilter('subject', 'TOAN')).toEqual({ subject_code: 'TOAN' });
    expect(classGroupFilter('grade', 'K09')).toEqual({ grade_code: 'K09' });
    expect(classGroupFilter('type', 'CB')).toEqual({ class_type_code: 'CB' });
    expect(classGroupFilter('branch', 'b1')).toEqual({ branch_id: 'b1' });
    expect(classGroupFilter('status', 'DA_DUYET')).toEqual({ status: ['DA_DUYET'] });
    expect(classGroupFilter('operating', 'DANG_HOC')).toEqual({ operating: ['DANG_HOC'] });
  });
  it('nhóm «Chưa có» (khoá rỗng) hoặc trường lạ không lọc thêm', () => {
    expect(classGroupFilter('subject', '')).toEqual({});
    expect(classGroupFilter('khac', 'x')).toEqual({});
  });
});

describe('chip «Lệch lịch» (D2b)', () => {
  it('bật chip thì gửi schedule_off = true; không bật thì không gửi', () => {
    expect(buildClassFilters({ ...empty, quick: { off: [OFF_QUICK_VALUE] } })).toEqual({
      schedule_off: true,
    });
    expect(buildClassFilters(empty)).toEqual({});
  });
});

describe('Lọc theo Giáo viên, Thứ, Phòng (Soi UX Đào tạo dòng 6)', () => {
  it('gửi teacher_id, weekday (số), room_id', () => {
    const state: ListState = {
      ...empty,
      conditions: [
        { id: '1', field: 'teacher', op: 'eq', value: 'gv-1' },
        { id: '2', field: 'weekday', op: 'eq', value: '1' },
        { id: '3', field: 'room', op: 'eq', value: 'p-1' },
      ],
    };
    expect(buildClassFilters(state)).toEqual({ teacher_id: 'gv-1', weekday: 1, room_id: 'p-1' });
  });

  it('danh sách Giáo viên, Phòng lấy theo cơ sở đang xem, không có thì cơ sở đã lọc', () => {
    const state: ListState = {
      ...empty,
      conditions: [{ id: '1', field: 'branch', op: 'eq', value: 'cs-2' }],
    };
    expect(classOptionBranch('cs-1', state)).toBe('cs-1');
    expect(classOptionBranch(null, state)).toBe('cs-2');
    expect(classOptionBranch(null, empty)).toBe('');
  });
});

describe('Bấm tiêu đề cột sắp (Ra soát 07:40, lỗi sau #1739)', () => {
  it('Môn, Cơ sở, Sĩ số được giữ và gửi đúng p_sort', () => {
    for (const key of [
      'subject',
      'branch',
      'size',
      'code',
      'start',
      'weekday',
      'time',
      'teacher',
    ]) {
      const next = acceptClassSort({ key, direction: 'asc' as const });
      expect(next).toEqual({ key, direction: 'asc' });
    }
    const size = acceptClassSort({ key: 'size', direction: 'asc' as const });
    expect(classSortParam(size?.key ?? null, size?.direction ?? null)).toBe('size_asc');
    // Mig 1040 (Soi UX Đào tạo dòng 11): Thứ, Giờ học, Giáo viên sắp ở máy chủ.
    expect(classSortParam('weekday', 'desc')).toBe('weekday_desc');
    expect(classSortParam('teacher', 'asc')).toBe('teacher_asc');
  });

  it('cột không sắp được ở máy chủ thì bỏ sắp', () => {
    expect(acceptClassSort({ key: 'schedule', direction: 'asc' as const })).toBeNull();
    expect(acceptClassSort(null)).toBeNull();
  });
});

describe('Chip «Còn thiếu»: Chưa có lịch, Chưa có giáo viên (Chat 08:37)', () => {
  it('gửi missing với giá trị đã chọn', () => {
    expect(buildClassFilters({ ...empty, quick: { missing: [MISSING_SCHEDULE] } })).toEqual({
      missing: ['SCHEDULE'],
    });
    expect(
      buildClassFilters({ ...empty, quick: { missing: [MISSING_SCHEDULE, MISSING_TEACHER] } }),
    ).toEqual({
      missing: ['SCHEDULE', 'TEACHER'],
    });
  });
  it('bỏ giá trị lạ', () => {
    expect(buildClassFilters({ ...empty, quick: { missing: ['X'] } })).toEqual({});
  });
});
