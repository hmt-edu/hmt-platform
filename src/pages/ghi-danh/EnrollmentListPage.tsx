// GD-01 Ghi danh (danh sách, khuôn K03): nối với enrollment_list. Lọc, sắp xếp, phân trang làm ở máy chủ; chỉ giữ trang đang xem. Không có nút Tạo (ghi danh sinh từ dòng
// đơn khi tiền vào đủ cọc, R-GD-01). Bấm mã hoặc dòng để mở GD-02; dòng Chờ xếp lớp có nút «Xếp lớp» mở GD-03.
import { useMemo, useState } from 'react';
import {
  isPlainObject,
  useListMemory,
  useRememberedListState,
  useRememberedSort,
  useRememberedView,
} from '../../list/listMemory';
import { useSearchParams } from 'react-router';

import { ListScreen } from '../../list/ListScreen';
import { errorOf, useIntSetting } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import { ViewBranchChip } from '../../layout/ViewBranchChip';
import { useAccess } from '../../nav/AccessContext';
import { withViewBranch } from '../../nav/viewBranch';
import { buildLeadGroupTree } from '../lead/leadGroups';
import { useLeadCatalogs } from '../lead/useCatalogs';
import { useLeafRows } from '../lead/useLeadData';
import { useToast } from '../../ui/toastContext';
import { AssignClassDialog } from './AssignClassDialog';
import { BulkAssignDialog, type BulkAssignPick } from './BulkAssignDialog';
import { precheckLabel, precheckReason } from './bulkAssignLogic';
import { BulkActionBar } from '../../ui/Data';
import { Button } from '../../ui/Button';
import { Alert } from '../../ui/Feedback';
import type { AssignPrecheck } from './useEnrollmentData';
import { buildEnrollConfig } from './enrollConfig';
import {
  ENROLL_GROUP_FIELD_OF,
  buildEnrollFilters,
  enrollGroupFilter,
  enrollSortParam,
  initialEnrollState,
} from './enrollFilters';
import type { EnrollmentRow } from './enrollTypes';
import {
  useEnrollmentGroupCounts,
  useEnrollmentOffCount,
  useEnrollmentHoursCheckCount,
  useEnrollmentPage,
  useRefreshEnrollments,
} from './useEnrollmentData';
import { useNavigateFrom } from '../../layout/crumbTrail';

export function EnrollmentListPage() {
  const access = useAccess();
  const openFrom = useNavigateFrom();
  const refreshData = useRefreshEnrollments();
  const catalogs = useLeadCatalogs();
  const [assigning, setAssigning] = useState<string | null>(null);
  const offCount = useEnrollmentOffCount();
  const hoursCheckCount = useEnrollmentHoursCheckCount();
  const baseConfig = useMemo(
    () =>
      buildEnrollConfig(
        catalogs,
        access,
        access.can('ENROLLMENT', 'SUA') ? (r) => setAssigning(r.id) : undefined,
        offCount.data,
        hoursCheckCount.data,
      ),
    [catalogs, access, offCount.data, hoursCheckCount.data],
  );
  const statusCodes = useMemo(
    () => catalogs.filterOptions('ENROLLMENT_STATUS').map((o) => o.value),
    [catalogs],
  );
  const pageSize = useIntSetting('list_page_size_default');
  const [searchParams, setSearchParams] = useSearchParams();
  const parentOrder = searchParams.get('don');
  const parentCode = searchParams.get('ma') ?? '';
  // «Xếp thêm» từ Học sinh của lớp (Soi UX LOP-03): lớp đích và cơ sở của lớp đi theo đường dẫn.
  const targetClass = parentOrder ? null : searchParams.get('lop');
  const targetClassCode = searchParams.get('ma-lop') ?? '';
  const targetBranch = targetClass ? searchParams.get('co-so') : null;
  const [state, setState] = useRememberedListState(() =>
    initialEnrollState(searchParams.get('loc')),
  );
  const [view, setView] = useRememberedView('list');
  const [sort, setSort] = useRememberedSort();
  const [paging, setPaging] = useListMemory('paging', { key: '', page: 0 }, isPlainObject);
  // «Xếp thêm» nhiều em một lần (Soi UX LOP-03 dòng 129, mig 1063): chọn dòng, hộp «Xếp n em vào lớp», lý do em chưa xếp được ghi tại dòng.
  const canBulkAssign = targetClass !== null && access.can('ENROLLMENT', 'SUA');
  const [picked, setPicked] = useState<Map<string, BulkAssignPick>>(new Map());
  const [bulkOpen, setBulkOpen] = useState(false);
  const [bulkResult, setBulkResult] = useState<{
    assigned: number;
    failed: Map<string, AssignPrecheck>;
  } | null>(null);
  const failed = bulkResult?.failed;
  const config = useMemo(
    () =>
      failed && failed.size > 0
        ? {
            ...baseConfig,
            columns: [
              ...baseConfig.columns,
              {
                key: 'bulk_reason',
                label: 'Lý do chưa xếp được',
                locked: true,
                render: (r: EnrollmentRow) => {
                  const f = failed.get(r.id);
                  return f ? (
                    <span className="flex flex-col">
                      <span className="font-medium text-danger">{precheckLabel(f)}</span>
                      <span className="text-caption text-fg-muted">{precheckReason(f)}</span>
                    </span>
                  ) : null;
                },
              },
            ],
          }
        : baseConfig,
    [baseConfig, failed],
  );

  const debouncedSearch = useDebounced(state.search);
  // UX-K02: ô «Cơ sở đang xem» ở thanh trên là phạm vi của danh sách; mở từ một đơn thì theo đơn đó, không thu hẹp thêm.
  // Mở từ «Xếp thêm» của một lớp thì phạm vi là cơ sở của lớp đó.
  const viewBranch = parentOrder ? null : (targetBranch ?? access.branchFilter);
  const filters = useMemo(
    () =>
      withViewBranch(
        {
          ...buildEnrollFilters({ ...state, search: debouncedSearch }, statusCodes),
          // Mở từ nút số đếm «Ghi danh» của đơn hoặc phiếu thu: chỉ ghi danh của đơn đó; bỏ chip thì về danh sách chung.
          ...(parentOrder ? { order_id: parentOrder } : {}),
          // «Xếp thêm» (mig 957): chỉ ghi danh xếp được vào lớp đó theo môn, khối (cùng luật hộp Xếp lớp).
          ...(targetClass ? { fits_class_id: targetClass } : {}),
        },
        viewBranch,
      ),
    [state, debouncedSearch, statusCodes, parentOrder, targetClass, viewBranch],
  );
  const sortValue = enrollSortParam(sort);
  const pagingKey = `${JSON.stringify(filters)}|${sortValue}`;
  const page = paging.key === pagingKey ? paging.page : 0;
  const setPage = (next: number) => setPaging({ key: pagingKey, page: next });

  // Group By ở máy chủ (Kho #17, F65): chọn trường nhóm thì danh sách thành cây nhóm có số đếm; mở nhóm mới tải dòng.
  const groupFields = state.group.flatMap((k) =>
    ENROLL_GROUP_FIELD_OF[k] ? [ENROLL_GROUP_FIELD_OF[k]] : [],
  );
  const grouped = groupFields.length > 0;
  const toast = useToast();
  const list = useEnrollmentPage(filters, sortValue, page * (pageSize ?? 0), pageSize, !grouped);
  const counts = useEnrollmentGroupCounts(filters, groupFields);
  const leaves = useLeafRows<EnrollmentRow>(
    filters,
    sortValue ?? 'code_desc',
    pageSize,
    `${JSON.stringify(filters)}|${sortValue ?? ''}`,
    (message) => toast({ tone: 'danger', title: message }),
    'enrollment_list',
  );
  const grouping = useMemo(
    () =>
      grouped && counts.data
        ? buildLeadGroupTree<EnrollmentRow>(
            counts.data,
            groupFields,
            leaves.leaves,
            (key, spec) => leaves.more(key, spec.filters),
            enrollGroupFilter,
          )
        : null,
    // groupFields suy ra từ state.group.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [grouped, counts.data, state.group, leaves.leaves, leaves.more],
  );
  const rows: EnrollmentRow[] = useMemo(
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
  const selectRows = (next: Set<string>) =>
    setPicked((prev) => {
      const out = new Map<string, BulkAssignPick>();
      for (const id of next) {
        const row = rows.find((r) => r.id === id);
        const old = prev.get(id);
        if (row) out.set(id, { id, studentName: row.student_name });
        else if (old) out.set(id, old);
      }
      return out;
    });
  const picks = useMemo(() => [...picked.values()], [picked]);

  return (
    <>
      <ListScreen
        belowToolbar={
          <>
            <ViewBranchChip branchId={viewBranch} />
            {bulkResult && (
              <Alert tone={bulkResult.failed.size > 0 ? 'warning' : 'success'}>
                {bulkResult.failed.size > 0
                  ? `Đã xếp ${bulkResult.assigned} em vào lớp. ${bulkResult.failed.size} em chưa xếp được, lý do ghi ngay tại dòng.`
                  : `Đã xếp ${bulkResult.assigned} em vào lớp.`}
              </Alert>
            )}
          </>
        }
        {...(canBulkAssign
          ? {
              selected: new Set(picked.keys()),
              onSelectedChange: selectRows,
              bulk:
                view === 'list' ? (
                  <BulkActionBar count={picked.size} unit="em" onClear={() => setPicked(new Map())}>
                    <Button variant="primary" onClick={() => setBulkOpen(true)}>
                      Xếp vào lớp
                    </Button>
                  </BulkActionBar>
                ) : undefined,
            }
          : {})}
        parent={
          targetClass
            ? {
                entityLabel: 'Lớp',
                code: targetClassCode,
                childLabel: 'Xếp thêm',
                onOpenParent: () => openFrom(`/crm/lop/${targetClass}/hoc-sinh`),
                onClear: () => setSearchParams({}),
              }
            : parentOrder
              ? {
                  entityLabel: 'Đơn hàng',
                  code: parentCode,
                  childLabel: 'Ghi danh',
                  onOpenParent: () => openFrom(`/crm/don-hang/${parentOrder}`),
                  onClear: () => setSearchParams({}),
                }
              : undefined
        }
        config={config}
        state={state}
        onStateChange={setState}
        view={view}
        onViewChange={setView}
        rows={rows}
        rowKey={(r) => r.id}
        rowLabel={(r) => `${r.code} ${r.student_name}`}
        loading={active.isPending || active.isPlaceholderData}
        error={active.isError ? errorOf(active.error).message : null}
        onRetry={() => void active.refetch()}
        onRefresh={() => refreshData()}
        onRowClick={(r) => openFrom(`/crm/ghi-danh/${r.id}`)}
        pager={
          // Group By: ô đếm «N · k nhóm» của khuôn thay cho «từ–đến / tổng» (Tester 10:16 28/12: «1–0 / 1674»).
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
        groupTree={grouped ? grouping?.tree : undefined}
        onGroupToggle={(key, open) => {
          const spec = grouping?.specs.get(key);
          if (spec) leaves.toggle(key, spec.filters, open);
        }}
        sort={sort}
        onSortChange={setSort}
        emptyMessage={{
          title: 'Chưa có ghi danh nào',
          // Thư Chat 02:15 25/12: không thêm nút; câu nói rõ tạo từ màn nào.
          hint: 'Ghi danh tự sinh ở màn Phiếu thu: khi Kế toán duyệt phiếu thu đủ cọc tối thiểu, mỗi dòng đơn sinh một ghi danh. Danh sách này không có nút Tạo.',
        }}
      />
      {canBulkAssign && targetClass && bulkOpen && (
        <BulkAssignDialog
          classId={targetClass}
          picks={picks}
          open={bulkOpen}
          onClose={() => setBulkOpen(false)}
          onDone={(assigned, fails) => {
            setBulkOpen(false);
            setPicked(new Map());
            setBulkResult({ assigned, failed: new Map(fails.map((f) => [f.enrollment_id, f])) });
            void refreshData();
          }}
        />
      )}
      <AssignClassDialog
        enrollmentId={assigning}
        targetClassId={targetClass}
        onClose={() => setAssigning(null)}
      />
    </>
  );
}
