import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, fireEvent, render, screen } from '@testing-library/react';
import type { ReactNode } from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { MemoryRouter } from 'react-router';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { ToastProvider } from '../../ui/Toast';
import { visibleColumnKeys } from '../../list/state';
import { buildAttendanceConfig, COLUMN_KEYS } from './attendanceConfig';
import type { BoardRow } from './attendanceTypes';

vi.mock('../../lib/db', async (original) => ({
  ...(await original<typeof import('../../lib/db')>()),
  useDb: () => ({}),
}));

const wrapper = ({ children }: { children: ReactNode }) => (
  <QueryClientProvider client={new QueryClient()}>{children}</QueryClientProvider>
);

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
  it('cột Vận hành đứng cuối và ghim phải (Soi UX Đào tạo dòng 171)', () => {
    expect(COLUMN_KEYS.at(-1)).toBe('ops');
    expect(config.columns.at(-1)).toMatchObject({ key: 'ops', pinnedEnd: true });
  });
  it('cột «Lý do (GV)» chỉ xem: lý do và ghi chú, rê chuột đọc đủ; trống thì hiện gạch (R-DD-05, R-DD-08)', () => {
    const column = config.columns.find((c) => c.key === 'teacher_note');
    const html = (note: string | null, reason: string | null = null) =>
      renderToStaticMarkup(
        <>{column?.render({ teacher_note: note, teacher_reason_name: reason } as BoardRow)}</>,
      );
    expect(column?.label).toBe('Lý do (GV)');
    expect(html('Đi thi đấu', 'Khác')).toContain('title="Khác: Đi thi đấu"');
    expect(html(null, 'Ốm')).toContain('title="Ốm"');
    expect(html('Đến muộn 10 phút')).toContain('title="Đến muộn 10 phút"');
    expect(html('Đến muộn 10 phút')).not.toMatch(/<(input|textarea|button)/);
    expect(html(null)).toBe('—');
  });
});

describe('Soi UX dòng 62, 65: ghim cột và nhóm không lặp chữ', () => {
  const base = {
    statuses: [],
    reasons: [],
    canEdit: true,
    filters: { branches: [], classes: [], teachers: [], owners: [] },
  };
  const row = {
    session_id: 's1',
    start_time: '18:00',
    end_time: '19:30',
    session_date: '2026-12-22',
  } as BoardRow;
  const timeHtml = (groupBy: string[]) => {
    const config = buildAttendanceConfig({ ...base, groupBy });
    const column = config.columns.find((c) => c.key === 'time');
    return renderToStaticMarkup(<MemoryRouter>{column?.render(row)}</MemoryRouter>);
  };
  it('Giờ, Lớp, Học sinh ghim trái, liền nhau từ cột đầu', () => {
    const config = buildAttendanceConfig(base);
    expect(config.columns.filter((c) => c.pinned).map((c) => c.key)).toEqual([
      'time',
      'class',
      'student',
    ]);
    expect(config.columns.slice(0, 3).every((c) => c.pinned)).toBe(true);
  });
  it('không nhóm thì ô Giờ có ngày; nhóm theo Ngày thì không lặp ngày ở từng dòng', () => {
    expect(timeHtml([])).toContain('22/12/2026');
    expect(timeHtml(['date'])).not.toContain('22/12/2026');
    expect(timeHtml(['date'])).toContain('18:00');
  });
  it('nhóm theo Lớp thì bỏ cột Lớp; nhóm khác vẫn giữ', () => {
    const keys = (groupBy: string[]) =>
      buildAttendanceConfig({ ...base, groupBy }).columns.map((c) => c.key);
    expect(keys(['date', 'class'])).not.toContain('class');
    expect(keys(['teacher'])).toContain('class');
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

describe('cột «Ghi chú gửi GV»', () => {
  afterEach(cleanup);
  const cell = (note: string | null | undefined, canEdit: boolean, locked = false) => {
    const config = buildAttendanceConfig({
      statuses: [],
      reasons: [],
      canEdit,
      filters: { branches: [], classes: [], teachers: [], owners: [] },
    });
    const column = config.columns.find((c) => c.key === 'visible_note');
    const row = {
      session_id: 's1',
      student_id: 'e1',
      student_name: 'Em A',
      locked,
      ops_visible_note: note,
    } as BoardRow;
    return render(<ToastProvider>{column?.render(row)}</ToastProvider>, {
      wrapper,
    });
  };

  it('có quyền Sửa: bấm mới hiện ô gõ, mang sẵn ghi chú đang có', () => {
    cell('Em đau tay', true);
    expect(screen.queryByRole('textbox')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Sửa ghi chú gửi giáo viên Em A' }));
    expect(screen.getByRole<HTMLInputElement>('textbox').value).toBe('Em đau tay');
  });
  it('không quyền Sửa hoặc buổi Hoàn thành: chỉ xem', () => {
    cell('Em đau tay', false);
    cell('Xin về sớm', true, true);
    expect(screen.getByText('Em đau tay')).toBeTruthy();
    expect(screen.getByText('Xin về sớm')).toBeTruthy();
    expect(screen.queryByRole('button')).toBeNull();
  });
  it('chưa đọc được ghi chú thì không cho sửa (khỏi ghi đè)', () => {
    cell(undefined, true);
    expect(screen.queryByRole('button')).toBeNull();
  });
});
