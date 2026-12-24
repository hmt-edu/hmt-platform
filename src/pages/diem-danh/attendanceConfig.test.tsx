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
  it('thứ tự cột anh Trường chốt 24/12: Vận hành ngay sau hai cột của giáo viên, Phụ trách cuối', () => {
    expect(COLUMN_KEYS).toEqual([
      'time',
      'class',
      'student',
      'parent',
      'teacher_status',
      'teacher_note',
      'ops',
      'mismatch',
      'reason',
      'note',
      'visible_note',
      'teacher',
      'cskh',
    ]);
    // Tester 11:52: Vận hành luôn ghim, dù đứng giữa bảng (Vắng không bị khuất ở 1280).
    expect(config.columns.find((c) => c.key === 'ops')).toMatchObject({ pinnedEnd: 'always' });
  });
  it('Group By: Phụ trách, Giờ bắt đầu, Lớp; ba tầng', () => {
    expect(config.groupFields.map((f) => f.key)).toEqual([
      'cskh',
      'start_time',
      'class',
      'date',
      'teacher',
    ]);
    expect(config.groupFields.find((f) => f.key === 'start_time')?.label).toBe('Giờ bắt đầu');
    expect(config.maxGroupLevels).toBe(3);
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
  const timeHtml = (groupBy: string[], multiDay = true) => {
    const config = buildAttendanceConfig({ ...base, groupBy, multiDay });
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
  it('xem nhiều ngày thì ô Giờ có ngày; một ngày hoặc nhóm theo Ngày thì không lặp ngày', () => {
    expect(timeHtml([])).toContain('22/12/2026');
    expect(timeHtml(['cskh', 'start_time', 'class'])).toContain('22/12/2026');
    expect(timeHtml([], false)).not.toContain('22/12/2026');
    expect(timeHtml(['date'])).not.toContain('22/12/2026');
    expect(timeHtml(['date'])).toContain('18:00');
  });
  it('nhóm theo Lớp, Phụ trách thì bỏ cột đó; Giờ luôn giữ; nhóm khác vẫn giữ', () => {
    const keys = (groupBy: string[]) =>
      buildAttendanceConfig({ ...base, groupBy }).columns.map((c) => c.key);
    expect(keys(['date', 'class'])).not.toContain('class');
    expect(keys(['cskh', 'start_time', 'class'])).not.toContain('cskh');
    expect(keys(['cskh', 'start_time', 'class'])).not.toContain('class');
    expect(keys(['cskh', 'start_time', 'class'])).toContain('time');
    expect(keys(['teacher'])).toContain('class');
    expect(keys(['teacher'])).toContain('cskh');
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
    expect(
      screen.getByRole<HTMLInputElement>('textbox', { name: 'Ghi chú gửi giáo viên Em A' }).value,
    ).toBe('Em đau tay');
    // Không chữ «Ghi chú gửi GV» nằm trên ô (anh Trường 24/12).
    expect(screen.queryByText('Ghi chú gửi GV')).toBeNull();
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

describe('cột «Ghi chú» (anh Trường 24/12)', () => {
  afterEach(cleanup);
  it('không có chữ «Ghi chú» trên ô; ô vẫn có tên đọc được theo em', () => {
    const config = buildAttendanceConfig({
      statuses: [],
      reasons: [],
      canEdit: true,
      filters: { branches: [], classes: [], teachers: [], owners: [] },
    });
    const column = config.columns.find((c) => c.key === 'note');
    const row = {
      session_id: 's1',
      student_id: 'e1',
      student_name: 'Em A',
      locked: false,
      ops_note: null,
    } as BoardRow;
    render(<ToastProvider>{column?.render(row)}</ToastProvider>, { wrapper });
    expect(screen.getByRole('textbox', { name: 'Ghi chú Em A' })).toBeTruthy();
    expect(screen.queryByText('Ghi chú')).toBeNull();
  });
});
