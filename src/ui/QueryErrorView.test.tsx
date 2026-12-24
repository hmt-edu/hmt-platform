// Soi UX CSKH dòng 45 (tester 24/12): mở ticket bằng mã không có thì hiện «Không tìm thấy», kèm nút về danh sách; trước đây chỉ có đường dẫn trên, người dùng kẹt ở trang lỗi.
import { cleanup, render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { afterEach, expect, it } from 'vitest';
import { HmtError } from '../lib/db';
import { QueryErrorView } from './QueryErrorView';

afterEach(cleanup);

const back = { to: '/crm/ticket', label: 'Về danh sách ticket' };

it('không tìm thấy: có nút về danh sách, không có Thử lại', () => {
  render(
    <MemoryRouter>
      <QueryErrorView
        error={new HmtError('HMT_KHONG_TIM_THAY', 'Không tìm thấy ticket.')}
        subject="ticket này"
        onRetry={() => undefined}
        back={back}
      />
    </MemoryRouter>,
  );
  expect(screen.getByText('Không tìm thấy ticket này')).toBeTruthy();
  expect(screen.getByRole('link', { name: 'Về danh sách ticket' }).getAttribute('href')).toBe(
    '/crm/ticket',
  );
  expect(screen.queryByRole('button', { name: 'Thử lại' })).toBeNull();
});

it('lỗi mạng: vẫn Thử lại, không thay bằng nút về danh sách', () => {
  render(
    <MemoryRouter>
      <QueryErrorView
        error={new Error('Failed to fetch')}
        subject="ticket này"
        onRetry={() => undefined}
        back={back}
      />
    </MemoryRouter>,
  );
  expect(screen.getByRole('button', { name: 'Thử lại' })).toBeTruthy();
  expect(screen.queryByRole('link', { name: 'Về danh sách ticket' })).toBeNull();
});
