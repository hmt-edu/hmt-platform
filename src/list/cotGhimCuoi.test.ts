// Soi UX Cấu hình dòng 2 (Chat 22:07 23/12): cột thao tác khoá nhưng đứng cuối (pinEnd), không bị dồn lên đầu như cột khoá thường.
import { describe, expect, it } from 'vitest';
import { lockedColumnKeys, visibleColumnKeys } from './state';
import type { ListConfig, ListState } from './types';

type Row = { id: string };
const col = (key: string, extra: Partial<ListConfig<Row>['columns'][number]> = {}) => ({
  key,
  label: key,
  render: () => null,
  ...extra,
});
const config: ListConfig<Row> = {
  screenCode: 'TEST',
  title: 'Thử',
  searchPlaceholder: '',
  columns: [
    col('code', { locked: true }),
    col('name'),
    col('status'),
    col('note', { defaultVisible: false }),
    col('actions', { locked: true, pinEnd: true }),
  ],
  quickGroups: [],
  filterFields: [],
  groupFields: [],
  dateFields: [],
  views: ['list'],
};
const empty: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: '',
  datePreset: '',
};

describe('cột khoá đứng cuối (pinEnd)', () => {
  it('mặc định: cột khoá thường đầu, cột pinEnd cuối', () => {
    expect(visibleColumnKeys(config, empty)).toEqual(['code', 'name', 'status', 'actions']);
  });
  it('người dùng bật thêm cột hay sắp lại: cột pinEnd vẫn cuối, vẫn hiện', () => {
    const state = { ...empty, columns: ['actions', 'status', 'note'] };
    expect(visibleColumnKeys(config, state)).toEqual(['code', 'status', 'note', 'actions']);
  });
  it('tách cột khoá đầu và cuối theo thứ tự khai báo', () => {
    expect(lockedColumnKeys(config)).toEqual({ start: ['code'], end: ['actions'] });
  });
});
