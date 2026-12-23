// Kiểm staging 23/12 (Soi UX TS dòng 2): ở bộ cột mặc định, «Facebook Ads» trong cột Channel gãy hai dòng.
import { render } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { buildLeadConfig } from './leadConfig';

describe('Danh sách lead: cột Channel', () => {
  it('tên kênh giữ một dòng (whitespace-nowrap)', () => {
    const catalogs = new Proxy(
      {},
      { get: (_t, k) => (k === 'name' ? () => 'Facebook Ads' : () => []) },
    ) as never;
    const access = new Proxy(
      {},
      { get: (_t, k) => (k === 'teachingBranches' || k === 'branches' ? [] : () => true) },
    ) as never;
    const col = buildLeadConfig(catalogs, access).columns.find((c) => c.key === 'source');
    const { container } = render(<>{col?.render({ source_code: 'FB_ADS' } as never)}</>);
    const span = container.querySelector('span');
    expect(span?.textContent).toBe('Facebook Ads');
    expect(span?.className).toContain('whitespace-nowrap');
  });

  it('cột Mã ghim trái khi bảng cuộn ngang (Soi UX TS dòng 2, phần còn lại)', () => {
    const catalogs = new Proxy(
      {},
      { get: (_t, k) => (k === 'name' ? () => '' : () => []) },
    ) as never;
    const access = new Proxy(
      {},
      { get: (_t, k) => (k === 'teachingBranches' || k === 'branches' ? [] : () => true) },
    ) as never;
    const cols = buildLeadConfig(catalogs, access).columns;
    expect(cols[0]?.key).toBe('code');
    expect(cols[0]?.pinned).toBe(true);
  });
});
