// RS-30-42 (6): hộp «Xuất báo cáo lớp» không cho xuất khi dữ liệu trong bộ nhớ đệm còn cũ
// (mở lại hộp khi đang tải lại, hoặc tải lại lỗi). Dữ liệu giả, không phải dữ liệu thật.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { ToastContext } from '../../ui/toastContext';
import { canSubmitExport, type SessionExportData } from './classReport';
import { ClassReportExport, NO_STUDENTS_REPORT } from './ClassReportExport';

const rpc = vi.fn();
vi.mock('../../lib/db', () => ({
  rpc: (...args: unknown[]) => rpc(...args) as unknown,
  useDb: () => ({}),
  errorOf: (e: unknown) => ({ message: e instanceof Error ? e.message : 'Lỗi' }),
}));

const exportData = {
  session: {
    session_id: 's1',
    status_code: 'DONE',
    session_date: '2026-11-02',
    start_time: '19:45:00',
    class_code: 'LOP-GIA-01',
  },
  attendance: { present: 2, total: 3 },
  report_exported: null,
} as unknown as SessionExportData;

function setup(blocked?: string) {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  const wrap = ({ children }: { children: ReactNode }) => (
    <QueryClientProvider client={client}>
      <ToastContext.Provider value={() => undefined}>{children}</ToastContext.Provider>
    </QueryClientProvider>
  );
  render(<ClassReportExport sessionId="s1" blocked={blocked} />, { wrapper: wrap });
}

const exportButton = () => screen.getByRole('button', { name: 'Xuất' });

async function openFirstTimeThenClose() {
  rpc.mockResolvedValueOnce(exportData);
  fireEvent.click(screen.getByRole('button', { name: 'Xuất báo cáo lớp' }));
  await waitFor(() => expect(exportButton().hasAttribute('disabled')).toBe(false));
  fireEvent.click(screen.getByRole('button', { name: 'Huỷ' }));
}

describe('Xuất báo cáo lớp: không xuất dữ liệu cũ (RS-30-42 (6))', () => {
  beforeEach(() => rpc.mockReset());

  it('mở lại hộp khi đang tải lại: dữ liệu cũ vẫn hiện nhưng nút Xuất khoá tới khi tải xong', async () => {
    setup();
    await openFirstTimeThenClose();
    let finish: (v: SessionExportData) => void = () => undefined;
    rpc.mockReturnValueOnce(new Promise<SessionExportData>((r) => (finish = r)));
    fireEvent.click(screen.getByRole('button', { name: 'Xuất báo cáo lớp' }));
    expect(screen.getByText(/LOP-GIA-01/)).toBeTruthy();
    expect(exportButton().hasAttribute('disabled')).toBe(true);
    finish(exportData);
    await waitFor(() => expect(exportButton().hasAttribute('disabled')).toBe(false));
  });

  it('tải lại lỗi (mất mạng): nút Xuất khoá, hiện lỗi', async () => {
    setup();
    await openFirstTimeThenClose();
    rpc.mockRejectedValueOnce(new Error('Mất mạng giả'));
    fireEvent.click(screen.getByRole('button', { name: 'Xuất báo cáo lớp' }));
    await waitFor(() => expect(screen.getByText('Mất mạng giả')).toBeTruthy());
    expect(exportButton().hasAttribute('disabled')).toBe(true);
  });

  it('canSubmitExport: chỉ bật khi đủ điều kiện, không đang tải, không lỗi', () => {
    const ok = { ready: true, busy: false, isFetching: false, isError: false };
    expect(canSubmitExport(ok)).toBe(true);
    expect(canSubmitExport({ ...ok, isFetching: true })).toBe(false);
    expect(canSubmitExport({ ...ok, isError: true })).toBe(false);
    expect(canSubmitExport({ ...ok, busy: true })).toBe(false);
    expect(canSubmitExport({ ...ok, ready: false })).toBe(false);
  });
});

describe('Xuất báo cáo lớp: buổi không có học sinh nào (Chat 10:26 15/12)', () => {
  beforeEach(() => rpc.mockReset());

  it('0 em: báo rõ, nút Xuất khoá, không ghi cờ đã xuất', async () => {
    setup();
    rpc.mockResolvedValueOnce({ ...exportData, attendance: { present: 0, total: 0 } });
    fireEvent.click(screen.getByRole('button', { name: 'Xuất báo cáo lớp' }));
    expect(
      await screen.findByText(/Buổi không có học sinh nào nên không có báo cáo lớp để xuất/),
    ).toBeTruthy();
    expect(exportButton().hasAttribute('disabled')).toBe(true);
    fireEvent.click(exportButton());
    expect(rpc).not.toHaveBeenCalledWith(
      expect.anything(),
      'mark_class_report_exported',
      expect.anything(),
    );
  });

  it('S07 buổi không còn em: nút «Xuất báo cáo lớp» khoá sẵn, rê chuột hiện câu báo máy chủ, bấm không mở hộp (Chat 18:12 15/12)', () => {
    setup(NO_STUDENTS_REPORT);
    const button = screen.getByRole('button', { name: 'Xuất báo cáo lớp' });
    expect(button.getAttribute('aria-disabled')).toBe('true');
    expect(button.getAttribute('title')).toBe(NO_STUDENTS_REPORT);
    fireEvent.click(button);
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(rpc).not.toHaveBeenCalled();
  });
});
