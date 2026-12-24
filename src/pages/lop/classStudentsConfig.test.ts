// LOP-09 Học sinh của lớp (Soi UX Đào tạo dòng 25): Giờ còn và Hết giờ dự kiến hiện sẵn, không phải bật ở nút Cột.
import { describe, expect, it } from 'vitest';
import { defaultColumnKeys } from '../../list/state';
import { buildClassStudentsConfig } from './classStudentsConfig';

describe('Học sinh của lớp: cột mặc định', () => {
  it('có Giờ còn và Hết giờ dự kiến trong cột hiện sẵn', () => {
    const config = buildClassStudentsConfig({
      modes: [],
      modeName: () => '',
      statusName: () => undefined,
    });
    const keys = defaultColumnKeys(config);
    expect(keys).toContain('hours');
    expect(keys).toContain('expected_end');
    expect(keys).toHaveLength(config.columns.length);
  });
});
