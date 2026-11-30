import { describe, expect, it } from 'vitest';
import type { ListState } from '../../list/types';
import { ticketGroupLabel, ticketListParams } from './ticketList';

const empty: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: 'created_at',
  datePreset: '',
};

describe('Hỗ trợ theo khuôn chung', () => {
  it('không lọc gì thì mọi tham số trống', () => {
    expect(
      Object.values(ticketListParams(empty, ' ', null, false, new Date())).every((v) => v === null),
    ).toBe(true);
  });

  it('trạng thái gửi cả mảng; ngày tạo theo giờ Việt Nam; Kanban không gửi trường nhóm', () => {
    const state = {
      ...empty,
      quick: { status: ['MOI', 'DA_GIAO'], priority: ['KHAN'] },
      group: ['CLASS'],
      datePreset: 'today',
    };
    const today = new Date('2026-11-30T18:30:00Z'); // 01:30 ngày 01/12 giờ Việt Nam
    expect(ticketListParams(state, 'máy', 'DANG_MO', true, today)).toMatchObject({
      p_filter: 'DANG_MO',
      p_search: 'máy',
      p_status_codes: ['MOI', 'DA_GIAO'],
      p_priority_code: 'KHAN',
      p_from: '2026-12-01',
      p_to: '2026-12-01',
      p_group_by: null,
    });
    expect(ticketListParams(state, '', null, false, today).p_group_by).toBe('CLASS');
  });

  it('tên nhóm trạng thái do giao diện đặt, nhóm khác lấy tên máy chủ', () => {
    expect(ticketGroupLabel('STATUS', { key: 'MOI', name: null, count: 1 })).toBe('Mới');
    expect(ticketGroupLabel('CLASS', { key: 'x', name: 'LOP-GIA', count: 1 })).toBe('LOP-GIA');
  });
});
