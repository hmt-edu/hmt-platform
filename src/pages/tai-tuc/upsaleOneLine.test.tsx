// Soi UX CSKH dòng 49 (TT-01, khung ~1512): Học sinh, Phụ huynh, Lớp, Phụ trách một dòng «…» (rê thấy đủ), dòng không cao gấp đôi.
import { render } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it } from 'vitest';
import { buildUpsaleConfig } from './upsaleConfig';
import type { UpsaleRow } from './upsaleTypes';

const catalogs = {
  name: () => undefined,
  filterOptions: () => [],
  options: () => [],
} as unknown as Parameters<typeof buildUpsaleConfig>[0];
const access = { can: () => true } as unknown as Parameters<typeof buildUpsaleConfig>[1];

const row: UpsaleRow = {
  id: 'r1',
  code: 'TT-CS9-0001',
  branch_code: 'CS9',
  student_id: 's1',
  student_name: 'Em Trần Kịch Bản Bình Dài Tên (giả)',
  class_id: 'c1',
  class_code: 'CS9-2627-TOAN-K09-CB-A-002',
  enrollment_count: 1,
  hours_left: 3,
  expected_end_date: '2026-12-30',
  campaign_label: null,
  stage_code: 'L2',
  substage_code: null,
  owner_id: null,
  owner_name: 'CSKH 1 CS9 (giả)',
  risk_flag: true,
  origin_code: 'HE_THONG',
  created_at: '2026-12-01T00:00:00Z',
  parent_name: 'Phụ huynh Kịch Bản Rất Dài (giả)',
};

describe('TT-01: ô tên một dòng', () => {
  const cols = buildUpsaleConfig(catalogs, access, () => undefined).columns;
  it.each([
    ['student', row.student_name],
    ['parent', row.parent_name ?? ''],
    ['class', row.class_code],
    ['owner', row.owner_name ?? ''],
  ])('cột %s cắt «…» và có chữ đủ khi rê', (key, text) => {
    const col = cols.find((c) => c.key === key);
    const { container } = render(<MemoryRouter>{col?.render?.(row)}</MemoryRouter>);
    const el = container.querySelector(`[title="${text}"]`);
    expect(el?.className).toContain('truncate');
  });
  it('nhãn Rủi ro vắng vẫn hiện cạnh tên', () => {
    const col = cols.find((c) => c.key === 'student');
    const { getByText } = render(<MemoryRouter>{col?.render?.(row)}</MemoryRouter>);
    expect(getByText('Rủi ro vắng')).toBeTruthy();
  });
  it('Môn một dòng, nhãn Giai đoạn dài cắt «…» rê thấy đủ (Code E 16:53)', () => {
    const cat = {
      ...catalogs,
      name: (kind: string) =>
        kind === 'SUBJECT'
          ? 'Tiếng Anh'
          : kind === 'UPSALE_STAGE'
            ? 'Hoàn thành tái tục'
            : undefined,
    } as unknown as Parameters<typeof buildUpsaleConfig>[0];
    const c2 = buildUpsaleConfig(cat, access, () => undefined).columns;
    const r2 = { ...row, subject_code: 'TIENG_ANH', stage_code: 'L8' } as UpsaleRow;
    const mon = render(
      <MemoryRouter>{c2.find((c) => c.key === 'subject')?.render?.(r2)}</MemoryRouter>,
    );
    expect(mon.getByText('Tiếng Anh').className).toContain('whitespace-nowrap');
    const st = render(
      <MemoryRouter>{c2.find((c) => c.key === 'stage')?.render?.(r2)}</MemoryRouter>,
    );
    expect(st.container.querySelector('[title="L8 Hoàn thành tái tục"]')?.className).toContain(
      'truncate',
    );
  });
});
