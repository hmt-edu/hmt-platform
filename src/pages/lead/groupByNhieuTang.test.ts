// Việc 6.3: danh sách lồng nhiều tầng. Số đếm từng tầng lấy từ cây của máy chủ (mig 890), không cộng ở giao diện.
import { describe, expect, it } from 'vitest';
import { groupDateSpan, leadGroupFilter, mergeLeadFilters } from './leadFilters';
import { buildLeadGroupTree, collectGroupRows } from './leadGroups';
import type { GroupCounts } from './leadTypes';

const counts: GroupCounts = {
  total: 10,
  groups: [],
  tree: [
    {
      key: 'C1',
      label: 'Data mới',
      count: 7,
      children: [
        {
          key: 'u1',
          label: 'An',
          count: 4,
          children: [
            { key: 'HN', label: 'HN', count: 3, children: [] },
            { key: 'HCM', label: 'HCM', count: 1, children: [] },
          ],
        },
        {
          key: 'u2',
          label: 'Bình',
          count: 3,
          children: [{ key: 'HN', label: 'HN', count: 3, children: [] }],
        },
      ],
    },
    {
      key: 'C2',
      label: 'Đã liên hệ',
      count: 3,
      children: [
        {
          key: 'u1',
          label: 'An',
          count: 3,
          children: [{ key: 'HN', label: 'HN', count: 3, children: [] }],
        },
      ],
    },
  ],
};

describe('buildLeadGroupTree: cây ba tầng từ máy chủ', () => {
  const filterOf = leadGroupFilter();
  const { tree, specs } = buildLeadGroupTree<{ id: string }>(
    counts,
    ['stage', 'owner', 'branch'],
    {},
    () => undefined,
    filterOf,
  );
  it('giữ đúng ba tầng và số đếm của máy chủ (tầng trên không tự cộng)', () => {
    expect(tree.map((g) => [g.label, g.count])).toEqual([
      ['C1 Data mới', 7],
      ['C2 Đã liên hệ', 3],
    ]);
    const c1 = tree[0];
    expect(c1?.children.map((g) => g.count)).toEqual([4, 3]);
    expect(c1?.children[0]?.children.map((g) => g.count)).toEqual([3, 1]);
  });
  it('số từng tầng khớp tổng', () => {
    const sum = (n: number[]) => n.reduce((a, b) => a + b, 0);
    expect(sum(tree.map((g) => g.count))).toBe(counts.total);
    for (const g of tree) {
      expect(sum(g.children.map((c) => c.count))).toBe(g.count);
      for (const c of g.children) expect(sum(c.children.map((l) => l.count))).toBe(c.count);
    }
  });
  it('nhóm lá mang bộ lọc của cả đường nhóm', () => {
    expect(specs.get('g:stage=C1/owner=u1/branch=HCM')?.filters).toEqual({
      stage: ['C1'],
      owner_id: 'u1',
      branch_id: 'HCM',
    });
    expect(specs.size).toBe(4);
  });
  it('nút trên không mở dòng, chỉ nhóm lá mới có bộ lọc', () => {
    expect(specs.has('g:stage=C1')).toBe(false);
    expect(specs.has('g:stage=C1/owner=u1')).toBe(false);
  });
});

describe('nhóm chưa có bộ lọc ở máy chủ', () => {
  it('trường lạ chưa có bộ lọc hiện số đếm và câu giải thích, không mở dòng', () => {
    const one: GroupCounts = {
      total: 2,
      groups: [],
      tree: [{ key: '2012', label: '2012', count: 2, children: [] }],
    };
    const { tree, specs } = buildLeadGroupTree<{ id: string }>(
      one,
      ['truong_la'],
      {},
      () => undefined,
      leadGroupFilter(),
    );
    expect(tree[0]?.hint).toBeTruthy();
    expect(specs.size).toBe(0);
  });
  it('«Chưa có» của trường có thể trống gửi qua empty_fields (mig 891); trường luôn có giá trị thì không lọc thêm', () => {
    const f = leadGroupFilter();
    expect(f('substage', '')).toEqual({ empty_fields: ['substage'] });
    expect(f('school', '')).toEqual({ empty_fields: ['school'] });
    expect(f('stage', '')).toEqual({});
    expect(f('next_appointment_at', '')).toEqual({ no_appointment: true });
  });
});

describe('bộ lọc mig 891 cho các trường còn lại', () => {
  const f = leadGroupFilter();
  it('người hỗ trợ, trạng thái bản ghi, trường học, nhu cầu, năm sinh', () => {
    expect(f('supporter', 'u9')).toEqual({ supporter_id: 'u9' });
    expect(f('record_status', 'DA_GOP')).toEqual({ record_status: ['DA_GOP'] });
    expect(f('school', 'Trường A')).toEqual({ school: 'Trường A' });
    expect(f('need', 'Toán')).toEqual({ need: 'Toán' });
    expect(f('student_birth_year', '2011')).toEqual({ student_birth_year: 2011 });
    expect(f('student_birth_year', 'abc')).toBeNull();
  });
  it('hai tầng đều «Chưa có» thì empty_fields cộng dồn, không ghi đè nhau', () => {
    const counts: GroupCounts = {
      total: 1,
      groups: [],
      tree: [
        {
          key: '',
          label: 'Chưa có',
          count: 1,
          children: [{ key: '', label: 'Chưa có', count: 1, children: [] }],
        },
      ],
    };
    const { specs } = buildLeadGroupTree<{ id: string }>(
      counts,
      ['school', 'need'],
      {},
      () => undefined,
      f,
    );
    expect(specs.get('g:school=/need=')?.filters).toEqual({ empty_fields: ['school', 'need'] });
  });
});

describe('nhóm theo ngày', () => {
  it('tháng, tuần, ngày thành khoảng giờ Việt Nam, đến mốc loại trừ', () => {
    expect(groupDateSpan('2026-12', 'thang')).toEqual({
      from: '2026-11-30T17:00:00.000Z',
      to: '2026-12-31T17:00:00.000Z',
    });
    expect(groupDateSpan('2026-12-14', 'tuan')).toEqual({
      from: '2026-12-13T17:00:00.000Z',
      to: '2026-12-20T17:00:00.000Z',
    });
    expect(groupDateSpan('2026-12-17', 'ngay')).toEqual({
      from: '2026-12-16T17:00:00.000Z',
      to: '2026-12-17T17:00:00.000Z',
    });
    expect(groupDateSpan('2026-12', 'ngay')).toBeNull();
  });
  it('tháng 12 sang tháng 1 năm sau', () => {
    expect(groupDateSpan('2026-12', 'thang')?.to).toBe('2026-12-31T17:00:00.000Z');
    expect(groupDateSpan('2026-01', 'thang')?.from).toBe('2025-12-31T17:00:00.000Z');
  });
  it('mức gom đổi thì bộ lọc nhóm đổi theo', () => {
    expect(leadGroupFilter({ created_at: 'ngay' })('created_at', '2026-12-17')).toEqual({
      created_from: '2026-12-16T17:00:00.000Z',
      created_to: '2026-12-17T17:00:00.000Z',
    });
    expect(leadGroupFilter()('next_appointment_at', '2026-12')).toMatchObject({
      next_from: '2026-11-30T17:00:00.000Z',
    });
  });
  it('nhóm ngày không nới rộng bộ lọc ngày đang chọn', () => {
    const merged = mergeLeadFilters(
      { created_from: '2026-12-10T00:00:00.000Z', created_to: '2026-12-20T00:00:00.000Z' },
      { created_from: '2026-11-30T17:00:00.000Z', created_to: '2026-12-31T17:00:00.000Z' },
    );
    expect(merged).toEqual({
      created_from: '2026-12-10T00:00:00.000Z',
      created_to: '2026-12-20T00:00:00.000Z',
    });
  });
});

describe('collectGroupRows', () => {
  it('lấy dòng ở mọi tầng theo thứ tự hiển thị', () => {
    const rows = collectGroupRows([
      {
        key: 'a',
        label: 'a',
        count: 2,
        rows: [],
        children: [
          { key: 'b', label: 'b', count: 1, rows: [1], children: [] },
          { key: 'c', label: 'c', count: 1, rows: [2], children: [] },
        ],
      },
      { key: 'd', label: 'd', count: 1, rows: [3], children: [] },
    ]);
    expect(rows).toEqual([1, 2, 3]);
  });
});
