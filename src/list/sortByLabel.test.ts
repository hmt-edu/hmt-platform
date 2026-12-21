import { describe, expect, it } from 'vitest';
import { sortByLabel } from './state';

describe('Filters, Group By: trường sắp theo bảng chữ cái tiếng Việt (việc 11.1)', () => {
  it('sắp tiếng Việt có dấu, nhãn tiếng Anh xếp lẫn theo chữ cái đầu, không phân biệt hoa thường', () => {
    const fields = [
      { key: 'stage', label: 'Stage' },
      { key: 'owner', label: 'Sale phụ trách' },
      { key: 'branch', label: 'Cơ sở' },
      { key: 'campaign', label: 'Campaign' },
      { key: 'year', label: 'Năm sinh' },
      { key: 'mode', label: 'hình thức học' },
      { key: 'school', label: 'Đang học tại' },
      { key: 'source', label: 'Source' },
    ];
    expect(sortByLabel(fields).map((f) => f.label)).toEqual([
      'Campaign',
      'Cơ sở',
      'Đang học tại',
      'hình thức học',
      'Năm sinh',
      'Sale phụ trách',
      'Source',
      'Stage',
    ]);
  });

  it('không đổi mảng cấu hình gốc', () => {
    const fields = [{ label: 'B' }, { label: 'A' }];
    sortByLabel(fields);
    expect(fields.map((f) => f.label)).toEqual(['B', 'A']);
  });
});
