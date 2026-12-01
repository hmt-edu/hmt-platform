import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { useEffect } from 'react';
import { beforeEach, describe, expect, it, vi } from 'vitest';

const mocks = vi.hoisted(() => ({
  verify: vi.fn(),
  updateUser: vi.fn(),
  /** false: ô chống máy chưa trả mã (đang tải, hết hạn, lỗi). */
  hasToken: true,
  /** Các mã ô chống máy giả đã cấp, để bài chờ đúng mã mới trước khi bấm tiếp. */
  issued: [] as string[],
}));

vi.mock('../../lib/auth/usePasswordPolicy', () => ({
  usePasswordPolicyState: () => ({
    policy: { minLength: 8, requireLetterDigit: true },
    failed: false,
    loading: false,
    retry: () => undefined,
  }),
}));
vi.mock('../../lib/auth/authContext', () => ({
  useAuth: () => ({
    supabase: { auth: { updateUser: mocks.updateUser } },
    session: { user: { email: 'gv@thu.invalid' } },
    refresh: () => Promise.resolve(),
  }),
}));
vi.mock('../../lib/auth/verifyCurrentPassword', () => ({ verifyCurrentPassword: mocks.verify }));
// Ô chống máy giả: mỗi lượt (`attempt`) cho một mã khác nhau.
vi.mock('../../ui/TurnstileSlot', () => ({
  TurnstileSlot: ({
    onToken,
    attempt = 0,
  }: {
    onToken: (token: string | null) => void;
    attempt?: number;
  }) => {
    useEffect(() => {
      if (!mocks.hasToken) return onToken(null);
      mocks.issued.push(`ma-${attempt}`);
      onToken(`ma-${attempt}`);
    }, [onToken, attempt]);
    return <div data-testid="o-chong-may" />;
  },
}));

import { NewPasswordForm } from './NewPasswordForm';

function fill() {
  fireEvent.change(screen.getByLabelText(/Mật khẩu hiện tại/), {
    target: { value: 'MatKhauCu123' },
  });
  fireEvent.change(screen.getByLabelText(/^Mật khẩu mới/), { target: { value: 'MatKhauMoi123' } });
  fireEvent.change(screen.getByLabelText(/Nhập lại mật khẩu mới/), {
    target: { value: 'MatKhauMoi123' },
  });
}
const submit = () => fireEvent.click(screen.getByRole('button', { name: 'Lưu' }));

describe('Đổi mật khẩu trong hồ sơ: lời kiểm mật khẩu hiện tại kèm mã chống máy', () => {
  beforeEach(() => {
    mocks.verify.mockReset();
    mocks.updateUser.mockReset().mockResolvedValue({ error: null });
    mocks.hasToken = true;
    mocks.issued.length = 0;
  });

  it('gửi mã kèm lời kiểm; mỗi lần bấm dùng mã mới', async () => {
    mocks.verify.mockResolvedValueOnce('wrong').mockResolvedValueOnce('ok');
    const done = vi.fn();
    render(<NewPasswordForm submitLabel="Lưu" askCurrent onDone={done} />);
    fill();
    submit();
    await screen.findByText('Mật khẩu hiện tại không đúng.');
    expect(mocks.verify).toHaveBeenLastCalledWith('gv@thu.invalid', 'MatKhauCu123', 'ma-0');
    expect(mocks.updateUser).not.toHaveBeenCalled();
    await waitFor(() => expect(mocks.issued).toContain('ma-1'));
    submit();
    await waitFor(() => expect(done).toHaveBeenCalledTimes(1));
    expect(mocks.verify).toHaveBeenLastCalledWith('gv@thu.invalid', 'MatKhauCu123', 'ma-1');
  });

  it('chưa có mã: báo chờ xác minh, không kiểm và không đổi', () => {
    mocks.hasToken = false;
    render(<NewPasswordForm submitLabel="Lưu" askCurrent onDone={() => undefined} />);
    fill();
    submit();
    expect(screen.getByText(/Chờ bước xác minh chống máy tự động/)).toBeTruthy();
    expect(mocks.verify).not.toHaveBeenCalled();
    expect(mocks.updateUser).not.toHaveBeenCalled();
  });

  it('đổi lần đầu, đặt lại từ email (không hỏi mật khẩu cũ): không hiện ô chống máy', () => {
    render(<NewPasswordForm submitLabel="Lưu" onDone={() => undefined} />);
    expect(screen.queryByTestId('o-chong-may')).toBeNull();
  });
});
