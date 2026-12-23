// Danh sách Buổi học (BUOI-01) khi bật lọc nhanh «Chưa hoàn tất»: buổi Đã chốt đã kết thúc mà giáo viên chưa hoàn tất, kèm hạn (R-GV-05) và lý do chưa Done
// (R-GIO-06). "Nhắc GV" ghi một thông báo cho giáo viên của buổi (app.remind_teacher_session); cổng giáo viên CHƯA có chỗ đọc thông báo nên nút "Nhắc GV" tạm mờ
// kèm chữ giải thích (Chat 11/11, làm sau 17/11). Hàm DB và hook useRemindTeacher giữ nguyên để bật lại khi có hộp thông báo. "Mở" sang BUOI-02.
import { useMemo, useState } from 'react';
import { isPlainObject, isViewMode, useListMemory } from '../../list/listMemory';
import { ListScreen } from '../../list/ListScreen';
import { useBulkDone } from './bulkDone';
import { buildLeadGroupTree } from '../lead/leadGroups';
import { useLeafRows } from '../lead/useLeadData';
import { useToast } from '../../ui/toastContext';
import type { ListState, ViewMode } from '../../list/types';
import { errorOf, useIntSetting } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import { ViewBranchChip } from '../../layout/ViewBranchChip';
import { useAccess } from '../../nav/AccessContext';
import { withViewBranch } from '../../nav/viewBranch';
import { buildPendingConfig } from './sessionConfig';
import { PENDING_GROUP_FIELD_OF, buildPendingFilters, pendingGroupFilter } from './sessionLogic';
import type { PendingRow } from './sessionTypes';
import { usePendingGroupCounts, usePendingPage, useRefreshSessions } from './useSessionData';
import { useNavigateFrom } from '../../layout/crumbTrail';

type Props = { state: ListState; onStateChange: (next: ListState) => void };

export function SessionPendingView({ state, onStateChange }: Props) {
  const access = useAccess();
  const refreshData = useRefreshSessions();
  const openFrom = useNavigateFrom();
  const pageSize = useIntSetting('list_page_size_default');
  const [view, setView] = useListMemory<ViewMode>('pendingView', 'list', isViewMode);
  const [paging, setPaging] = useListMemory('pendingPaging', { key: '', page: 0 }, isPlainObject);
  const debouncedSearch = useDebounced(state.search);
  // UX-K02: ô «Cơ sở đang xem» ở thanh trên là phạm vi của danh sách, cả khi lọc nhanh «Chưa hoàn tất».
  const { branchFilter } = access;
  const filters = useMemo(
    () => withViewBranch(buildPendingFilters({ ...state, search: debouncedSearch }), branchFilter),
    [state, debouncedSearch, branchFilter],
  );
  const pagingKey = JSON.stringify(filters);
  const page = paging.key === pagingKey ? paging.page : 0;
  const setPage = (next: number) => setPaging({ key: pagingKey, page: next });
  // Group By ở máy chủ: số đếm từ session_pending_group_counts, dòng tải khi mở nhóm lá (session_pending_list, không có p_sort).
  const toast = useToast();
  const groupFields = state.group.flatMap((k) =>
    PENDING_GROUP_FIELD_OF[k] ? [PENDING_GROUP_FIELD_OF[k]] : [],
  );
  const grouped = groupFields.length > 0;
  const [tick, setTick] = useState(0);
  const bulkDone = useBulkDone(() => setTick((t) => t + 1));
  const list = usePendingPage(filters, page * (pageSize ?? 0), pageSize, !grouped);
  const counts = usePendingGroupCounts(filters, groupFields);
  const leaves = useLeafRows<PendingRow>(
    filters,
    null,
    pageSize,
    `${pagingKey}|${tick}`,
    (message) => toast({ tone: 'danger', title: message }),
    'session_pending_list',
  );
  const grouping = useMemo(
    () =>
      grouped && counts.data
        ? buildLeadGroupTree<PendingRow>(
            counts.data,
            groupFields,
            leaves.leaves,
            (key, spec) => leaves.more(key, spec.filters),
            pendingGroupFilter,
          )
        : null,
    // groupFields suy ra từ state.group; leaves.more đổi theo bộ lọc.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [grouped, counts.data, state.group, leaves.leaves, leaves.more],
  );
  const rows = list.data?.rows ?? [];
  const total = grouped ? (counts.data?.total ?? 0) : (list.data?.total ?? 0);
  const activeQuery = grouped ? counts : list;
  const config = useMemo(() => buildPendingConfig(access, access.can('SESSION', 'SUA')), [access]);

  return (
    <>
      <ListScreen
        {...bulkDone.listProps}
        belowToolbar={<ViewBranchChip branchId={branchFilter} />}
        config={config}
        state={state}
        onStateChange={onStateChange}
        view={view}
        onViewChange={setView}
        rows={rows}
        rowKey={(r) => r.id}
        rowLabel={(r) => `${r.class_code} ${r.start_time}`}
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
        onRowClick={(r) => openFrom(`/crm/buoi-hoc/${r.id}`)}
        emptyMessage={{
          title: 'Không có buổi nào chưa hoàn tất',
          hint: 'Buổi đã chốt mà giáo viên chưa hoàn tất trong hạn sẽ hiện ở đây.',
        }}
      />
      {bulkDone.dialog}
    </>
  );
}
