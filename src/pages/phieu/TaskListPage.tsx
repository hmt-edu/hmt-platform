// CS-05 Phiếu nghiệp vụ (danh sách, khuôn K03, canvas CSN05): nối với list_ticket_tasks. Lọc, phân trang làm ở máy chủ; chỉ giữ trang đang xem.
import { withViewBranch } from '../../nav/viewBranch';
import { ViewBranchChip } from '../../layout/ViewBranchChip';
import { useMemo, useState } from 'react';
import { isPlainObject, useListMemory, useRememberedListState } from '../../list/listMemory';

import { ListScreen } from '../../list/ListScreen';
import { errorOf, useIntSetting } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import { useAccess } from '../../nav/AccessContext';
import { buildTaskConfig } from './phieuConfig';
import {
  EMPTY_TASK_STATE,
  TASK_GROUP_FIELD_OF,
  buildTaskFilters,
  taskGroupFilter,
} from './phieuFilters';
import { TASK_STATUS_LABEL, TASK_TYPE_LABEL, type TaskRow } from './phieuTypes';
import { useRefreshTasks, useTaskGroupCounts, useTaskPage } from './usePhieuData';
import { buildLeadGroupTree } from '../lead/leadGroups';
import { useLeafRows } from '../lead/useLeadData';
import { useToast } from '../../ui/toastContext';
import { useNavigateFrom } from '../../layout/crumbTrail';

const TYPE_CODES = Object.keys(TASK_TYPE_LABEL);
const STATUS_CODES = Object.keys(TASK_STATUS_LABEL);

export function TaskListPage() {
  const access = useAccess();
  const openFrom = useNavigateFrom();
  const toast = useToast();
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
  // Group By ở máy chủ (mig 964, tối đa hai cấp): số đếm từ ticket_task_group_counts, dòng tải khi mở từng nhóm lá (list_ticket_tasks).
  const groupFields = state.group.flatMap((k) =>
    TASK_GROUP_FIELD_OF[k] ? [TASK_GROUP_FIELD_OF[k]] : [],
  );
  const grouped = groupFields.length > 0;
  const [tick, setTick] = useState(0);
  const list = useTaskPage(filters, page * (pageSize ?? 0), grouped ? null : pageSize);
  const counts = useTaskGroupCounts(filters, groupFields, grouped);
  const leaves = useLeafRows<TaskRow>(
    filters,
    null,
    pageSize,
    `${JSON.stringify(filters)}|${tick}`,
    (message) => toast({ tone: 'danger', title: message }),
    'list_ticket_tasks',
  );
  const grouping = useMemo(
    () =>
      grouped && counts.data
        ? buildLeadGroupTree<TaskRow>(
            counts.data,
            groupFields,
            leaves.leaves,
            (key, spec) => leaves.more(key, spec.filters),
            taskGroupFilter,
          )
        : null,
    // groupFields suy ra từ state.group; leaves.more đổi theo bộ lọc.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [grouped, counts.data, state.group, leaves.leaves, leaves.more],
  );
  const rows: TaskRow[] = list.data?.rows ?? [];
  const total = grouped ? (counts.data?.total ?? 0) : (list.data?.total ?? 0);
  const activeQuery = grouped ? counts : list;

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
      loading={activeQuery.isPending || activeQuery.isPlaceholderData}
      error={activeQuery.isError ? errorOf(activeQuery.error).message : null}
      onRetry={() => void activeQuery.refetch()}
      onRefresh={() => {
        setTick((t) => t + 1);
        void refreshData();
      }}
      groupTree={grouping?.tree}
      onGroupToggle={(key, open) => {
        const spec = grouping?.specs.get(key);
        if (spec) leaves.toggle(key, spec.filters, open);
      }}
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
        title: 'Chưa có phiếu nghiệp vụ nào',
        hint: 'Phiếu tạo từ ticket đề nghị có nghiệp vụ (cập nhật hồ sơ, chuyển lớp…). Nếu phân hệ Aftersale chưa bật ở cơ sở của bạn thì danh sách trống.',
      }}
    />
  );
}
