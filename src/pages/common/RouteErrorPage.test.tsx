import { render, screen, waitFor } from '@testing-library/react';
import { createMemoryRouter, RouterProvider } from 'react-router';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { RouteErrorPage } from './StatePages';

function Boom({ message }: { message: string }): never {
  throw new Error(message);
}

function show(message: string, reload: () => void) {
  const router = createMemoryRouter([
    {
      path: '/',
      element: <Boom message={message} />,
      errorElement: <RouteErrorPage reload={reload} reloadDelayMs={0} />,
    },
  ]);
  render(<RouterProvider router={router} />);
}

describe('RouteErrorPage: lỗi tải tệp màn lúc đang deploy', () => {
  afterEach(() => {
    window.sessionStorage.clear();
    vi.restoreAllMocks();
  });

  it('lần đầu tự tải lại trang một lần; khung nói hệ thống vừa cập nhật, có nút Tải lại, không lộ câu lỗi kỹ thuật', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => {});
    const reload = vi.fn();
    show('Failed to fetch dynamically imported module: /assets/X-abc.js', reload);
    await waitFor(() => expect(reload).toHaveBeenCalledTimes(1));
    expect(screen.getByText('Hệ thống vừa cập nhật')).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Tải lại' })).toBeTruthy();
    expect(screen.queryByText(/dynamically imported module/)).toBeNull();
  });

  it('đã tải lại một lần mà vẫn lỗi thì không tải lại nữa, giữ khung lỗi', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => {});
    window.sessionStorage.setItem('hmt-chunk-reload-at', String(Date.now()));
    const reload = vi.fn();
    show('Failed to fetch dynamically imported module: /assets/X-abc.js', reload);
    expect(await screen.findByRole('button', { name: 'Tải lại' })).toBeTruthy();
    expect(reload).not.toHaveBeenCalled();
  });

  it('tự tải lại chờ vài giây (bản mới đang lan), không tải lại ngay', async () => {
    // Không gọi mạng thật khi chữa tệp hỏng: tệp trả về là JS bình thường.
    vi.spyOn(globalThis, 'fetch').mockResolvedValue(
      new Response('', { headers: { 'content-type': 'text/javascript' } }),
    );
    vi.spyOn(console, 'error').mockImplementation(() => {});
    const reload = vi.fn();
    const router = createMemoryRouter([
      {
        path: '/',
        element: <Boom message="Failed to fetch dynamically imported module: /assets/Y-abc.js" />,
        errorElement: <RouteErrorPage reload={reload} reloadDelayMs={400} />,
      },
    ]);
    render(<RouterProvider router={router} />);
    await screen.findByText('Hệ thống vừa cập nhật');
    expect(reload).not.toHaveBeenCalled();
    await waitFor(() => expect(reload).toHaveBeenCalledTimes(1), { timeout: 3000 });
  });

  it('lỗi khác không tự tải lại', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => {});
    const reload = vi.fn();
    show('Lỗi bất kỳ', reload);
    expect(await screen.findByRole('button', { name: 'Thử lại' })).toBeTruthy();
    expect(screen.getByText(/Mã lỗi: Error: Lỗi bất kỳ/)).toBeTruthy();
    expect(reload).not.toHaveBeenCalled();
  });
});
