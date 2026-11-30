import { describe, expect, it } from 'vitest';
import { visibleColumnKeys } from '../../list/state';
import { buildAttendanceConfig, COLUMN_KEYS } from './attendanceConfig';

describe('cấu hình màn Điểm danh', () => {
  const config = buildAttendanceConfig({
    statuses: [],
    reasons: [],
    canEdit: true,
    filters: { branches: [], classes: [], teachers: [], owners: [] },
  });
  it('hiện đủ cột, đúng thứ tự canvas', () => {
    expect(config.columns.map((c) => c.key)).toEqual(COLUMN_KEYS);
    expect(
      visibleColumnKeys(config, {
        search: '',
        quick: {},
        conditions: [],
        group: [],
        columns: COLUMN_KEYS,
        dateField: 'session_date',
        datePreset: 'today',
      }),
    ).toEqual(COLUMN_KEYS);
  });
});

describe('thanh công cụ đúng khuôn K03', () => {
  it('Ngày học ở ô ngày; Lớp, Giáo viên, Phụ trách ở Filters; Cơ sở chỉ khi xem nhiều cơ sở', () => {
    const one = buildAttendanceConfig({
      statuses: [],
      reasons: [],
      canEdit: true,
      filters: { branches: [{ value: 'b1', label: 'CS1' }], classes: [], teachers: [], owners: [] },
    });
    expect(one.dateFields.map((f) => f.key)).toEqual(['session_date']);
    expect(one.filterFields.map((f) => f.key)).toEqual(['class', 'teacher', 'cskh']);
    const many = buildAttendanceConfig({
      statuses: [],
      reasons: [],
      canEdit: true,
      filters: {
        branches: [
          { value: 'b1', label: 'CS1' },
          { value: 'b2', label: 'CS2' },
        ],
        classes: [],
        teachers: [],
        owners: [],
      },
    });
    expect(many.filterFields.map((f) => f.key)).toEqual(['branch', 'class', 'teacher', 'cskh']);
  });
});
