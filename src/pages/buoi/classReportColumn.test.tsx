import { describe, expect, it } from 'vitest';
import type { LeadCatalogs } from '../lead/useCatalogs';
import type { AccessView } from '../../nav/access';
import { buildSessionConfig } from './sessionConfig';
import type { SessionRow } from './sessionTypes';

const catalogs = { filterOptions: () => [] } as unknown as LeadCatalogs;
const access = { seesAllBranches: false, teachingBranches: [] } as unknown as AccessView;
const column = buildSessionConfig(catalogs, access).columns.find((c) => c.key === 'class_report');
const cell = (progress: SessionRow['progress']) => column?.render({ progress } as SessionRow);

describe('BUOI-01 cột «Báo cáo lớp»', () => {
  it('theo cờ buổi: có giờ xuất là Đã xuất, null là Chưa xuất', () => {
    expect(cell({ class_report_exported_at: '2026-11-30T01:00:00Z' })).toBe('Đã xuất');
    expect(cell({ class_report_exported_at: null })).toBe('Chưa xuất');
  });
  it('máy chủ chưa trả cờ, hoặc buổi chưa có tiến độ, thì không báo Chưa xuất', () => {
    expect(cell({})).not.toBe('Chưa xuất');
    expect(cell(null)).not.toBe('Chưa xuất');
  });
});
