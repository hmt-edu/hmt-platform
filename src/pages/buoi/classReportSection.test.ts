import type { ReactElement } from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it } from 'vitest';
import type { LeadCatalogs } from '../lead/useCatalogs';
import type { AccessView } from '../../nav/access';
import {
  classReportNote,
  classReportShortNote,
  classReportText,
  shortDateTime,
  slipsOverdue,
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
    // Soi UX Đào tạo dòng 49: thêm thứ, giữ ngày giờ ngắn.
    const html = renderToStaticMarkup(
      col?.render({ complete_due_at: '2026-11-30T22:15:00Z' } as SessionRow) as ReactElement,
    );
    expect(html.replace(/<[^>]+>/g, '')).toBe('T3 01/12 05:15');
    expect(col?.render({ complete_due_at: null } as SessionRow)).not.toBe('');
  });
});

describe('GV2-08 nút «Phiếu từng em»: dòng phụ Báo cáo lớp, đổi màu khi quá hạn', () => {
  const due = '2026-12-01T02:15:00Z'; // 01/12 09:15 giờ Việt Nam
  it('chưa xuất: «Báo cáo lớp: chưa xuất · hạn 01/12 09:15» như khung', () => {
    expect(classReportNote({ class_report_exported_at: null, class_report_due_at: due })).toBe(
      'Báo cáo lớp: chưa xuất · hạn 01/12 09:15',
    );
  });
  it('đã xuất: ghi giờ xuất; chưa có hạn: chỉ «chưa xuất»; chưa có tiến độ: không có dòng phụ', () => {
    expect(classReportNote({ class_report_exported_at: '2026-11-30T15:10:00Z' })).toBe(
      'Báo cáo lớp: đã xuất 30/11 22:10',
    );
    expect(classReportNote({ class_report_exported_at: null })).toBe('Báo cáo lớp: chưa xuất');
    expect(classReportNote({})).toBeNull();
    expect(classReportNote(null)).toBeNull();
  });
  it('trung tính khi chưa tới hạn; quá hạn mà báo cáo lớp chưa xuất hoặc còn phiếu chưa xuất thì đổi màu', () => {
    const before = new Date('2026-12-01T02:00:00Z');
    const after = new Date('2026-12-01T03:00:00Z');
    const open = {
      class_report_exported_at: null,
      class_report_due_at: due,
      exported_done: 0,
      exported_total: 8,
    };
    expect(slipsOverdue(open, before)).toBe(false);
    expect(slipsOverdue(open, after)).toBe(true);
    const reportDone = { ...open, class_report_exported_at: '2026-11-30T15:10:00Z' };
    expect(slipsOverdue(reportDone, after)).toBe(true);
    expect(slipsOverdue({ ...reportDone, exported_done: 8 }, after)).toBe(false);
    expect(slipsOverdue({ exported_done: 0, exported_total: 8 }, after)).toBe(false);
  });
});

describe('Dòng phụ ngắn ô Phiếu từng em (Soi UX Đào tạo dòng 156)', () => {
  it('chỉ ghi hạn hoặc lúc xuất, không cắt chữ', () => {
    expect(
      classReportShortNote({
        class_report_exported_at: null,
        class_report_due_at: '2026-12-24T01:00:00Z',
      }),
    ).toBe('Hạn 24/12 08:00');
    expect(classReportShortNote({ class_report_exported_at: '2026-11-30T15:10:00Z' })).toBe(
      'Đã xuất 30/11 22:10',
    );
    expect(classReportShortNote({ class_report_exported_at: null })).toBe('Chưa xuất');
    expect(classReportShortNote(null)).toBeNull();
  });
});
