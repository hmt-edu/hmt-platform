import { describe, expect, it } from 'vitest';
import type { LeadCatalogs } from '../lead/useCatalogs';
import type { AccessView } from '../../nav/access';
import {
  classReportText,
  shortDateTime,
  studentSlipsLabel,
  studentSlipsText,
} from './classReportSection';
import { buildSessionConfig } from './sessionConfig';
import type { SessionRow } from './sessionTypes';

describe('GV2-08 chi tiết buổi: khối Báo cáo lớp và phiếu từng em', () => {
  it('ngày giờ ngắn theo giờ Việt Nam: «01/12 05:15»', () => {
    expect(shortDateTime('2026-11-30T22:15:00Z')).toBe('01/12 05:15');
  });
  it('Báo cáo lớp: «Chưa xuất» hoặc «Đã xuất dd/mm hh:mm»; chưa có tiến độ thì không hiện', () => {
    expect(classReportText({ class_report_exported_at: null })).toBe('Chưa xuất');
    expect(classReportText({ class_report_exported_at: '2026-11-30T15:10:00Z' })).toBe(
      'Đã xuất 30/11 22:10',
    );
    expect(classReportText(null)).toBeNull();
    expect(classReportText({})).toBeNull();
  });
  it('Phiếu từng em: «0/8 đã xuất», nút «Phiếu từng em 0/8»', () => {
    const p = { exported_done: 0, exported_total: 8 };
    expect(studentSlipsText(p)).toBe('0/8 đã xuất');
    expect(studentSlipsLabel(p)).toBe('Phiếu từng em 0/8');
    expect(studentSlipsLabel({})).toBeNull();
  });
  it('danh sách: cột «Hạn hoàn tất» ngày giờ ngắn, không có hạn thì «—»', () => {
    const catalogs = { filterOptions: () => [] } as unknown as LeadCatalogs;
    const access = { seesAllBranches: false, teachingBranches: [] } as unknown as AccessView;
    const col = buildSessionConfig(catalogs, access).columns.find((c) => c.key === 'complete_due');
    expect(col?.label).toBe('Hạn hoàn tất');
    expect(col?.render({ complete_due_at: '2026-11-30T22:15:00Z' } as SessionRow)).toBe(
      '01/12 05:15',
    );
    expect(col?.render({ complete_due_at: null } as SessionRow)).not.toBe('');
  });
});
