import { act, cleanup, render, screen } from '@testing-library/react';
import { afterEach, expect, it } from 'vitest';
import { ToastProvider } from './Toast';
import { useDismissToasts, useToast } from './toastContext';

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

// Soi UX 22/12 (TS-L2 dòng 19): tạo lead xong vẫn còn toast đỏ «Chưa lưu được…» nằm cạnh toast «Đã tạo lead».
it('toast cùng nhóm thay toast cũ của nhóm: lưu được thì toast lỗi của form tự gỡ', () => {
  function Form() {
    const toast = useToast();
    return (
      <>
        <button
          type="button"
          onClick={() => toast({ tone: 'danger', scope: 'form', title: 'Chưa lưu được.' })}
        >
          lỗi
        </button>
        <button type="button" onClick={() => toast({ scope: 'form', title: 'Đã tạo lead.' })}>
          lưu
        </button>
        <button type="button" onClick={() => toast({ title: 'Khác.' })}>
          khác
        </button>
      </>
    );
  }
  render(
    <ToastProvider>
      <Form />
    </ToastProvider>,
  );
  act(() => screen.getByText('khác').click());
  act(() => screen.getByText('lỗi').click());
  expect(screen.queryByText('Chưa lưu được.')).not.toBeNull();
  act(() => screen.getByText('lưu').click());
  expect(screen.queryByText('Chưa lưu được.')).toBeNull();
  expect(screen.queryByText('Đã tạo lead.')).not.toBeNull();
  expect(screen.queryByText('Khác.')).not.toBeNull();
});

// Soi UX TS dòng 19 (kiểm staging 23/12): Lưu lỗi rồi bấm Huỷ thì về danh sách mà toast đỏ «Chưa lưu được…» vẫn nằm lại.
function FormToast() {
  const toast = useToast();
  const dismiss = useDismissToasts();
  return (
    <>
      <button
        type="button"
        onClick={() => toast({ tone: 'danger', scope: 'form', title: 'Chưa lưu được: còn 4 ô.' })}
      >
        lỗi form
      </button>
      <button type="button" onClick={() => toast({ tone: 'danger', title: 'Lỗi mạng.' })}>
        lỗi chung
      </button>
      <button type="button" onClick={() => dismiss('form')}>
        huỷ form
      </button>
    </>
  );
}

it('Huỷ form thì gỡ toast lỗi của form, toast lỗi khác giữ', () => {
  render(
    <ToastProvider>
      <FormToast />
    </ToastProvider>,
  );
  act(() => screen.getByText('lỗi form').click());
  act(() => screen.getByText('lỗi chung').click());
  act(() => screen.getByText('huỷ form').click());
  expect(screen.queryByText('Chưa lưu được: còn 4 ô.')).toBeNull();
  expect(screen.getByText('Lỗi mạng.')).toBeTruthy();
});

it('đổi màn thì gỡ toast lỗi của form (có nhóm), toast lỗi chung giữ', () => {
  let notify = () => {};
  render(
    <ToastProvider
      subscribeNavigation={(fn) => {
        notify = fn;
        return () => {};
      }}
    >
      <FormToast />
    </ToastProvider>,
  );
  act(() => screen.getByText('lỗi form').click());
  act(() => screen.getByText('lỗi chung').click());
  act(() => notify());
  expect(screen.queryByText('Chưa lưu được: còn 4 ô.')).toBeNull();
  expect(screen.getByText('Lỗi mạng.')).toBeTruthy();
});
