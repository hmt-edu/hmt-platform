import { act, cleanup, render, screen } from '@testing-library/react';
import { afterEach, expect, it } from 'vitest';
import { ToastProvider } from './Toast';
import { useToast } from './toastContext';

afterEach(cleanup);

function Show() {
  const toast = useToast();
  return (
    <>
      <button type="button" onClick={() => toast({ title: 'Đã lưu.' })}>
        thường
      </button>
      <button
        type="button"
        onClick={() =>
          toast({ title: 'Đã chuyển sang C2.', action: { label: 'Hoàn tác', onClick: () => {} } })
        }
      >
        có nút
      </button>
    </>
  );
}

// Lỗi Soi UX 22/12: rời màn mà toast Hoàn tác cũ vẫn bấm được, kéo bản ghi đã đổi tiếp về trạng thái cũ.
it('đổi màn thì tắt toast có nút Hoàn tác, toast thường giữ', () => {
  let notify = () => {};
  const subscribe = (fn: () => void) => {
    notify = fn;
    return () => {};
  };
  render(
    <ToastProvider subscribeNavigation={subscribe}>
      <Show />
    </ToastProvider>,
  );
  act(() => screen.getByText('thường').click());
  act(() => screen.getByText('có nút').click());
  expect(screen.getByRole('button', { name: 'Hoàn tác' })).toBeTruthy();
  act(() => notify());
  expect(screen.queryByRole('button', { name: 'Hoàn tác' })).toBeNull();
  expect(screen.getByText('Đã lưu.')).toBeTruthy();
});
