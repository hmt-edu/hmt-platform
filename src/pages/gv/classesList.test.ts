import { describe, expect, it } from 'vitest';
import type { ListState } from '../../list/types';
import {
  classGroupTree,
  classKanbanColumns,
  classListConfig,
  classListParams,
  type ClassListResult,
  type ClassListRow,
} from './classesList';
import { singleChoice } from './listChoice';
import { ticketListConfig } from './ticketList';

const state = (quick: ListState['quick'] = {}, group: string[] = []): ListState => ({
  search: '',
  quick,
  conditions: [],
  group,
  columns: [],
  dateField: '',
  datePreset: '',
});

const row = (class_id: string, group_key: string) => ({ class_id, group_key }) as ClassListRow;

describe('Lớp học theo khuôn chung', () => {
  it('lựa chọn mới thay lựa chọn cũ cùng nhóm, Group By chỉ một trường', () => {
    const next = singleChoice(
      state({ state: ['DANG_HOC'] }, ['STATE']),
      state({ state: ['DANG_HOC', 'DA_KET_THUC'] }, ['STATE', 'GRADE']),
    );
    expect(next.quick.state).toEqual(['DA_KET_THUC']);
    expect(next.group).toEqual(['GRADE']);
    const many = state({ status: ['MOI', 'DA_GIAO'] });
    expect(singleChoice(state({ status: ['MOI'] }), many, ['status']).quick.status).toEqual([
      'MOI',
      'DA_GIAO',
    ]);
  });

  it('Lớp của tôi và Hỗ trợ khai một cấp Group By, khớp một trường máy chủ nhận', () => {
    expect(classListConfig([], [], []).maxGroupLevels).toBe(1);
    const options = { priorities: [], categoryGroups: [], classes: [] };
    expect(ticketListConfig([], options).maxGroupLevels).toBe(1);
  });

  it('đổi trạng thái khuôn thành tham số máy chủ; Kanban mặc định chia theo trạng thái', () => {
    expect(classListParams(state(), '  ', false)).toEqual({
      p_include_ended: false,
      p_search: null,
      p_subject_code: null,
      p_grade_code: null,
      p_state: null,
      p_group_by: null,
    });
    expect(classListParams(state({ ended: ['tat_ca'], grade: ['K08'] }), ' k08 ', true)).toEqual({
      p_include_ended: true,
      p_search: 'k08',
      p_subject_code: null,
      p_grade_code: 'K08',
      p_state: null,
      p_group_by: 'STATE',
    });
  });

  it('nhóm và cột giữ số đếm của máy chủ; cột trạng thái theo thứ tự cố định', () => {
    const result: ClassListResult = {
      total: 12,
      rows: [row('a', 'CHUA_KHAI_GIANG'), row('b', 'DANG_HOC')],
      groups: [
        { key: 'CHUA_KHAI_GIANG', count: 2 },
        { key: 'DANG_HOC', count: 10 },
      ],
    };
    expect(classGroupTree('STATE', result).map((g) => [g.label, g.count, g.rows.length])).toEqual([
      ['Chưa khai giảng', 2, 1],
      ['Đang học', 10, 1],
    ]);
    expect(classKanbanColumns('STATE', result).map((c) => [c.code, c.total])).toEqual([
      ['DANG_HOC', 10],
      ['CHUA_KHAI_GIANG', 2],
    ]);
  });
});
