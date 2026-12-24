// CH-01 Gói bán (cấu hình bán hàng, khuôn danh sách chung K03): danh sách gói (mã, tên, loại, môn, khối, trạng thái), Tạo gói, Sửa tên và mã cũ,
// Ngừng bán / Dùng lại. Không xoá gói. Gói không có số giờ (số giờ nhập khi lập dòng đơn). Lọc, tìm, phân trang ở máy chủ.

import { useMemo, useState } from 'react';
import { ListScreen } from '../../list/ListScreen';
import { useRememberedListState } from '../../list/listMemory';
import { errorOf, useIntSetting } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import { useAccess } from '../../nav/AccessContext';
import { IconButton } from '../../ui/Button';
import { DropdownMenu } from '../../ui/Overlays';
import { PageFrame } from '../../ui/PageHeader';
import { useToast } from '../../ui/toastContext';
import { buildLeadGroupTree } from '../lead/leadGroups';
import { useLeafRows } from '../lead/useLeadData';
import { useLeadCatalogs } from '../lead/useCatalogs';
import { ActivePackageDialog, CreatePackageDialog, EditPackageDialog } from './PackageDialogs';
import {
  buildPackageConfig,
  EMPTY_PACKAGE_STATE,
  PACKAGE_GROUP_FIELD_OF,
  packageFilters,
  packageGroupFilter,
} from './packageConfig';
import {
  toServerFilters,
  usePackageGroupCounts,
  usePackagePage,
  useRefreshPackages,
  type PackageFilters,
  type PackageRow,
} from './usePackageData';

export function PackageListPage() {
  const access = useAccess();
  const toast = useToast();
  const catalogs = useLeadCatalogs();
  const refresh = useRefreshPackages();
  const pageSize = useIntSetting('list_page_size_default');
  // Soi UX Cấu hình dòng 2: khuôn danh sách chung (K03) như Chiến dịch: Filters, Favorites, Cột, phân trang ở máy chủ.
  const [state, setState] = useRememberedListState(EMPTY_PACKAGE_STATE);
  const [paging, setPaging] = useState({ key: '', page: 0 });
  const [creating, setCreating] = useState(false);
  const [editing, setEditing] = useState<PackageRow | null>(null);
  const [toggling, setToggling] = useState<PackageRow | null>(null);
  const q = useDebounced(state.search);
  const filters = packageFilters(q, state.quick);
  const serverFilters = useMemo(
    () => toServerFilters(packageFilters(q, state.quick)),
    [q, state.quick],
  );
  const pagingKey = JSON.stringify(serverFilters);
  const page = paging.key === pagingKey ? paging.page : 0;
  const size = pageSize ?? 0;
  // Group By ở máy chủ (mig 1090): chọn trường nhóm thì danh sách thành cây nhóm có số đếm; nhóm lá tải dòng khi mở.
  const groupFields = state.group.flatMap((k) =>
    PACKAGE_GROUP_FIELD_OF[k] ? [PACKAGE_GROUP_FIELD_OF[k]] : [],
  );
  const grouped = groupFields.length > 0;
  const list = usePackagePage(serverFilters, page * size, pageSize, !grouped);
  const counts = usePackageGroupCounts(serverFilters, groupFields);
  const leaves = useLeafRows<PackageRow>(
    serverFilters,
    undefined,
    pageSize,
    pagingKey,
    (message) => toast({ tone: 'danger', title: message }),
    'list_sales_packages',
  );
  const grouping = useMemo(
    () =>
      grouped && counts.data
        ? buildLeadGroupTree<PackageRow>(
            counts.data,
            groupFields,
            leaves.leaves,
            (key, spec) => leaves.more(key, spec.filters),
            packageGroupFilter,
          )
        : null,
    // groupFields suy ra từ state.group; leaves.more đổi theo bộ lọc.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [grouped, counts.data, state.group, leaves.leaves, leaves.more],
  );
  const rows: PackageRow[] = useMemo(
    () =>
      grouping
        ? grouping.tree
            .flatMap((g) => (g.children.length > 0 ? g.children : [g]))
            .flatMap((g) => g.rows)
        : (list.data?.rows ?? []),
    [grouping, list.data],
  );
  const total = grouped ? (counts.data?.total ?? 0) : (list.data?.total ?? 0);
  const active = grouped ? counts : list;
  const canCreate = access.can('CONFIG_SALES', 'TAO');
  const canEdit = access.can('CONFIG_SALES', 'SUA');
  const done = (message: string) => {
    void refresh();
    toast({ title: message });
  };
  const typeOptions = catalogs.options('PACKAGE_TYPE');
  const config = buildPackageConfig({
    catalogs,
    types: typeOptions,
    subjects: catalogs.options('SUBJECT'),
    grades: catalogs.options('PRODUCT_GRADE'),
    rowAction: (r) =>
      canEdit ? (
        <DropdownMenu
          trigger={<IconButton icon="more" label={`Thao tác: ${r.code}`} />}
          items={[
            { kind: 'action', label: 'Sửa', onSelect: () => setEditing(r) },
            {
              kind: 'action',
              label: r.is_active ? 'Ngừng' : 'Dùng lại',
              onSelect: () => setToggling(r),
            },
          ]}
        />
      ) : null,
  });
  const filtered = Object.keys(filters).some((k) => filters[k as keyof PackageFilters] !== '');

  // Bọc PageFrame như các màn Cấu hình khác (e2e khung-trang-cau-hinh: cùng lề, cùng mép phải).
  return (
    <PageFrame>
      <ListScreen
        config={config}
        state={state}
        onStateChange={setState}
        view="list"
        onViewChange={() => undefined}
        rows={rows}
        rowKey={(r) => r.id}
        rowLabel={(r) => r.code}
        rowMuted={(r) => !r.is_active}
        // Lỗi e2e goi-ban.spec:72 (23/12): đang lọc mới (giữ dòng cũ) mà hiện khung chờ thì nút «⋯» bị gỡ, menu đang mở đóng mất.
        // Gói bán không theo cơ sở nên giữ dòng cũ trong lúc lọc; chỉ lần tải đầu hiện khung chờ. Bản cho mọi màn để sau deploy (#1885).
        loading={active.isPending}
        error={active.isError ? errorOf(active.error).message : null}
        onRetry={() => void active.refetch()}
        groupTree={grouped ? grouping?.tree : undefined}
        onGroupToggle={(key, open) => {
          const spec = grouping?.specs.get(key);
          if (spec) leaves.toggle(key, spec.filters, open);
        }}
        onRefresh={() => void refresh()}
        actions={
          canCreate
            ? [{ label: 'Tạo gói', icon: 'plus', primary: true, onClick: () => setCreating(true) }]
            : []
        }
        // Chat 17:45 24/12: đang Group By thì không truyền pager (như Lead) để ô đếm ghi «N · k nhóm», không «1–0 / 79».
        pager={
          grouped
            ? undefined
            : {
                from: total === 0 ? 0 : page * size + 1,
                to: page * size + rows.length,
                total,
                ...(page > 0
                  ? { onPrev: () => setPaging({ key: pagingKey, page: page - 1 }) }
                  : {}),
                ...(page * size + rows.length < total
                  ? { onNext: () => setPaging({ key: pagingKey, page: page + 1 }) }
                  : {}),
              }
        }
        sort={null}
        onSortChange={() => undefined}
        emptyMessage={
          filtered
            ? { title: 'Không có gói nào khớp bộ lọc', hint: 'Đổi bộ lọc để xem tiếp.' }
            : {
                title: 'Chưa có gói nào',
                hint: canCreate
                  ? 'Bấm Tạo gói để thêm gói bán.'
                  : 'Gói bán do bộ phận Cấu hình bán hàng tạo sẽ hiện ở đây.',
                // UX-I01: trống lần đầu có câu bước tiếp và nút việc kế; lọc không ra thì ListScreen tự hiện «Xoá bộ lọc» (soát trạng thái trống 25/12).
                action: canCreate
                  ? { label: 'Tạo gói', onClick: () => setCreating(true) }
                  : undefined,
              }
        }
      />
      <p className="text-caption text-fg-muted">
        Mã gói theo Loại-Môn-Khối, không chứa hình thức. Giá nằm ở Bảng giá. Không xoá gói: chỉ
        Ngừng. Số giờ nhập khi lập dòng đơn, gói không có cột số giờ.
      </p>
      <CreatePackageDialog
        open={creating}
        onOpenChange={setCreating}
        types={typeOptions}
        subjects={catalogs.options('SUBJECT')}
        grades={catalogs.options('GRADE')}
        onDone={done}
      />
      <EditPackageDialog row={editing} onOpenChange={(o) => !o && setEditing(null)} onDone={done} />
      <ActivePackageDialog
        row={toggling}
        onOpenChange={(o) => !o && setToggling(null)}
        onDone={done}
      />
    </PageFrame>
  );
}
