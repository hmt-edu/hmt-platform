// Việc 6.2: bảng Group By nhiều cấp (Q-13, 17/12/2026): chọn tới số cấp tham số, bấm lại để bỏ, cấp sau dồn lên, ô mức gom ngày.
import { fireEvent, render, screen, within } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { leadOppGroupFields } from '../pages/lead/leadGroupFields';
import { GroupPanel } from './Panels';
import {
  groupDateLevelOf,
  groupDateLevelsParam,
  removeChip,
  setGroupDateLevel,
  toggleGroupKey,
  clearFilters,
} from './state';
import type { ListConfig, ListState } from './types';

const BLANK: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: 'created',
  datePreset: '',
};

function configOf(maxGroupLevels: number | undefined): ListConfig<never> {
  return {
    screenCode: 'TEST',
    title: 'Thử',
    searchPlaceholder: '',
    columns: [],
    quickGroups: [],
    filterFields: [],
    groupFields: leadOppGroupFields(),
    dateFields: [],
    views: ['list'],
    maxGroupLevels,
  };
}

describe('toggleGroupKey: chọn, bỏ, dồn cấp', () => {
  it('thêm theo thứ tự bấm tới số cấp tối đa', () => {
    let g: string[] = [];
    for (const k of ['stage', 'owner', 'branch', 'need']) g = toggleGroupKey(g, k, 3);
    expect(g).toEqual(['stage', 'owner', 'branch']);
  });
  it('bấm lại để bỏ, cấp sau dồn lên', () => {
    expect(toggleGroupKey(['stage', 'owner', 'branch'], 'stage', 3)).toEqual(['owner', 'branch']);
  });
  it('đủ cấp rồi bỏ một trường thì chọn thêm được trường khác', () => {
    const after = toggleGroupKey(['stage', 'owner', 'branch'], 'owner', 3);
    expect(toggleGroupKey(after, 'need', 3)).toEqual(['stage', 'branch', 'need']);
  });
});

describe('mức gom trường ngày', () => {
  it('thiếu thì Tháng; chọn thì nhớ theo trường', () => {
    expect(groupDateLevelOf(BLANK, 'created_at')).toBe('thang');
    const next = setGroupDateLevel(BLANK, 'created_at', 'tuan');
    expect(groupDateLevelOf(next, 'created_at')).toBe('tuan');
    expect(groupDateLevelOf(next, 'next_appointment_at')).toBe('thang');
  });
  it('chỉ gửi mức của trường ngày đang nhóm', () => {
    const config = configOf(3);
    const state = setGroupDateLevel(
      { ...BLANK, group: ['stage', 'created_at', 'next_appointment_at'] },
      'created_at',
      'ngay',
    );
    expect(groupDateLevelsParam(config, state)).toEqual({
      created_at: 'ngay',
      next_appointment_at: 'thang',
    });
    expect(groupDateLevelsParam(config, { ...BLANK, group: ['stage'] })).toEqual({});
  });
  it('bỏ nhóm thì xoá mức đã chọn', () => {
    const state = setGroupDateLevel({ ...BLANK, group: ['created_at'] }, 'created_at', 'tuan');
    expect(removeChip(state, 'group').groupDateLevels).toBeUndefined();
    expect(clearFilters(state).groupDateLevels).toBeUndefined();
  });
});

describe('danh sách trường Lead và Cơ hội', () => {
  it('đủ 14 trường nhóm thẳng + 2 trường ngày, không có tên, SĐT, học sinh', () => {
    const fields = leadOppGroupFields();
    expect(fields).toHaveLength(16);
    expect(fields.filter((f) => f.dateLevel).map((f) => f.key)).toEqual([
      'created_at',
      'next_appointment_at',
    ]);
    const keys = fields.map((f) => f.key);
    for (const banned of ['parent_name', 'parent_phone', 'student_name'])
      expect(keys).not.toContain(banned);
  });
});

describe('GroupPanel', () => {
  function setup(state: ListState, max: number | undefined) {
    const onChange = vi.fn();
    render(<GroupPanel config={configOf(max)} state={state} onChange={onChange} />);
    return onChange;
  }
  it('nhãn Cấp 1, 2, 3 theo thứ tự bấm và câu nhắc lấy số cấp từ tham số', () => {
    setup({ ...BLANK, group: ['owner', 'stage', 'branch'] }, 3);
    expect(
      within(screen.getByRole('button', { name: /Sale phụ trách/ })).getByText('Cấp 1'),
    ).toBeTruthy();
    expect(within(screen.getByRole('button', { name: /^Stage/ })).getByText('Cấp 2')).toBeTruthy();
    expect(within(screen.getByRole('button', { name: /^Cơ sở/ })).getByText('Cấp 3')).toBeTruthy();
    expect(screen.getByText(/Chọn tối đa 3 cấp, theo thứ tự bấm/)).toBeTruthy();
  });
  it('tham số đổi thành 4 thì câu nhắc đổi theo, không viết cứng', () => {
    setup(BLANK, 4);
    expect(screen.getByText(/Chọn tối đa 4 cấp/)).toBeTruthy();
  });
  it('đủ cấp thì bấm trường chưa chọn không thêm', () => {
    const onChange = setup({ ...BLANK, group: ['stage', 'owner', 'branch'] }, 3);
    fireEvent.click(screen.getByRole('button', { name: /Nhu cầu/ }));
    expect(onChange).toHaveBeenCalledWith(
      expect.objectContaining({ group: ['stage', 'owner', 'branch'] }),
    );
  });
  it('trường ngày được chọn thì hiện ô mức gom mặc định Tháng; chưa chọn thì không hiện', () => {
    setup({ ...BLANK, group: ['created_at'] }, 3);
    const select = screen.getByRole('combobox', { name: /Mức gom của Ngày tạo/ });
    expect(select.textContent).toContain('Tháng');
    expect(screen.queryByRole('combobox', { name: /Mức gom của Lịch hẹn kế tiếp/ })).toBeNull();
  });
});
