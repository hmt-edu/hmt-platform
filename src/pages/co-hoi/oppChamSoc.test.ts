// Lọc nhanh «Chăm sóc» ba lựa chọn (đợt 7 việc 4, anh Trường chốt 08:57 19/12/2026).
import { describe, expect, it } from 'vitest';
import { buildLeadFilters, leadGroupFilter } from '../lead/leadFilters';
import {
  EMPTY_OPP_STATE,
  INITIAL_OPP_STATE,
  careEmptyHint,
  careFilter,
  withCare,
} from './oppConfig';

const pick = (care: string) => ({ ...EMPTY_OPP_STATE, quick: { care: [care] } });

describe('Lọc nhanh Chăm sóc', () => {
  it('mở màn mặc định Đang chăm sóc', () => {
    expect(careFilter(INITIAL_OPP_STATE)).toEqual({ care_status: ['active'] });
  });
  it('Dừng chăm sóc gửi lost; Tất cả không gửi khoá', () => {
    expect(careFilter(pick('lost'))).toEqual({ care_status: ['lost'] });
    expect(careFilter(pick('all'))).toEqual({});
  });
  it('bỏ chip hoặc áp Favorites cũ chưa có khoá Chăm sóc thì về Đang chăm sóc; mở từ Lead thì về Tất cả', () => {
    const old = { ...EMPTY_OPP_STATE, quick: { appt: ['today'] } };
    expect(withCare(old, 'active').quick).toEqual({ care: ['active'], appt: ['today'] });
    expect(withCare(old, 'all').quick).toEqual({ care: ['all'], appt: ['today'] });
    expect(withCare(pick('lost'), 'active')).toEqual(pick('lost'));
  });
  it('tìm ra 0 dòng: gợi ý chọn Tất cả, trừ khi đã chọn Tất cả', () => {
    const hint = 'Không thấy? Thử chọn Tất cả ở bộ lọc Chăm sóc.';
    expect(careEmptyHint(INITIAL_OPP_STATE)).toBe(hint);
    expect(careEmptyHint(pick('lost'))).toBe(hint);
    expect(careEmptyHint(pick('all'))).toBeUndefined();
  });
  it('lọc nâng cao theo loại cơ hội, nhóm lý do, lý do dừng', () => {
    const cond = (field: string, value: string[]) => ({
      id: field,
      field,
      op: 'in' as const,
      value,
    });
    const conditions = [
      cond('opportunity_kind', ['RENEW']),
      cond('stop_reason_group', ['HOC_PHI']),
      cond('stop_reason', ['KHONG_PHU_HOP_HOC_PHI']),
    ];
    expect(buildLeadFilters({ ...EMPTY_OPP_STATE, conditions })).toEqual({
      opportunity_kind: ['RENEW'],
      stop_reason_group: ['HOC_PHI'],
      stop_reason: ['KHONG_PHU_HOP_HOC_PHI'],
    });
  });
  it('mở dòng của nhóm Chăm sóc, lý do dừng (kể cả nhóm «Chưa có»)', () => {
    const f = leadGroupFilter();
    expect(f('care_status', 'lost')).toEqual({ care_status: ['lost'] });
    expect(f('stop_reason', 'KHONG_NHU_CAU')).toEqual({ stop_reason: ['KHONG_NHU_CAU'] });
    expect(f('stop_reason_group', '')).toEqual({ empty_fields: ['stop_reason_group'] });
  });
});
