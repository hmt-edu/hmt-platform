// Q-197 danh sách Thông báo (khung danh_sach, danh_sach_trong): render.
// Ô nổi gộp mở màn với ?chua-doc=1 thì chip Chưa đọc đang chọn; người gửi rỗng ghi «Hệ thống»; chưa có thông báo thì câu khung trống;
// bấm một dòng chưa đọc thì đánh dấu đã đọc rồi mở bản ghi.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { MemoryRouter, Route, Routes, useNavigate } from 'react-router';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { MyNotification, NotificationFilters } from './notificationList';

const seen = vi.hoisted(() => ({
  rows: [] as MyNotification[],
  filters: [] as NotificationFilters[],
  calls: [] as { fn: string; args: unknown }[],
  pending: false,
}));

vi.mock('../../lib/db', async (orig) => ({
  ...(await orig<typeof import('../../lib/db')>()),
  useDb: () => ({}),
  useIntSetting: () => 50, // allow-number: cỡ trang giả trong bài
  rpc: (_db: unknown, fn: string, args: unknown) => {
    seen.calls.push({ fn, args });
    return Promise.resolve(1);
  },
}));
vi.mock('../../ui/toastContext', () => ({ useToast: () => () => undefined }));
vi.mock('../gv/useCatalogOptions', () => ({
  useCatalogOptions: () => [{ value: 'CO_HOI_MOI', label: 'Cơ hội mới' }],
}));
vi.mock('./notificationList', async (orig) => ({
  ...(await orig<typeof import('./notificationList')>()),
  useMyNotifications: (f: NotificationFilters) => {
    seen.filters.push(f);
    return {
      data: { total: seen.rows.length, rows: seen.rows },
      isPending: seen.pending,
      isPlaceholderData: false,
      isError: false,
      refetch: () => undefined,
    };
  },
}));

const { NotificationListPage } = await import('./NotificationListPage');

// Giả ô nổi gộp «Mở» khi đang ở trang: đổi địa chỉ sang ?chua-doc=1 mà không dựng lại trang.
function OpenUnread() {
  const navigate = useNavigate();
  return (
    <button type="button" onClick={() => void navigate('/crm/thong-bao?chua-doc=1')}>
      Ô nổi Mở
    </button>
  );
}

const show = (url = '/crm/thong-bao') =>
  render(
    <QueryClientProvider client={new QueryClient()}>
      <MemoryRouter initialEntries={[url]}>
        <Routes>
          <Route
            path="/crm/thong-bao"
            element={
              <>
                <OpenUnread />
                <NotificationListPage />
              </>
            }
          />
          <Route path="/crm/co-hoi/:id" element={<p>Hồ sơ cơ hội</p>} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  );

const item: MyNotification = {
  id: 'n1',
  kind: 'CO_HOI_MOI',
  kind_name: 'Cơ hội mới',
  title: 'Em An (giả), Toán 9, CS9',
  entity_type: 'OPPORTUNITY',
  entity_id: 'o1',
  ref_kind: null,
  actor_name: null,
  read_at: null,
  created_at: '2026-12-25T06:18:00Z',
};

beforeEach(() => {
  seen.rows = [];
  seen.filters = [];
  seen.calls = [];
  seen.pending = false;
});

describe('danh sách Thông báo', () => {
  it('mở từ ô nổi gộp (?chua-doc=1): chip Chưa đọc đang chọn, lọc gửi máy chủ là Chưa đọc', () => {
    show('/crm/thong-bao?chua-doc=1');
    expect(screen.getByRole('button', { name: 'Chưa đọc' }).getAttribute('aria-pressed')).toBe(
      'true',
    );
    expect(seen.filters.at(-1)?.read).toBe('unread');
  });

  it('chưa có thông báo: câu khung trống, không có nút Xoá bộ lọc', () => {
    show();
    expect(screen.getByText('Chưa có thông báo nào')).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Xoá bộ lọc' })).toBeNull();
  });

  it('lọc Chưa đọc mà không có: «Không có thông báo khớp» và nút Xoá bộ lọc', () => {
    show('/crm/thong-bao?chua-doc=1');
    expect(screen.getByText('Không có thông báo khớp')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Xoá bộ lọc' }));
    expect(seen.filters.at(-1)?.read).toBe('all');
  });

  it('người gửi rỗng ghi «Hệ thống»; bấm dòng chưa đọc thì đánh dấu đã đọc rồi mở cơ hội', async () => {
    seen.rows = [item];
    show();
    expect(screen.getAllByText('Hệ thống').length).toBeGreaterThan(0);
    fireEvent.click(screen.getAllByText('Em An (giả), Toán 9, CS9')[0]!);
    await waitFor(() => expect(screen.getByText('Hồ sơ cơ hội')).toBeTruthy());
    expect(seen.calls).toContainEqual({ fn: 'mark_notifications_read', args: { p_id: 'n1' } });
  });

  // Code F 17:19: đang ở trang lọc Tất cả, bấm «Mở» ở ô nổi gộp thì bộ lọc phải sang Chưa đọc.
  it('đang ở trang mà địa chỉ đổi sang ?chua-doc=1: bộ lọc theo sang Chưa đọc', async () => {
    show();
    expect(seen.filters.at(-1)?.read).toBe('all');
    fireEvent.click(screen.getByRole('button', { name: 'Ô nổi Mở' }));
    await waitFor(() => expect(seen.filters.at(-1)?.read).toBe('unread'));
    expect(screen.getByRole('button', { name: 'Chưa đọc' }).getAttribute('aria-pressed')).toBe(
      'true',
    );
  });

  // Code F 17:19: Từ ngày sau Đến ngày thì không gọi máy chủ; bảng không được quay «đang tải» mãi.
  it('Từ ngày sau Đến ngày: báo lỗi khoảng ngày, bảng không ở trạng thái đang tải', async () => {
    seen.pending = true;
    const { container } = show();
    fireEvent.change(screen.getByLabelText('Từ ngày'), { target: { value: '26/12/2026' } });
    fireEvent.change(screen.getByLabelText('Đến ngày'), { target: { value: '20/12/2026' } });
    await screen.findByText('Từ ngày phải trước hoặc bằng Đến ngày.');
    expect(container.querySelector('[aria-busy="true"]')).toBeNull();
  });
});
