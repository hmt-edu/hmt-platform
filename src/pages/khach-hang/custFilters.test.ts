import { describe, expect, it } from 'vitest';
import type { ListState } from '../../list/types';
import { buildParentConfig, gradeText } from './custConfig';
import {
  buildParentFilters,
  nextDay,
  buildStudentFilters,
  custSortParam,
  newTicketForParentPath,
  parentGroupFilter,
} from './custFilters';

const empty: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: '',
  datePreset: '',
};

describe('Bộ lọc Khách hàng (KH-01, KH-04)', () => {
  it('không lọc gì thì rỗng', () => {
    expect(buildParentFilters(empty)).toEqual({});
    expect(buildStudentFilters(empty)).toEqual({});
  });

  it('phụ huynh: tìm, tình trạng, cơ sở tiếp nhận', () => {
    expect(
      buildParentFilters({
        ...empty,
        search: ' 0912 ',
        quick: { status: ['DANG_HOC'] },
        conditions: [{ id: '1', field: 'branch', op: 'eq', value: 'b1' }],
      }),
    ).toEqual({ search: '0912', status: ['DANG_HOC'], branch_id: 'b1' });
  });

  it('học sinh: tìm, tình trạng, cơ sở, khối; bỏ phép khác máy chủ chưa hiểu', () => {
    expect(
      buildStudentFilters({
        ...empty,
        quick: { status: ['DANG_HOC', 'BAO_LUU'] },
        conditions: [
          { id: '1', field: 'grade', op: 'eq', value: '9' },
          { id: '2', field: 'branch', op: 'ne', value: 'b1' },
        ],
      }),
    ).toEqual({ status: ['DANG_HOC', 'BAO_LUU'], grade: '9' });
  });

  it('phụ huynh (mig 1103): điều kiện Tên «Thiếu tên phụ huynh» gửi missing_name', () => {
    expect(
      buildParentFilters({
        ...empty,
        conditions: [{ id: '1', field: 'name_missing', op: 'eq', value: 'THIEU' }],
      }),
    ).toEqual({ missing_name: true });
  });

  it('lọc nhanh «Cần bổ sung»: Thiếu tên phụ huynh gửi missing_name, Thiếu năm sinh gửi missing_birth_year', () => {
    expect(buildParentFilters({ ...empty, quick: { missing: ['THIEU'] } })).toEqual({
      missing_name: true,
    });
    expect(buildStudentFilters({ ...empty, quick: { missing: ['THIEU'] } })).toEqual({
      missing_birth_year: true,
    });
    expect(buildStudentFilters({ ...empty, quick: { missing: [] } })).toEqual({});
  });

  it('học sinh (mig 1103): điều kiện Năm sinh «Thiếu năm sinh» gửi missing_birth_year', () => {
    expect(
      buildStudentFilters({
        ...empty,
        conditions: [{ id: '1', field: 'birth_year', op: 'eq', value: 'THIEU' }],
      }),
    ).toEqual({ missing_birth_year: true });
    expect(
      buildStudentFilters({
        ...empty,
        conditions: [{ id: '1', field: 'birth_year', op: 'eq', value: 'KHAC' }],
      }),
    ).toEqual({});
  });

  it('chữ cột Khối (mig 1103): em thiếu năm sinh ghi khối theo file', () => {
    expect(gradeText(7)).toBe('Lớp 7');
    expect(gradeText(null)).toBe('—');
    expect(gradeText(7, true)).toBe('Lớp 7 (theo file)');
    expect(gradeText(null, true)).toBe('Thiếu năm sinh');
  });

  it('sắp xếp', () => {
    expect(custSortParam(null, null)).toBe('code_asc');
    expect(custSortParam('name', 'asc')).toBe('name_asc');
    expect(custSortParam('code', 'desc')).toBe('code_desc');
  });
});

describe('parentGroupFilter (bộ lọc của một nhóm Group By, KH-01)', () => {
  it('ánh xạ trường nhóm sang bộ lọc của list_parents', () => {
    expect(parentGroupFilter('status', 'DANG_HOC')).toEqual({ status: ['DANG_HOC'] });
    expect(parentGroupFilter('branch', 'b1')).toEqual({ branch_id: 'b1' });
  });
  it('khoá rỗng hoặc trường lạ không lọc thêm', () => {
    expect(parentGroupFilter('status', '')).toEqual({});
    expect(parentGroupFilter('khac', 'x')).toEqual({});
  });
});

describe('newTicketForParentPath (nút Tạo ticket ở hồ sơ phụ huynh, KH-02)', () => {
  it('đưa sang màn tạo ticket kèm id và mã phụ huynh để điền sẵn', () => {
    expect(newTicketForParentPath('p-1', 'PH000123')).toBe(
      '/crm/ticket/moi?phu-huynh=p-1&ma=PH000123',
    );
  });
});

describe('Bộ lọc «Đang học tại» của KH-01 (migration 603)', () => {
  it('điều kiện «Đang học tại» thành khoá studying_branch_id gửi list_parents', () => {
    const state: ListState = {
      ...empty,
      conditions: [{ id: 'c1', field: 'studying', op: 'eq', value: 'cs1-id' }],
    };
    expect(buildParentFilters(state)).toEqual({ studying_branch_id: 'cs1-id' });
  });
  it('kết hợp với cơ sở tiếp nhận: hai khoá độc lập', () => {
    const state: ListState = {
      ...empty,
      conditions: [
        { id: 'c1', field: 'branch', op: 'eq', value: 'cs5-id' },
        { id: 'c2', field: 'studying', op: 'eq', value: 'cs1-id' },
      ],
    };
    expect(buildParentFilters(state)).toEqual({
      branch_id: 'cs5-id',
      studying_branch_id: 'cs1-id',
    });
  });
});

describe('KH-01 lọc Còn nợ, Thu thừa, Lần liên hệ cuối (soi UX Khách hàng dòng 3, mig 996)', () => {
  it('Số dư Còn nợ gửi balance_sign NO', () => {
    const state: ListState = {
      ...empty,
      conditions: [{ id: 'c1', field: 'balance', op: 'eq', value: 'NO' }],
    };
    expect(buildParentFilters(state)).toEqual({ balance_sign: 'NO' });
  });
  it('Lần liên hệ cuối đến ngày X gửi mốc ngày X+1 (qua tháng, qua năm)', () => {
    const state: ListState = {
      ...empty,
      conditions: [{ id: 'c1', field: 'last_contact', op: 'to', value: '2026-12-31' }],
    };
    expect(buildParentFilters(state)).toEqual({ last_contact_before: '2027-01-01' });
    expect(nextDay('2026-02-28')).toBe('2026-03-01');
    expect(nextDay('sai')).toBeNull();
  });
  it('bộ lọc Số dư chỉ có khi xem được Phiếu thu', () => {
    const keys = (c: ReturnType<typeof buildParentConfig>) => c.filterFields.map((f) => f.key);
    expect(keys(buildParentConfig([], false))).not.toContain('balance');
    expect(keys(buildParentConfig([], true))).toContain('balance');
    expect(keys(buildParentConfig([], false))).toContain('last_contact');
  });
});
