import type { ReactElement } from 'react';
import { describe, expect, it } from 'vitest';
import type { LeadCatalogs } from '../lead/useCatalogs';
import type { AccessView } from '../../nav/access';
import { defaultColumnKeys } from '../../list/state';
import { buildSessionConfig, sessionLabelIcon } from './sessionConfig';
import type { SessionLabel, SessionRow } from './sessionTypes';

const catalogs = { filterOptions: () => [] } as unknown as LeadCatalogs;
const access = { seesAllBranches: false, teachingBranches: [] } as unknown as AccessView;
const columns = buildSessionConfig(catalogs, access).columns;
const col = (key: string) => columns.find((c) => c.key === key);
const cell = (key: string, row: Partial<SessionRow>) => col(key)?.render(row as SessionRow);
const isMuted = (v: unknown) =>
  (v as ReactElement<{ children: string }> | undefined)?.props?.children === '—';

const done = {
  status_code: 'DONE',
  progress: {
    attendance_done: 12,
    attendance_total: 12,
    review_done: 12,
    review_total: 12,
    homework_state: 'CAN_CHAM',
    homework_done: 11,
    homework_total: 12,
    exported_done: 0,
    exported_total: 12,
    class_report_exported_at: '2026-11-26T15:10:00Z',
  },
} satisfies Partial<SessionRow>;

describe('BUOI-01 theo canvas GV2-08 (Danh sách buổi)', () => {
  it('thứ tự cột: Phòng, Có mặt, Nhận xét, BTVN, Đã xuất phiếu, Báo cáo lớp, Tình trạng, Nhãn', () => {
    const keys = columns.map((c) => c.key);
    const from = keys.indexOf('room');
    expect(keys.slice(from, from + 8)).toEqual([
      'room',
      'present',
      'review',
      'homework',
      'exported',
      'class_report',
      'status',
      'labels',
    ]);
    expect(col('exported')?.label).toBe('Đã xuất phiếu');
  });

  it('Báo cáo lớp: «Đã xuất hh:mm» thẻ trung tính, biểu tượng tải xuống; chưa xuất là «—», không còn «Chưa xuất»', () => {
    const v = cell('class_report', done) as ReactElement<{
      tone: string;
      icon: string;
      children: string[];
    }>;
    expect(v.props.tone).toBe('neutral');
    expect(v.props.icon).toBe('download');
    expect(v.props.children.join('')).toBe('Đã xuất 22:10');
    expect(isMuted(cell('class_report', { progress: { class_report_exported_at: null } }))).toBe(
      true,
    );
    expect(isMuted(cell('class_report', { progress: {} }))).toBe(true);
    expect(isMuted(cell('class_report', { progress: null }))).toBe(true);
    expect(sessionLabelIcon('DAY_THAY', 'neutral')).toBe('info');
  });

  it('Có mặt, Nhận xét, BTVN, Đã xuất phiếu là «x/y»', () => {
    expect(cell('present', done)).toBe('12/12');
    expect(cell('review', done)).toBe('12/12');
    expect(cell('homework', done)).toBe('11/12');
    expect(cell('exported', done)).toBe('0/12');
  });

  it('BTVN không áp dụng, buổi chưa Hoàn thành, buổi chưa có học sinh thì «—»', () => {
    const p = { ...done.progress, homework_state: 'KHONG_AP_DUNG' };
    expect(isMuted(cell('homework', { ...done, progress: p }))).toBe(true);
    expect(isMuted(cell('exported', { ...done, status_code: 'DA_CHOT' }))).toBe(true);
    expect(isMuted(cell('present', { progress: null }))).toBe(true);
    expect(isMuted(cell('review', { progress: { review_done: 0, review_total: 0 } }))).toBe(true);
  });

  it('cột Nhãn hiện cả «Đã xuất báo cáo lớp»', () => {
    const labels: SessionLabel[] = [
      { code: 'DUNG_HAN', text: 'Đúng hạn', tone: 'success' },
      { code: 'DA_XUAT_BAO_CAO_LOP', text: 'Đã xuất báo cáo lớp', tone: 'neutral' },
    ];
    const v = cell('labels', { labels }) as ReactElement<{ children: ReactElement[] }>;
    expect(v.props.children).toHaveLength(2);
  });

  // Chat 11:52 25/12 (soát khổ 1280/1440): 14 cột mặc định làm bảng rộng 1680px, ở 1440 vẫn cuộn, Tình trạng và Hạn hoàn tất khuất.
  it('mặc định 9 cột, Tình trạng và Hạn hoàn tất có sẵn; cột tiến độ, Phòng, Môn, Cơ sở, Loại, Ghi chú, Xử lý bật ở «Cột»', () => {
    const keys = defaultColumnKeys(buildSessionConfig(catalogs, access));
    expect(keys).toEqual([
      'time',
      'date',
      'class',
      'no',
      'teacher',
      'present',
      'status',
      'labels',
      'complete_due',
    ]);
    for (const hidden of [
      'room',
      'review',
      'homework',
      'exported',
      'class_report',
      'subject',
      'branch',
      'type',
      'note',
      'open',
    ])
      expect(keys).not.toContain(hidden);
  });
});

describe('Cột Có mặt: buổi đã chốt mà không có em (Soi UX Đào tạo vòng 2 dòng 144)', () => {
  const text = (v: unknown) =>
    (v as ReactElement<{ children: string }> | undefined)?.props?.children;
  it('Chốt lịch, 0 em: «0 em», không «—»', () => {
    const v = cell('present', {
      ...done,
      status_code: 'DA_CHOT',
      progress: { ...done.progress, attendance_total: 0, review_total: 0 },
    });
    expect(text(v)).toBe('0 em');
  });
  it('Nháp chưa có số vẫn «—»', () => {
    expect(isMuted(cell('present', { status_code: 'NHAP' }))).toBe(true);
  });
});

describe('BUOI-01 cột ghim (Soi UX Đào tạo dòng 45)', () => {
  it('Giờ, Ngày, Môn, Lớp ghim liền nhau từ đầu; cột sau không ghim', () => {
    const keys = columns.map((c) => c.key);
    const pinned = columns.filter((c) => c.pinned).map((c) => c.key);
    expect(pinned).toEqual(['time', 'date', 'subject', 'class']);
    expect(keys.slice(0, pinned.length)).toEqual(pinned);
  });
});
