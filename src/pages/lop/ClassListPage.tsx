// LOP-01 Lớp (danh sách, khuôn K03): tình trạng duyệt và vận hành, sĩ số, còn chỗ; lọc cơ sở, môn, khối; tìm theo mã lớp hoặc mã cũ (R-LOP-15).
// Trưởng cơ sở, CSKH, Sale chỉ thấy lớp cơ sở mình, Admin xem toàn hệ thống: phạm vi do máy chủ quyết định (app.list_classes).
// Lọc, tìm, sắp xếp, phân trang ở máy chủ. Nút Tạo lớp dẫn tới LOP-03.
import { useMemo, useState } from 'react';
import {
  isPlainObject,
  useListMemory,
  useRememberedListState,
  useRememberedSort,
  useRememberedView,
} from '../../list/listMemory';
import { useNavigate } from 'react-router';
import { KanbanBoard } from '../../list/Kanban';
import { ListScreen } from '../../list/ListScreen';
import { errorOf, useIntSetting } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import { ViewBranchChip } from '../../layout/ViewBranchChip';
import { useAccess } from '../../nav/AccessContext';
import { withViewBranch } from '../../nav/viewBranch';
import { Spinner } from '../../ui/Feedback';
import { useToast } from '../../ui/toastContext';
import { buildLeadGroupTree } from '../lead/leadGroups';
import { useLeafRows } from '../lead/useLeadData';
import {
  buildClassFilters,
  acceptClassSort,
  CLASS_GROUP_FIELD_OF,
  classOptionBranch,
  classGroupFilter,
  classSortParam,
} from './classFilters';
import { buildClassConfig, classPath, EMPTY_CLASS_STATE, NEW_CLASS_PATH } from './classConfig';
import { ClassCard } from './ClassCard';
import { classTypeOptions } from './classForm';
import type { ClassRow } from './classTypes';
import {
  KANBAN_STATUSES,
  useClassBoard,
  useClassOffCount,
  useClassCatalogs,
  useClassFormOptions,
  useClassGroupCounts,
  useClassPage,
  useRefreshClasses,
} from './useClassData';

export function ClassListPage() {
  const access = useAccess();
  const navigate = useNavigate();
  const toast = useToast();
  const refreshData = useRefreshClasses();
  const pageSize = useIntSetting('list_page_size_default');
  const catalogs = useClassCatalogs();

  const [state, setState] = useRememberedListState(EMPTY_CLASS_STATE);
  const [view, setView] = useRememberedView('list');
  const [sort, setSort] = useRememberedSort();
  const [paging, setPaging] = useListMemory('paging', { key: '', page: 0 }, isPlainObject);

  const canCreate = access.can('CLASS', 'TAO');
  const debounced = useDebounced(state.search);
  // UX-K02: ô «Cơ sở đang xem» ở thanh trên là phạm vi của danh sách (như Lead, Cơ hội, Phiếu Test).
  const { branchFilter } = access;
  const filters = useMemo(
    () => withViewBranch(buildClassFilters({ ...state, search: debounced }), branchFilter),
    [state, debounced, branchFilter],
  );
  const sortValue = classSortParam(sort?.key ?? null, sort?.direction ?? null);
  const pagingKey = `${JSON.stringify(filters)}|${sortValue}`;
  const page = paging.key === pagingKey ? paging.page : 0;
  const setPage = (next: number) => setPaging({ key: pagingKey, page: next });

  // Group By ở máy chủ (tối đa hai cấp): số đếm từ class_group_counts, dòng tải khi mở từng nhóm lá (list_classes).
  const groupFields = state.group.flatMap((k) =>
    CLASS_GROUP_FIELD_OF[k] ? [CLASS_GROUP_FIELD_OF[k]] : [],
  );
  const grouped = groupFields.length > 0;
  const [tick, setTick] = useState(0);
  const list = useClassPage(
    filters,
    sortValue,
    page * (pageSize ?? 0),
    pageSize,
    view === 'list' && !grouped,
  );
  const counts = useClassGroupCounts(filters, groupFields, view === 'list');
  const leaves = useLeafRows<ClassRow>(
    filters,
    sortValue,
    pageSize,
    `${JSON.stringify(filters)}|${sortValue}|${tick}`,
    (message) => toast({ tone: 'danger', title: message }),
    'list_classes',
  );
  const grouping = useMemo(
    () =>
      grouped && counts.data
        ? buildLeadGroupTree<ClassRow>(
            counts.data,
            groupFields,
            leaves.leaves,
            (key, spec) => leaves.more(key, spec.filters),
            classGroupFilter,
          )
        : null,
    // groupFields suy ra từ state.group; leaves.more đổi theo bộ lọc.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [grouped, counts.data, state.group, leaves.leaves, leaves.more],
  );
  // Soi UX Đào tạo dòng 6: Giáo viên, Phòng của cơ sở đang xem cho bộ lọc (một lần gọi, có cache).
  const formOptions = useClassFormOptions(classOptionBranch(branchFilter, state));
  const board = useClassBoard(filters, pageSize, view === 'kanban');
  const offCount = useClassOffCount();
  const rows = list.data?.rows ?? [];
  const total = grouped ? (counts.data?.total ?? 0) : (list.data?.total ?? 0);
  const activeQuery = grouped ? counts : list;
  const errorText = activeQuery.isError ? errorOf(activeQuery.error).message : null;

  const config = useMemo(
    () =>
      buildClassConfig({
        branches: access.allBranches.map((b) => ({ value: b.id, label: `${b.code} ${b.name}` })),
        subjects: catalogs.options('SUBJECT'),
        grades: catalogs.options('GRADE'),
        // «Lớp riêng» là Hình thức tổ chức (bộ lọc riêng), Phân loại chỉ Cơ bản/Nâng cao; giá trị cũ đã lưu vẫn lọc được (mig 775).
        types: classTypeOptions(catalogs.options('CLASS_TYPE')),
        statuses: catalogs.options('CLASS_STATUS'),
        offCount: offCount.data,
        teachers: (formOptions.data?.teachers ?? []).map((t) => ({ value: t.id, label: t.name })),
        rooms: (formOptions.data?.rooms ?? []).map((r) => ({ value: r.id, label: r.name })),
      }),
    [access, catalogs, offCount.data, formOptions.data],
  );

  return (
    <ListScreen
      belowToolbar={<ViewBranchChip branchId={branchFilter} />}
      config={config}
      state={state}
      onStateChange={setState}
      view={view}
      onViewChange={setView}
      kanban={
        board.some((q) => q.isPending) ? (
          <Spinner label="Đang tải Kanban…" />
        ) : (
          <KanbanBoard
            columns={KANBAN_STATUSES.map((code, i) => ({
              code,
              label: catalogs.name('CLASS_STATUS', code) ?? code,
              cards: board[i]?.data?.rows ?? [],
              total: board[i]?.data?.total ?? 0,
            }))}
            cardKey={(c) => c.id}
            cardLabel={(c) => c.code}
            // Soi UX LOP-01 (dao-tao dòng 3, 4): Kanban lớp chỉ để xem; thẻ không kéo, không có menu «Chuyển sang…»
            // (trước đây bày mọi cột rồi từ chối bằng toast tự tắt). Đổi tình trạng ở nút Hành động trong hồ sơ lớp.
            readOnly
            onMove={() => undefined}
            note="Đổi tình trạng duyệt bằng nút Hành động trong hồ sơ lớp (Trình, Xác nhận, Duyệt, Từ chối)."
            renderCard={(c) => <ClassCard row={c} />}
          />
        )
      }
      rows={rows}
      rowKey={(r) => r.id}
      rowLabel={(r) => r.code}
      loading={activeQuery.isPending || activeQuery.isPlaceholderData}
      error={errorText}
      onRetry={() => void activeQuery.refetch()}
      actions={
        canCreate
          ? [
              {
                label: 'Tạo lớp',
                icon: 'plus' as const,
                onClick: () => void navigate(NEW_CLASS_PATH),
              },
            ]
          : []
      }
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
      sort={sort}
      onSortChange={(next) => setSort(acceptClassSort(next))}
      onRowClick={(r) => void navigate(classPath(r.id))}
      // UX-I01: trống lần đầu có câu bước tiếp và nút việc kế; lọc không ra thì ListScreen tự hiện «Xoá bộ lọc» (soát trạng thái trống 25/12).
      emptyMessage={{
        title: 'Chưa có lớp',
        hint: canCreate
          ? 'Bấm Tạo lớp để mở lớp đầu tiên. Buổi học tự sinh khi lớp được duyệt.'
          : 'Lớp do quản lý cơ sở mở sẽ hiện ở đây.',
        action: canCreate
          ? { label: 'Tạo lớp', onClick: () => void navigate(NEW_CLASS_PATH) }
          : undefined,
      }}
    />
  );
}
