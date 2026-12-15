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
      errorElement: <RouteErrorPage reload={reload} />,
    },
  ]);
  render(<RouterProvider router={router} />);
}

describe('RouteErrorPage: lỗi tải tệp màn lúc đang deploy', () => {
  afterEach(() => {
    window.sessionStorage.clear();
    vi.restoreAllMocks();
  });

  it('lần đầu tự tải lại trang một lần; khung lỗi vẫn có nút Thử lại', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => {});
    const reload = vi.fn();
    show('Failed to fetch dynamically imported module: /assets/X-abc.js', reload);
    await waitFor(() => expect(reload).toHaveBeenCalledTimes(1));
    expect(screen.getByRole('button', { name: 'Thử lại' })).toBeTruthy();
  });

  it('đã tải lại một lần mà vẫn lỗi thì không tải lại nữa, giữ khung lỗi', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => {});
    window.sessionStorage.setItem('hmt-chunk-reload-at', String(Date.now()));
    const reload = vi.fn();
    show('Failed to fetch dynamically imported module: /assets/X-abc.js', reload);
    expect(await screen.findByRole('button', { name: 'Thử lại' })).toBeTruthy();
    expect(reload).not.toHaveBeenCalled();
  });

  it('lỗi khác không tự tải lại', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => {});
    const reload = vi.fn();
    show('Lỗi bất kỳ', reload);
    expect(await screen.findByRole('button', { name: 'Thử lại' })).toBeTruthy();
    expect(reload).not.toHaveBeenCalled();
  });
});
