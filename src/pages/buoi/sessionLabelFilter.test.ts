import { describe, expect, it } from 'vitest';
import {
  EMPTY_SESSION_STATE,
  SESSION_LABEL_OPTIONS,
  buildSessionFilters,
  withPendingFilter,
} from './sessionLogic';

describe('BUOI-01 lọc theo nhãn', () => {
  it('gộp lọc nhanh và lọc nâng cao thành filters.labels, bỏ mã lạ', () => {
    const filters = buildSessionFilters(
      {
        ...EMPTY_SESSION_STATE,
        quick: { labels: ['QUA_HAN', 'LA'] },
        conditions: [{ id: '1', field: 'labels', op: 'in', value: ['TRE_HAN', 'QUA_HAN'] }],
      },
      [],
    );
    expect(filters.labels).toEqual(['QUA_HAN', 'TRE_HAN']);
  });
  it('không chọn nhãn thì không gửi khoá; vào «Chưa hoàn tất» thì bỏ tick nhãn', () => {
    expect(buildSessionFilters(EMPTY_SESSION_STATE, [])).not.toHaveProperty('labels');
    expect(
      withPendingFilter({ ...EMPTY_SESSION_STATE, quick: { labels: ['QUA_HAN'] } }).quick.labels,
    ).toEqual([]);
  });
  it('B-30-07: nhãn hạn báo cáo lớp ghi «Chưa xuất báo cáo lớp», không còn chữ «gửi PH»; lọc được BTVN treo', () => {
    const label = (code: string) => SESSION_LABEL_OPTIONS.find((o) => o.value === code)?.label;
    expect(label('CHUA_GUI_PH')).toBe('Chưa xuất báo cáo lớp');
    expect(SESSION_LABEL_OPTIONS.some((o) => /gửi PH/i.test(o.label))).toBe(false);
    expect(
      buildSessionFilters({ ...EMPTY_SESSION_STATE, quick: { labels: ['BTVN_TREO'] } }, []).labels,
    ).toEqual(['BTVN_TREO']);
  });

  it('KHO 4.3: lọc «Cần xếp giáo viên» gửi mã CAN_XEP_GV', () => {
    const filters = buildSessionFilters(
      { ...EMPTY_SESSION_STATE, quick: { labels: ['CAN_XEP_GV'] } },
      [],
    );
    expect(filters.labels).toEqual(['CAN_XEP_GV']);
    expect(SESSION_LABEL_OPTIONS.find((o) => o.value === 'CAN_XEP_GV')?.label).toBe(
      'Cần xếp giáo viên',
    );
  });
});
