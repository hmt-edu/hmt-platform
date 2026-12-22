// Soi UX TS dòng 8: menu Favorites cho «lưu» khi chưa có điều kiện nào; hai nhãn cho cùng một việc.
import { render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { FavoritesList } from './Favorites';

vi.mock('./savedFilters', () => ({
  SAVED_FILTERS_KEY: (code: string) => ['saved-filters', code],
  useSavedFilters: () => ({ data: [], isError: false, isPending: false }),
}));
vi.mock('@tanstack/react-query', () => ({ useQueryClient: () => ({}) }));
vi.mock('../lib/auth/authContext', () => ({ useAuth: () => ({ claims: null }) }));
vi.mock('../lib/db', () => ({ rpc: vi.fn(), useDb: () => ({}) }));
vi.mock('../nav/AccessContext', () => ({ useAccess: () => ({ can: () => false }) }));
vi.mock('../ui/toastContext', () => ({ useToast: () => () => undefined }));

const view = (canSaveCurrent: boolean) =>
  render(
    <FavoritesList
      screenCode="TS-01"
      onApply={() => undefined}
      onSaveCurrent={() => undefined}
      canSaveCurrent={canSaveCurrent}
    />,
  );

describe('Favorites: nút lưu một nhãn «Save to Favorites», mờ khi chưa có điều kiện', () => {
  it('chưa có điều kiện: nút mờ, có câu lý do', () => {
    view(false);
    expect(screen.getByRole('button', { name: 'Save to Favorites' })).toHaveProperty(
      'disabled',
      true,
    );
    expect(screen.getByText(/Chưa có điều kiện nào để lưu/)).toBeTruthy();
    expect(screen.queryByText('Lưu bộ lọc hiện tại')).toBeNull();
  });
  it('có điều kiện: nút bấm được', () => {
    view(true);
    expect(screen.getByRole('button', { name: 'Save to Favorites' })).toHaveProperty(
      'disabled',
      false,
    );
  });
});
