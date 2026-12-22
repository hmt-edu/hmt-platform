// CS-05 Phiếu nghiệp vụ (danh sách, khuôn K03, canvas CSN05): nối với list_ticket_tasks. Lọc, phân trang làm ở máy chủ; chỉ giữ trang đang xem.
import { withViewBranch } from '../../nav/viewBranch';
import { ViewBranchChip } from '../../layout/ViewBranchChip';
import { useMemo } from 'react';
import { isPlainObject, useListMemory, useRememberedListState } from '../../list/listMemory';

import { ListScreen } from '../../list/ListScreen';
import { errorOf, useIntSetting } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import { useAccess } from '../../nav/AccessContext';
import { buildTaskConfig } from './phieuConfig';
import { EMPTY_TASK_STATE, buildTaskFilters } from './phieuFilters';
import { TASK_STATUS_LABEL, TASK_TYPE_LABEL, type TaskRow } from './phieuTypes';
import { useRefreshTasks, useTaskPage } from './usePhieuData';
import { useNavigateFrom } from '../../layout/crumbTrail';

const TYPE_CODES = Object.keys(TASK_TYPE_LABEL);
const STATUS_CODES = Object.keys(TASK_STATUS_LABEL);

export function TaskListPage() {
  const access = useAccess();
  const openFrom = useNavigateFrom();
  const refreshData = useRefreshTasks();
  const config = useMemo(() => buildTaskConfig(access), [access]);
  const pageSize = useIntSetting('list_page_size_default');
  const [state, setState] = useRememberedListState(EMPTY_TASK_STATE);
  const [paging, setPaging] = useListMemory('paging', { key: '', page: 0 }, isPlainObject);
  const debouncedSearch = useDebounced(state.search);
  // UX-K02: ô «Cơ sở đang xem» ở thanh trên là phạm vi của danh sách (như Lead, Lớp, Ghi danh).
  const viewBranch = access.branchFilter;
  const filters = useMemo(
    () =>
      withViewBranch(
        buildTaskFilters({ ...state, search: debouncedSearch }, TYPE_CODES, STATUS_CODES),
        viewBranch,
      ),
    [state, debouncedSearch, viewBranch],
  );
  const pagingKey = JSON.stringify(filters);
  const page = paging.key === pagingKey ? paging.page : 0;
  const setPage = (next: number) => setPaging({ key: pagingKey, page: next });
  const list = useTaskPage(filters, page * (pageSize ?? 0), pageSize);
  const rows: TaskRow[] = list.data?.rows ?? [];
  const total = list.data?.total ?? 0;

  return (
    <ListScreen
      belowToolbar={<ViewBranchChip branchId={viewBranch} />}
      config={config}
      state={state}
      onStateChange={setState}
      view="list"
      onViewChange={() => undefined}
      rows={rows}
      rowKey={(r) => r.id}
      rowLabel={(r) => `${r.code} ${r.ticket_code}`}
      onRowClick={(r) => openFrom(`/crm/phieu-nghiep-vu/${r.id}`)}
      loading={list.isPending || list.isPlaceholderData}
      error={list.isError ? errorOf(list.error).message : null}
      onRetry={() => void list.refetch()}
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
        title: 'Chưa có phiếu nghiệp vụ nào',
        hint: 'Phiếu tạo từ ticket đề nghị có nghiệp vụ (cập nhật hồ sơ, chuyển lớp…). Nếu phân hệ Aftersale chưa bật ở cơ sở của bạn thì danh sách trống.',
      }}
    />
  );
}
