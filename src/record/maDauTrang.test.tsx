// Soi UX 22/12 (TS-L3; Tuyển sinh dòng 15, 35): trang lead, cơ hội, phiếu Test không hiện mã LD/CO/PKT nên khách đọc mã không đối chiếu được.
import type React from 'react';
import { act, cleanup, fireEvent, render, screen } from '@testing-library/react';
import { createMemoryRouter, RouterProvider } from 'react-router';
import { afterEach, expect, it, vi } from 'vitest';
import { RecordDetail } from './Detail';

afterEach(cleanup);

const page = (mode: 'view' | 'create', code?: string) => (
  <Routed>
    <RecordDetail
      kind="Lead"
      code={code}
      title="Chị Giả · Em Giả"
      mode={mode}
      onEdit={() => undefined}
      onSave={() => undefined}
      onCancel={() => undefined}
      aside={null}
    >
      <p>thân</p>
    </RecordDetail>
  </Routed>
);

// RecordDetail chặn rời trang khi chưa lưu (useBlocker) nên cần data router.
function Routed({ children }: { children: React.ReactNode }) {
  const router = createMemoryRouter([{ path: '/', element: children }]);
  return <RouterProvider router={router} />;
}

it('hiện mã cạnh chữ loại bản ghi, bấm chép thì chép đúng mã', async () => {
  const writeText = vi.fn(() => Promise.resolve());
  Object.assign(navigator, { clipboard: { writeText } });
  render(page('view', 'LD000424'));
  expect(screen.getByText('LD000424')).toBeTruthy();
  await act(async () => {
    fireEvent.click(screen.getByRole('button', { name: 'Chép mã LD000424' }));
    await Promise.resolve();
  });
  expect(writeText).toHaveBeenCalledWith('LD000424');
  expect(screen.getByRole('button', { name: 'Đã chép mã LD000424' })).toBeTruthy();
});

it('tạo mới chưa có mã thì không hiện', () => {
  render(page('create'));
  expect(screen.queryByRole('button', { name: /Chép mã/ })).toBeNull();
});
