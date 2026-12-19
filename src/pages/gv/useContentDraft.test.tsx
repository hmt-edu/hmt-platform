// Bản nháp nội dung buổi: hai lần lưu liền nhau (tự lưu) phải gửi đúng phiên bản. Lỗi cũ: lấy số dòng hàm lưu trả về làm phiên bản,
// lần lưu thứ hai tự xung đột với chính mình (e2e gv-noi-dung «buổi Kiểm tra», 09/12).
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { act, renderHook } from '@testing-library/react';
import type { ReactNode } from 'react';
import { describe, expect, it, vi } from 'vitest';
import { ToastContext } from '../../ui/toastContext';
import type { SessionOverview } from './sessionContent';
import { useContentDraft } from './useContentDraft';

const sent: (number | null)[] = [];
vi.mock('../../lib/db', async (original) => ({
  ...(await original<typeof import('../../lib/db')>()),
  useDb: () => ({}),
  rpc: (_db: unknown, _name: string, args: { p_expected_version: number; p_lines: string[] }) => {
    sent.push(args.p_expected_version);
    return Promise.resolve(args.p_lines.length); // hàm lưu trả SỐ DÒNG, không phải phiên bản
  },
}));

const overview = {
  session_id: 's',
  status_code: 'DA_CHOT',
  review_form: 'TIEU_CHI',
  lines: ['Dòng một', 'Dòng hai', 'Dòng ba'],
  homework_text: null,
  class_comment: null,
  content_version: 4,
} as unknown as SessionOverview;

describe('useContentDraft (tự lưu nhiều lần liền)', () => {
  it('lần lưu sau gửi phiên bản đã tăng 1, không gửi số dòng', async () => {
    const client = new QueryClient();
    const wrapper = ({ children }: { children: ReactNode }) => (
      <QueryClientProvider client={client}>
        <ToastContext.Provider value={() => undefined}>{children}</ToastContext.Provider>
      </QueryClientProvider>
    );
    const { result } = renderHook(() => useContentDraft(overview, () => undefined), { wrapper });
    act(() => result.current.setHomework('Bài 1'));
    await act(async () => {
      await result.current.submit(undefined, true);
    });
    act(() => result.current.setHomework('Bài 1 và 2'));
    await act(async () => {
      await result.current.submit(undefined, true);
    });
    expect(sent).toEqual([4, 5]);
  });

  it('«Làm lại» (S06): xoá trên màn dòng nội dung, BTVN, lựa chọn Giao/Không giao; giữ nhận xét chung; chưa lưu được khi chưa có dòng', () => {
    const client = new QueryClient();
    const wrapper = ({ children }: { children: ReactNode }) => (
      <QueryClientProvider client={client}>
        <ToastContext.Provider value={() => undefined}>{children}</ToastContext.Provider>
      </QueryClientProvider>
    );
    const withHw = {
      ...overview,
      homework_text: 'Bài 3',
      homework_mode: 'GIAO',
      class_comment: 'Lớp ngoan',
    } as unknown as SessionOverview;
    const { result } = renderHook(() => useContentDraft(withHw, () => undefined), { wrapper });
    expect(result.current.hasInput).toBe(true);
    act(() => result.current.reset());
    expect(result.current.lines).toEqual(['']);
    expect(result.current.homework).toBe('');
    expect(result.current.mode).toBeNull();
    expect(result.current.comment).toBe('Lớp ngoan');
    expect(result.current.hasInput).toBe(false);
    expect(result.current.blocker).not.toBeNull();
    // Vừa làm lại: chưa báo đỏ «cần ít nhất một dòng»; gõ lại thì hết cờ.
    expect(result.current.justReset).toBe(true);
    act(() => result.current.setLine(0, 'Dòng mới'));
    expect(result.current.justReset).toBe(false);
  });

  // Lỗi thật (e2e gv-noi-dung:79, 19/12): gõ dòng 1, bấm «Thêm dòng» thì tự lưu chạy; lưu xong dòng trống vừa thêm biến mất.
  describe('dòng trống vừa thêm không mất khi tự lưu xong', () => {
    const client = new QueryClient();
    const wrapper = ({ children }: { children: ReactNode }) => (
      <QueryClientProvider client={client}>
        <ToastContext.Provider value={() => undefined}>{children}</ToastContext.Provider>
      </QueryClientProvider>
    );
    const empty = { ...overview, lines: [], content_version: 0 } as SessionOverview;
    const start = async () => {
      const view = renderHook((o: SessionOverview) => useContentDraft(o, () => undefined), {
        wrapper,
        initialProps: empty,
      });
      act(() => view.result.current.setLine(0, 'Phương trình'));
      act(() => view.result.current.addLine());
      await act(async () => {
        await view.result.current.submit(undefined, true);
      });
      return view;
    };

    it('màn còn giữ bản cũ ngay sau khi lưu: không lấy lại bản cũ', async () => {
      const { result } = await start();
      expect(result.current.lines).toEqual(['Phương trình', '']);
    });

    it('bản vừa lưu tải về: giữ dòng trống; người khác sửa thật thì lấy bản mới', async () => {
      const { result, rerender } = await start();
      rerender({ ...empty, lines: ['Phương trình'], content_version: 1 });
      expect(result.current.lines).toEqual(['Phương trình', '']);
      // Người khác chỉ thêm BTVN: dòng nội dung trên màn vẫn giữ.
      rerender({ ...empty, lines: ['Phương trình'], homework_text: 'Bài 1', content_version: 2 });
      expect(result.current.lines).toEqual(['Phương trình', '']);
      expect(result.current.homework).toBe('Bài 1');
      rerender({ ...empty, lines: ['Hệ phương trình'], content_version: 3 });
      expect(result.current.lines).toEqual(['Hệ phương trình']);
    });
  });
});
