// TC-10 Phiếu chi (danh sách): khuôn K03 nối list_payment_vouchers. Lọc, phân trang làm ở máy chủ. Không có nút Tạo (R-TIEN-34).
import { withViewBranch } from '../../nav/viewBranch';
import { ViewBranchChip } from '../../layout/ViewBranchChip';
import { useMemo } from 'react';
import {
  isPlainObject,
  useListMemory,
  useRememberedListState,
  useRememberedView,
} from '../../list/listMemory';
import { useNavigateFrom } from '../../layout/crumbTrail';
import { listForbiddenOf } from '../../list/forbiddenSpec';
import { ListScreen } from '../../list/ListScreen';
import { errorOf, useIntSetting } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import { useAccess } from '../../nav/AccessContext';
import { useToast } from '../../ui/toastContext';
import { buildLeadGroupTree } from '../lead/leadGroups';
import { useLeafRows } from '../lead/useLeadData';
import { EMPTY_VOUCHER_STATE, buildVoucherConfig } from './voucherConfig';
import { VOUCHER_GROUP_FIELD_OF, buildVoucherFilters, voucherGroupFilter } from './voucherFilters';
import type { VoucherRow } from './voucherTypes';
import { useRefreshVouchers, useVoucherGroupCounts, useVoucherPage } from './useVoucherData';

export function VoucherListPage() {
  const access = useAccess();
  const openFrom = useNavigateFrom();
  const refreshData = useRefreshVouchers();
  const config = useMemo(() => buildVoucherConfig(access), [access]);
  const pageSize = useIntSetting('list_page_size_default');
  const [state, setState] = useRememberedListState(EMPTY_VOUCHER_STATE);
  const [view, setView] = useRememberedView('list');
  const [paging, setPaging] = useListMemory('paging', { key: '', page: 0 }, isPlainObject);
  const debouncedSearch = useDebounced(state.search);
  // UX-K02: ô «Cơ sở đang xem» ở thanh trên là phạm vi của danh sách (như Lead, Lớp, Ghi danh).
  const viewBranch = access.branchFilter;
  const filters = useMemo(
    () => withViewBranch(buildVoucherFilters({ ...state, search: debouncedSearch }), viewBranch),
    [state, debouncedSearch, viewBranch],
  );
  const pagingKey = JSON.stringify(filters);
  const page = paging.key === pagingKey ? paging.page : 0;
  const setPage = (next: number) => setPaging({ key: pagingKey, page: next });
  // Group By ở máy chủ (K1_nhom): chọn trường nhóm thì danh sách thành cây nhóm có số đếm; nhóm lá tải dòng khi mở.
  const toast = useToast();
  const groupFields = state.group.flatMap((k) =>
    VOUCHER_GROUP_FIELD_OF[k] ? [VOUCHER_GROUP_FIELD_OF[k]] : [],
  );
  const grouped = groupFields.length > 0;
  const list = useVoucherPage(filters, page * (pageSize ?? 0), pageSize, !grouped);
  const counts = useVoucherGroupCounts(filters, groupFields, view === 'list');
  const leaves = useLeafRows<VoucherRow>(
    filters,
    undefined,
    pageSize,
    pagingKey,
    (message) => toast({ tone: 'danger', title: message }),
    'list_payment_vouchers_grouped',
  );
  const grouping = useMemo(
    () =>
      grouped && counts.data
        ? buildLeadGroupTree<VoucherRow>(
            counts.data,
            groupFields,
            leaves.leaves,
            (key, spec) => leaves.more(key, spec.filters),
            voucherGroupFilter,
          )
        : null,
    // groupFields suy ra từ state.group; leaves.more đổi theo bộ lọc.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [grouped, counts.data, state.group, leaves.leaves, leaves.more],
  );
  const pageRows: VoucherRow[] = list.data?.rows ?? [];
  const rows: VoucherRow[] = useMemo(
    () =>
      grouping
        ? grouping.tree
            .flatMap((g) => (g.children.length > 0 ? g.children : [g]))
            .flatMap((g) => g.rows)
        : pageRows,
    // pageRows suy ra từ list.data.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [grouping, list.data],
  );
  const total = grouped ? (counts.data?.total ?? 0) : (list.data?.total ?? 0);
  const activeQuery = grouped ? counts : list;
  const errorText = activeQuery.isError ? errorOf(activeQuery.error).message : null;
  return (
    <ListScreen
      belowToolbar={<ViewBranchChip branchId={viewBranch} />}
      config={config}
      state={state}
      onStateChange={setState}
      view={view}
      onViewChange={setView}
      rows={rows}
      rowKey={(r) => r.id}
      onRowClick={(r) => openFrom(`/crm/phieu-chi/${r.id}`)}
      rowLabel={(r) => `${r.code} ${r.parent_name}`}
      loading={activeQuery.isPending || activeQuery.isPlaceholderData}
      error={errorText}
      forbidden={listForbiddenOf(activeQuery.error, 'phiếu chi', 'Kế toán')}
      onRetry={() => void activeQuery.refetch()}
      groupTree={grouped ? grouping?.tree : undefined}
      onGroupToggle={(key, open) => {
        const spec = grouping?.specs.get(key);
        if (spec) leaves.toggle(key, spec.filters, open);
      }}
      actions={[]}
      onRefresh={() => refreshData()}
      // Chat 17:45 24/12: đang Group By thì không truyền pager (như Lead) để ô đếm ghi «N · k nhóm», không «1–0 / 79».
      pager={
        grouped
          ? undefined
          : {
              from: total === 0 ? 0 : page * (pageSize ?? 0) + 1,
              to: page * (pageSize ?? 0) + rows.length,
              total,
              ...(page > 0 ? { onPrev: () => setPage(page - 1) } : {}),
              ...(page * (pageSize ?? 0) + rows.length < total
                ? { onNext: () => setPage(page + 1) }
                : {}),
            }
      }
      emptyMessage={{
        title: 'Chưa có phiếu chi nào',
        hint: 'Phiếu chi sinh khi Kế toán duyệt yêu cầu hoàn phí.',
      }}
    />
  );
}
