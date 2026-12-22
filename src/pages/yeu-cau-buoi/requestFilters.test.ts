import { describe, expect, it } from 'vitest';
import {
  EMPTY_REQUEST_STATE,
  buildRequestFilters,
  labelRequestGroups,
  requestGroupFilter,
  requestSortParam,
} from './requestFilters';

describe('YC-01 bộ lọc Yêu cầu buổi (mig 994)', () => {
  it('mặc định chỉ Chờ duyệt, như nút cũ', () => {
    expect(buildRequestFilters(EMPTY_REQUEST_STATE)).toEqual({ status: ['CHO_DUYET'] });
  });
  it('tìm, loại một lựa chọn, cơ sở, ngày buổi', () => {
    const f = buildRequestFilters({
      ...EMPTY_REQUEST_STATE,
      search: '  YB-CS9 ',
      quick: { kind: ['HOC_BU'], status: [] },
      conditions: [
        { id: '1', field: 'branch', op: 'eq', value: 'b1' },
        { id: '2', field: 'session_date', op: 'from', value: '2026-12-01' },
        { id: '3', field: 'session_date', op: 'to', value: '2026-12-31' },
      ],
    });
    expect(f).toEqual({
      q: 'YB-CS9',
      kind: 'HOC_BU',
      branch_id: 'b1',
      date_from: '2026-12-01',
      date_to: '2026-12-31',
    });
  });
  it('bỏ giá trị lạ', () => {
    expect(
      buildRequestFilters({ ...EMPTY_REQUEST_STATE, quick: { status: ['LA'], kind: ['X'] } }),
    ).toEqual({});
  });
  it('sắp xếp theo Ngày giờ và Mã', () => {
    expect(requestSortParam({ key: 'when', direction: 'asc' })).toBe('session_date_asc');
    expect(requestSortParam({ key: 'when', direction: 'desc' })).toBe('session_date_desc');
    expect(requestSortParam({ key: 'code', direction: 'asc' })).toBe('code_asc');
    expect(requestSortParam(null)).toBeUndefined();
  });
  it('bộ lọc của một nhóm', () => {
    expect(requestGroupFilter('status', 'NHAP')).toEqual({ status: ['NHAP'] });
    expect(requestGroupFilter('class', 'c1')).toEqual({ class_id: 'c1' });
  });
  it('nhãn Loại, Tình trạng gắn ở giao diện; Cơ sở lấy từ máy chủ', () => {
    const out = labelRequestGroups(
      {
        total: 2,
        groups: [{ k1: 'CUNG_CO', l1: null, k2: 'b1', l2: 'CS9 Thử nghiệm', count: 2 }] as never,
      },
      ['kind', 'branch'],
    );
    expect(out.groups[0]).toMatchObject({ l1: 'Củng cố', l2: 'CS9 Thử nghiệm' });
  });
});
