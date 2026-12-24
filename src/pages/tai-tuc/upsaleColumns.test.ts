// Soi UX CSKH dòng 20: danh sách Tái tục mặc định hiện cột Giai đoạn, Liên hệ gần nhất, Xử lý (trước đây bị cắt ở 8 cột).
import { describe, expect, it } from 'vitest';
import { visibleColumnKeys } from '../../list/state';
import type { ListState } from '../../list/types';
import { buildUpsaleConfig } from './upsaleConfig';

const catalogs = {
  name: () => undefined,
  filterOptions: () => [],
  options: () => [],
} as unknown as Parameters<typeof buildUpsaleConfig>[0];
const access = { can: () => true } as unknown as Parameters<typeof buildUpsaleConfig>[1];
const empty: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: '',
  datePreset: '',
};

describe('cột mặc định Tái tục', () => {
  it('có Giai đoạn, Liên hệ gần nhất, Xử lý; cột ẩn mặc định vẫn ẩn', () => {
    const keys = visibleColumnKeys(
      buildUpsaleConfig(catalogs, access, () => undefined),
      empty,
    );
    expect(keys).toEqual(expect.arrayContaining(['stage', 'last-contact', 'actions']));
    expect(keys).not.toContain('substage');
    expect(keys).not.toContain('campaign');
  });
  it('cột Xử lý ghim phải khi bảng cuộn ngang (Soi UX CSKH dòng 49)', () => {
    const cols = buildUpsaleConfig(catalogs, access, () => undefined).columns;
    expect(cols.filter((c) => c.pinnedEnd === true).map((c) => c.key)).toEqual(['actions']);
  });
});
