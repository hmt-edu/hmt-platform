// TC-14 Số dư khách hàng (danh sách): khuôn K03 nối list_customer_balances. Lọc, phân trang làm ở máy chủ. Chỉ xem.
import { withViewBranch } from '../../nav/viewBranch';
import { ViewBranchChip } from '../../layout/ViewBranchChip';
import { useMemo } from 'react';
import {
  isPlainObject,
  useListMemory,
  useRememberedListState,
  useRememberedView,
} from '../../list/listMemory';
import { ListScreen } from '../../list/ListScreen';
import { errorOf, useIntSetting } from '../../lib/db';
import { formatNumber } from '../../lib/format';
import { useDebounced } from '../../lib/useDebounced';
import { useAccess } from '../../nav/AccessContext';
import { EMPTY_BALANCE_STATE, buildBalanceConfig } from './balanceConfig';
import { buildBalanceFilters } from './balanceFilters';
import type { BalanceRow } from './balanceTypes';
import { useBalancePage, useRefreshBalances } from './useBalanceData';

export function BalanceListPage() {
  const access = useAccess();
  const refreshData = useRefreshBalances();
  const config = useMemo(() => buildBalanceConfig(access), [access]);
  const pageSize = useIntSetting('list_page_size_default');
  const [state, setState] = useRememberedListState(EMPTY_BALANCE_STATE);
  const [view, setView] = useRememberedView('list');
  const [paging, setPaging] = useListMemory('paging', { key: '', page: 0 }, isPlainObject);
  const debouncedSearch = useDebounced(state.search);
  // UX-K02: ô «Cơ sở đang xem» ở thanh trên là phạm vi của danh sách (như Lead, Lớp, Ghi danh).
  const viewBranch = access.branchFilter;
  const filters = useMemo(
    () => withViewBranch(buildBalanceFilters({ ...state, search: debouncedSearch }), viewBranch),
    [state, debouncedSearch, viewBranch],
  );
  const pagingKey = JSON.stringify(filters);
  const page = paging.key === pagingKey ? paging.page : 0;
  const setPage = (next: number) => setPaging({ key: pagingKey, page: next });
  const list = useBalancePage(filters, page * (pageSize ?? 0), pageSize);
  const rows: BalanceRow[] = list.data?.rows ?? [];
  const total = list.data?.total ?? 0;
  const errorText = list.isError ? errorOf(list.error).message : null;
  return (
    <div data-fit-root="page">
      <ListScreen
        belowToolbar={<ViewBranchChip branchId={viewBranch} />}
        config={config}
        state={state}
        onStateChange={setState}
        view={view}
        onViewChange={setView}
        rows={rows}
        rowKey={(r) => r.parent_id}
        rowLabel={(r) => `${r.parent_code} ${r.parent_name}`}
        loading={list.isPending || list.isPlaceholderData}
        error={errorText}
        onRetry={() => void list.refetch()}
        actions={[]}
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
        emptyMessage={{
          title: 'Chưa có số dư khách hàng nào',
          hint: 'Số dư sinh từ dừng học, chuyển phí hoặc số dư đầu kỳ. Các đợt đóng của đơn hàng xem ở Công nợ đơn hàng.',
        }}
      />
      {/* KT-04 (soi UX 22/12, mig 987): tổng hai phía theo bộ lọc, như dòng tổng của Công nợ. */}
      {list.data?.sum_debt !== undefined && (
        <p className="px-4 pb-3 text-caption text-fg-muted">
          Số dư nợ (theo bộ lọc): {formatNumber(list.data.sum_debt)} đ · Thu thừa:{' '}
          {formatNumber(list.data.sum_credit ?? 0)} đ
          <br />
          {/* Soi UX KT vòng hai dòng 1: không lẫn với tổng của Công nợ đơn hàng. */}
          Chỉ gồm số dư đầu kỳ, dừng học, chuyển phí. Các đợt đóng của đơn hàng xem ở Công nợ đơn
          hàng.
        </p>
      )}
    </div>
  );
}
