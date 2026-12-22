import { describe, expect, it } from 'vitest';
import type { ListState } from '../../list/types';
import { buildBalanceFilters } from './balanceFilters';

const base: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: '',
  datePreset: '',
};

describe('buildBalanceFilters', () => {
  it('trạng thái trống cho bộ lọc trống', () => {
    expect(buildBalanceFilters(base)).toEqual({});
  });
  it('tìm kiếm cắt khoảng trắng', () => {
    expect(buildBalanceFilters({ ...base, search: ' PH0001 ' })).toEqual({ q: 'PH0001' });
  });
  it('lọc nhanh Khách còn nợ / Thu thừa (KT-04, mig 987)', () => {
    expect(buildBalanceFilters({ ...base, quick: { balance: ['NO'] } })).toEqual({ sign: 'NO' });
    expect(buildBalanceFilters({ ...base, quick: { balance: ['THUA'] } })).toEqual({
      sign: 'THUA',
    });
    expect(buildBalanceFilters({ ...base, quick: { balance: ['NO', 'THUA'] } })).toEqual({});
  });
  it('giá trị cũ «positive» đã nhớ hiểu là Thu thừa', () => {
    expect(buildBalanceFilters({ ...base, quick: { balance: ['positive'] } })).toEqual({
      sign: 'THUA',
    });
  });
  it('điều kiện cơ sở vào bộ lọc', () => {
    expect(
      buildBalanceFilters({
        ...base,
        conditions: [{ id: '1', field: 'branch', op: 'eq', value: 'b1' }],
      }),
    ).toEqual({ branch_id: 'b1' });
  });
});
