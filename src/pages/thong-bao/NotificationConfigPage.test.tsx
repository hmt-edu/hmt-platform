// Q-197 Cấu hình › Thông báo (khung CH_thong_bao, CH_thong_bao_sua; Chat 13:41 25/12): kiểm bằng render.
// Quản trị có nút Sửa mỗi dòng; người chỉ xem thì không. Hộp Sửa: loại gửi theo vai có ô chọn vai, loại gửi đích danh chỉ chữ cố định;
// «Bắt buộc» chỉ xem, có (i) «Vẫn kêu khi nhân viên đang tắt tiếng»; chưa đổi gì thì Lưu mờ, đổi rồi Lưu gửi đúng tham số.
import { fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { NotificationKindConfig } from './notificationConfig';

const seen = vi.hoisted(() => ({
  canEdit: true,
  saved: [] as { kind: string; draft: unknown }[],
}));

const row = (over: Partial<NotificationKindConfig>): NotificationKindConfig => ({
  kind: 'CO_HOI_MOI',
  name: 'Cơ hội mới',
  is_enabled: true,
  recipient_rule: 'NGUOI_PHU_TRACH',
  recipient_rule_name: 'Người phụ trách',
  recipient_roles: ['SALES'],
  recipient_role_names: ['Tư vấn tuyển sinh'],
  roles_editable: true,
  play_sound: true,
  sound_code: 'CHUONG',
  sound_name: 'Chuông',
  is_mandatory: false,
  updated_at: '2026-12-25T06:00:00Z',
  updated_by_name: 'Quản trị (giả)',
  ...over,
});
const ROWS = [
  row({}),
  row({
    kind: 'GIAO_CO_HOI',
    name: 'Được giao cơ hội',
    recipient_rule: 'NGUOI_DUOC_GIAO',
    recipient_rule_name: 'Người được giao',
    recipient_roles: [],
    recipient_role_names: [],
    roles_editable: false,
  }),
];

vi.mock('../../lib/db', async (orig) => ({
  ...(await orig<typeof import('../../lib/db')>()),
  useDb: () => ({}),
}));
vi.mock('../../ui/toastContext', () => ({ useToast: () => () => undefined }));
vi.mock('../../nav/AccessContext', () => ({
  useAccess: () => ({
    can: (m: string, a: string) => m === 'ADMIN' && a === 'SUA' && seen.canEdit,
  }),
}));
vi.mock('../../layout/notificationSound', () => ({ ChimePlayer: class {} }));
vi.mock('./notificationConfig', async (orig) => ({
  ...(await orig<typeof import('./notificationConfig')>()),
  useNotificationKindConfigs: () => ({
    data: ROWS,
    isPending: false,
    isError: false,
    refetch: () => undefined,
  }),
  useNotificationOptions: () => ({
    data: {
      sounds: [
        { value: 'CHUONG', label: 'Chuông' },
        { value: 'GAP', label: 'Gấp' },
      ],
      roles: [
        { value: 'SALES', label: 'Tư vấn tuyển sinh' },
        { value: 'BRANCH_MANAGER', label: 'Quản lý cơ sở' },
      ],
    },
  }),
  useRefreshNotificationConfigs: () => () => Promise.resolve(),
  saveKindConfig: (_db: unknown, kind: string, draft: unknown) => {
    seen.saved.push({ kind, draft });
    return Promise.resolve({});
  },
}));

const { NotificationConfigPage } = await import('./NotificationConfigPage');

const show = () =>
  render(
    <MemoryRouter>
      <NotificationConfigPage />
    </MemoryRouter>,
  );

beforeEach(() => {
  seen.canEdit = true;
  seen.saved = [];
});

describe('Cấu hình › Thông báo', () => {
  it('bảng: mỗi loại một dòng; loại gửi đích danh ghi luật nhận cố định', () => {
    show();
    expect(screen.getByRole('switch', { name: 'Đang bật: Cơ hội mới' })).toBeTruthy();
    expect(screen.getAllByText('Người được giao').length).toBeGreaterThan(0);
    expect(screen.getAllByText('Tư vấn tuyển sinh').length).toBeGreaterThan(0);
  });

  it('không có quyền Quản trị · Sửa: không có nút Sửa', () => {
    seen.canEdit = false;
    show();
    expect(screen.queryByRole('button', { name: /^Sửa/ })).toBeNull();
  });

  it('loại gửi theo vai: hộp Sửa có ô chọn vai; bỏ hết vai thì không cho Lưu', () => {
    show();
    fireEvent.click(screen.getByRole('button', { name: 'Sửa Cơ hội mới' }));
    const dialog = screen.getByRole('dialog');
    const sales = within(dialog).getByRole('checkbox', { name: 'Tư vấn tuyển sinh' });
    fireEvent.click(sales);
    expect(within(dialog).getByText('Chọn ít nhất một vai nhận.')).toBeTruthy();
    expect(within(dialog).getByRole<HTMLButtonElement>('button', { name: 'Lưu' }).disabled).toBe(
      true,
    );
  });

  it('loại gửi đích danh: không có ô chọn vai, chỉ chữ cố định; Bắt buộc có (i)', () => {
    show();
    fireEvent.click(screen.getByRole('button', { name: 'Sửa Được giao cơ hội' }));
    const dialog = screen.getByRole('dialog');
    expect(within(dialog).queryByRole('checkbox')).toBeNull();
    expect(within(dialog).getByText('Người được giao')).toBeTruthy();
    expect(
      within(dialog).getByRole('button', { name: /Vẫn kêu khi nhân viên đang tắt tiếng/ }),
    ).toBeTruthy();
  });

  it('bật Bắt buộc: Đang bật khoá ở trạng thái bật; Lưu gửi is_mandatory (Chat 14:42)', async () => {
    show();
    fireEvent.click(screen.getByRole('button', { name: 'Sửa Được giao cơ hội' }));
    const dialog = screen.getByRole('dialog');
    fireEvent.click(within(dialog).getByRole('switch', { name: 'Bắt buộc' }));
    const enabled = within(dialog).getByRole<HTMLButtonElement>('switch', { name: 'Đang bật' });
    expect(enabled.disabled).toBe(true);
    expect(enabled.getAttribute('aria-checked')).toBe('true');
    fireEvent.click(within(dialog).getByRole<HTMLButtonElement>('button', { name: 'Lưu' }));
    await waitFor(() => expect(seen.saved).toHaveLength(1));
    expect(seen.saved[0]?.draft).toMatchObject({ is_mandatory: true, is_enabled: true });
  });

  it('chưa đổi gì thì Lưu mờ; tắt Kêu rồi Lưu gửi đúng loại và giá trị', async () => {
    show();
    fireEvent.click(screen.getByRole('button', { name: 'Sửa Được giao cơ hội' }));
    const dialog = screen.getByRole('dialog');
    const save = within(dialog).getByRole<HTMLButtonElement>('button', { name: 'Lưu' });
    expect(save.disabled).toBe(true);
    fireEvent.click(within(dialog).getByRole('switch', { name: 'Kêu' }));
    expect(save.disabled).toBe(false);
    fireEvent.click(save);
    await waitFor(() => expect(seen.saved).toHaveLength(1));
    expect(seen.saved[0]).toEqual({
      kind: 'GIAO_CO_HOI',
      draft: {
        is_enabled: true,
        recipient_roles: [],
        play_sound: false,
        sound_code: 'CHUONG',
        is_mandatory: false,
      },
    });
  });
});
