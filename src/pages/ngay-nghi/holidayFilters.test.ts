// Ngày nghỉ lễ khuôn K03 (mig 1062): trạng thái màn thành bộ lọc gửi list_holidays; dòng máy chủ thành nhóm của màn.
import { describe, expect, it } from 'vitest';
import { EMPTY_HOLIDAY_STATE, buildHolidayFilters, holidaySortParam } from './holidayFilters';
import { groupOfRow } from './holidayLogic';

describe('Ngày nghỉ lễ: bộ lọc danh sách', () => {
  it('tìm, lọc nhanh Tình trạng, Áp dụng cho, khoảng ngày', () => {
    expect(
      buildHolidayFilters({
        ...EMPTY_HOLIDAY_STATE,
        search: ' Tết ',
        quick: { status: ['NGUNG', 'lạ'] },
        conditions: [
          { id: '1', field: 'scope', op: 'eq', value: 'ALL' },
          { id: '2', field: 'date', op: 'from', value: '2027-01-01' },
          { id: '3', field: 'date', op: 'to', value: '2027-12-31' },
        ],
      }),
    ).toEqual({ q: 'Tết', status: ['NGUNG'], scope: 'ALL', from: '2027-01-01', to: '2027-12-31' });
  });
  it('không lọc gì thì gửi bộ lọc rỗng', () => {
    expect(buildHolidayFilters(EMPTY_HOLIDAY_STATE)).toEqual({});
  });
  it('sắp theo cột Ngày nghỉ, Tên; mặc định để máy chủ quyết', () => {
    expect(holidaySortParam({ key: 'date', direction: 'desc' })).toBe('date_desc');
    expect(holidaySortParam({ key: 'name', direction: 'asc' })).toBe('name_asc');
    expect(holidaySortParam(null)).toBeNull();
  });
});

describe('Ngày nghỉ lễ: dòng máy chủ thành nhóm', () => {
  it('dòng lẻ dựng lại bản ghi một ngày để Sửa', () => {
    const g = groupOfRow({
      key: 'h1',
      batch_id: null,
      single_id: 'h1',
      from: '2027-01-01',
      to: '2027-01-01',
      name: 'Tết Dương lịch',
      branch_ids: ['cs1'],
      is_active: true,
      days: 1,
    });
    expect(g.single).toEqual({
      id: 'h1',
      holiday_date: '2027-01-01',
      name: 'Tết Dương lịch',
      branch_id: 'cs1',
      is_active: true,
      batch_id: null,
    });
  });
  it('lần thêm nhiều ngày không có bản ghi lẻ, giữ batch_id', () => {
    const g = groupOfRow({
      key: 'b1',
      batch_id: 'b1',
      single_id: null,
      from: '2027-02-06',
      to: '2027-02-12',
      name: 'Tết Nguyên đán',
      branch_ids: [],
      is_active: true,
      days: 7,
    });
    expect(g.single).toBeNull();
    expect(g.batchId).toBe('b1');
    expect(g.branchIds).toEqual([]);
  });
});
