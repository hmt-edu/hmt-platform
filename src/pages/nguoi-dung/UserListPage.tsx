// QT-01 Người dùng (danh sách, khuôn K03): tài khoản nhân viên, giáo viên, trợ giảng. Chỉ Admin đã xác thực hai bước. Lọc, tìm, sắp
// xếp, phân trang ở máy chủ. Xuất (chỉ Admin, Đ45) tải CSV. Khoá, Mở khoá trong menu «⋯» ở cột Thao tác (QT-L1). Nút Tạo mở ngăn kéo QT-03; tạo xong hiện
// mật khẩu tạm một lần (K4g).
import { useMemo, useState } from 'react';
import {
  isPlainObject,
  useListMemory,
  useRememberedListState,
  useRememberedSort,
} from '../../list/listMemory';
import { useNavigate } from 'react-router';
import { IconButton } from '../../ui/Button';
import { DropdownMenu } from '../../ui/Overlays';
import { ListScreen } from '../../list/ListScreen';
import { errorOf, useDb, useIntSetting } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import { vnDayBounds } from '../../lib/vnDay';
import { useAccess } from '../../nav/AccessContext';
import { useToast } from '../../ui/toastContext';
import { downloadText, toCsv } from '../lead/csv';
import { ActionConfirmDialog, LockDialog, TempPasswordDialog } from './UserDialogs';
import { CreateUserDrawer } from './UserCreate';
import { EMPTY_USER_STATE, buildUserConfig, userPath } from './userConfig';
import { buildUserFilters, userSortParam } from './userFilters';
import type { UserRow } from './userTypes';
import { exportUsers, lockUser, unlockUser, useRefreshUsers, useUserPage } from './useUserData';

const EXPORT_COLUMNS = [
  { key: 'staff_code', label: 'Mã NV/GV/TG' },
  { key: 'display_name', label: 'Tên' },
  { key: 'login_name', label: 'Email đăng nhập' },
  { key: 'roles', label: 'Vai trò' },
  { key: 'branch', label: 'Cơ sở' },
  { key: 'status', label: 'Trạng thái' },
];

export function UserListPage() {
  const supabase = useDb();
  const access = useAccess();
  const toast = useToast();
  const navigate = useNavigate();
  const refreshData = useRefreshUsers();
  const pageSize = useIntSetting('list_page_size_default');

  const [state, setState] = useRememberedListState(EMPTY_USER_STATE);
  const [sort, setSort] = useRememberedSort();
  const [paging, setPaging] = useListMemory('paging', { key: '', page: 0 }, isPlainObject);
  const [exporting, setExporting] = useState(false);
  const [locking, setLocking] = useState<UserRow | null>(null);
  const [unlocking, setUnlocking] = useState<UserRow | null>(null);
  const [creating, setCreating] = useState(false);
  const [created, setCreated] = useState<{ password: string; name: string } | null>(null);

  const canEdit = access.can('ADMIN', 'SUA');
  const canExport = access.can('ADMIN', 'XUAT');

  const debounced = useDebounced(state.search);
  const filters = useMemo(
    () => buildUserFilters({ ...state, search: debounced }),
    [state, debounced],
  );
  const sortValue = userSortParam(sort?.key ?? null, sort?.direction ?? null);
  const pagingKey = `${JSON.stringify(filters)}|${sortValue}`;
  const page = paging.key === pagingKey ? paging.page : 0;
  const setPage = (next: number) => setPaging({ key: pagingKey, page: next });

  const list = useUserPage(filters, sortValue, page * (pageSize ?? 0), pageSize, true);
  const rows = list.data?.rows ?? [];
  const total = list.data?.total ?? 0;
  const errorText = list.isError ? errorOf(list.error).message : null;

  const config = useMemo(
    () =>
      buildUserConfig(
        access.allRoles,
        access.allBranches.map((b) => ({ id: b.id, label: `${b.code} ${b.name}` })),
        (row) =>
          // QT-L1 (soi UX 22/12): Khoá, Mở khoá vào menu «⋯» ở cột Thao tác cuối, không để nút trên dòng (bấm nhầm khi định mở hồ sơ).
          // Chọn xong vẫn qua hộp xác nhận nêu tên tài khoản.
          canEdit ? (
            <DropdownMenu
              trigger={<IconButton icon="more" label={`Thao tác: ${row.display_name}`} />}
              items={[
                row.is_locked
                  ? { kind: 'action', label: 'Mở khoá', onSelect: () => setUnlocking(row) }
                  : { kind: 'action', label: 'Khoá', onSelect: () => setLocking(row) },
              ]}
            />
          ) : null,
      ),
    [access, canEdit],
  );

  async function exportFile() {
    if (exporting) return;
    setExporting(true);
    try {
      const result = await exportUsers(supabase, filters);
      downloadText(`nguoi-dung-${vnDayBounds().dateKey}.csv`, toCsv(result.rows, EXPORT_COLUMNS));
      toast(
        result.truncated
          ? {
              tone: 'warning',
              title: `Đã xuất ${result.exported} trên ${result.total} dòng (quá giới hạn mỗi lần xuất). Thêm bộ lọc để xuất phần còn lại.`,
            }
          : { title: `Đã xuất ${result.exported} dòng.` },
      );
    } catch (e) {
      toast({ tone: 'danger', title: errorOf(e).message });
    } finally {
      setExporting(false);
    }
  }

  const done = (message: string) => {
    void refreshData();
    toast({ title: message });
  };

  return (
    <>
      <ListScreen
        config={config}
        state={state}
        onStateChange={setState}
        view="list"
        onViewChange={() => undefined}
        rows={rows}
        rowKey={(r) => r.id}
        rowLabel={(r) => r.display_name}
        loading={list.isPending || list.isPlaceholderData}
        error={errorText}
        onRetry={() => void list.refetch()}
        actions={[
          ...(canEdit
            ? [{ label: 'Tạo người dùng', icon: 'plus' as const, onClick: () => setCreating(true) }]
            : []),
          ...(canExport
            ? [
                {
                  label: 'Xuất',
                  icon: 'download' as const,
                  onClick: () => void exportFile(),
                  loading: exporting,
                },
              ]
            : []),
        ]}
        onRefresh={() => refreshData()}
        pager={{
          from: total === 0 ? 0 : page * (pageSize ?? 0) + 1,
          to: page * (pageSize ?? 0) + rows.length,
          total,
          ...(page > 0 ? { onPrev: () => setPage(page - 1) } : {}),
          ...(page * (pageSize ?? 0) + rows.length < total
            ? { onNext: () => setPage(page + 1) }
            : {}),
        }}
        sort={sort}
        onSortChange={(next) => setSort(next?.key === 'last_login' ? next : null)}
        onRowClick={(r) => void navigate(userPath(r.id))}
        // UX-I01: trống lần đầu có câu bước tiếp và nút việc kế; lọc không ra thì ListScreen tự hiện «Xoá bộ lọc» (soát trạng thái trống 25/12).
        emptyMessage={{
          title: 'Chưa có người dùng',
          hint: canEdit
            ? 'Bấm Tạo người dùng để cấp tài khoản cho nhân viên.'
            : 'Tài khoản nhân viên do Admin tạo sẽ hiện ở đây.',
          action: canEdit
            ? { label: 'Tạo người dùng', onClick: () => setCreating(true) }
            : undefined,
        }}
      />
      <CreateUserDrawer
        open={creating}
        onOpenChange={setCreating}
        roles={access.allRoles.filter((r) => r.code !== 'STUDENT')}
        branches={access.allBranches.map((b) => ({ code: b.code, label: `${b.code} ${b.name}` }))}
        defaultBranch={access.allBranches[0]?.code ?? ''}
        onCreated={(password, name) => {
          void refreshData();
          setCreated({ password, name });
        }}
      />
      <TempPasswordDialog
        password={created?.password ?? null}
        name={created?.name ?? ''}
        onClose={() => setCreated(null)}
      />
      <LockDialog
        open={locking !== null}
        onOpenChange={(open) => !open && setLocking(null)}
        name={locking?.display_name ?? ''}
        onLock={(reason) => lockUser(supabase, locking?.id ?? '', reason)}
        onDone={() => done(`Đã khoá ${locking?.display_name ?? 'tài khoản'}.`)}
      />
      <ActionConfirmDialog
        open={unlocking !== null}
        onOpenChange={(open) => !open && setUnlocking(null)}
        name={unlocking?.display_name ?? ''}
        title="Mở khoá tài khoản"
        description="Người này đăng nhập lại được bằng mật khẩu hiện có."
        confirmLabel="Mở khoá"
        onConfirm={() => unlockUser(supabase, unlocking?.id ?? '')}
        onDone={() => done(`Đã mở khoá ${unlocking?.display_name ?? 'tài khoản'}.`)}
      />
    </>
  );
}
