// TS-01 Lead (danh sách) và TS-01b (Kanban): khuôn K1 và K2 nối với các hàm Lead trong cơ sở dữ liệu.
// Lọc, sắp xếp, phân trang, Group By, số đếm Kanban đều tính ở máy chủ; trình duyệt chỉ giữ trang đang xem.
// Nút Tạo, Nhập và dấu "+" ở cột C1 hiện cho ai có quyền Lead · Tạo (Tạo mở màn Tạo, P3c-2; Nhập mở hộp TS-04, P3f; CSKH nhập được).
import { useSearchParams } from 'react-router';
import { useMemo, useRef, useState } from 'react';
import {
  isPlainObject,
  useListMemory,
  useRememberedListState,
  useRememberedSort,
  useRememberedView,
} from '../../list/listMemory';
import { AssignDialog } from '../../features/assign/AssignDialog';
import { assignRecords } from '../../features/assign/assignApi';
import { assignSummary } from '../../features/assign/assignStage';
import { KanbanBoard } from '../../list/Kanban';
import { freeMoveRule } from '../../list/kanbanLogic';
import { ListScreen } from '../../list/ListScreen';
import { groupDateLevelsParam } from '../../list/state';
import { errorOf, useDb, useIntSetting } from '../../lib/db';
import { formatDateTime, formatNumber } from '../../lib/format';
import { useDebounced } from '../../lib/useDebounced';
import { vnDayBounds } from '../../lib/vnDay';
import { ViewBranchChip } from '../../layout/ViewBranchChip';
import { branchAwareEmpty } from '../../nav/branchEmpty';
import { useAccess } from '../../nav/AccessContext';
import { useBranchSelection } from '../../nav/useBranchSelection';
import { withViewBranch } from '../../nav/viewBranch';
import { Button } from '../../ui/Button';
import { BulkActionBar, Code, Tag } from '../../ui/Data';
import { Avatar, Spinner } from '../../ui/Feedback';
import { useToast } from '../../ui/toastContext';
import { ImportLeadsDialog } from './ImportLeadsDialog';
import { importSummary } from './importMapping';
import { downloadText, toCsv, visibleCsvColumns, withCode } from './csv';
import { buildLeadGroupTree, collectGroupRows } from './leadGroups';
import { useStaffFilterOptions } from '../../features/assign/useRecordStaff';
import { EMPTY_LEAD_STATE, LEAD_EXPORT_KEYS, buildLeadConfig } from './leadConfig';
import {
  GROUP_FIELD_OF,
  buildLeadFilters,
  leadGroupFilter,
  mergeLeadFilters,
  nextSort,
  sortParam,
} from './leadFilters';
import { appointmentTag, formatPhone, leadTitle } from './leadFormat';
import type { BoardCard, BoardColumn, LeadRow } from './leadTypes';
import { useLeadCatalogs } from './useCatalogs';
import { importBatchOption } from './importBatch';
import { LeadStageDialog } from './LeadStageDialog';
import { ConfirmDialog } from '../../ui/Dialogs';
import { Radio } from '../../ui/Field';
import { exportCount } from './exportCount';
import { BulkCancelLeadDialog, RestoreLeadDialog } from './BulkLeadDialogs';
import { CancelLeadDialog } from './CancelLeadDialog';
import {
  BACK_TO_FIRST_BLOCKED,
  blocksBackToFirst,
  canRestore,
  selectableSubstages,
} from './leadStage';
import {
  changeLeadStage,
  exportLeads,
  useLeadImportBatches,
  useGroupCounts,
  useLeadBoard,
  useLeadCancelOptions,
  useLeadPage,
  useLeafRows,
  useRefreshLeads,
} from './useLeadData';
import { useNavigateFrom } from '../../layout/crumbTrail';
import { FromLink } from '../../layout/FromLink';

const NOTE =
  'Lead kéo thả tự do hai chiều giữa C1–C4, mọi lần đổi đều ghi lịch sử. C4D do hệ thống tự gắn khi tạo cơ hội thành công.';

/** Giai đoạn con do hệ thống gắn (R-CRM-09): đã rời khỏi thì không đặt lại bằng tay, nên không có Hoàn tác. */

const BAR_SEGMENTS = [
  { key: 'upcoming', label: 'Sắp tới', tone: 'success' },
  { key: 'today', label: 'Hôm nay', tone: 'warning' },
  { key: 'overdue', label: 'Quá hạn', tone: 'danger' },
  { key: 'none', label: 'Chưa có lịch', tone: 'neutral' },
] as const;

export function LeadListPage() {
  const supabase = useDb();
  const openFrom = useNavigateFrom();
  const access = useAccess();
  const toast = useToast();
  const refreshData = useRefreshLeads();
  const catalogs = useLeadCatalogs();
  const pageSize = useIntSetting('list_page_size_default');
  const maxPage = useIntSetting('list_page_size_max');
  const cardsPerColumn = useIntSetting('kanban_cards_per_column');
  const groupMaxLevels = useIntSetting('list_group_by_max_levels');

  // Mở từ ô «Lead gắn» của màn Chiến dịch (Soi UX 2, khung SOI2_TS08): lọc sẵn theo Campaign, bỏ chip thì về danh sách chung.
  const [params] = useSearchParams();
  const fromCampaign = params.get('campaign');
  const [state, setState] = useRememberedListState(() =>
    fromCampaign
      ? {
          ...EMPTY_LEAD_STATE,
          conditions: [{ id: 'campaign', field: 'campaign', op: 'eq', value: fromCampaign }],
        }
      : EMPTY_LEAD_STATE,
  );
  const trash = (state.quick.status ?? []).includes('trash');
  const batches = useLeadImportBatches().data;
  const importBatches = useMemo(() => batches?.map(importBatchOption), [batches]);
  const staff = useStaffFilterOptions('LEAD');
  const config = useMemo(
    () => ({
      ...buildLeadConfig(catalogs, access, { trash, importBatches, staff }),
      maxGroupLevels: groupMaxLevels ?? undefined,
    }),
    [catalogs, access, trash, importBatches, staff, groupMaxLevels],
  );
  const cancelOptions = useLeadCancelOptions().data;
  const [bulkAction, setBulkAction] = useState<'cancel' | 'restore' | null>(null);
  const [view, setView] = useRememberedView('list');
  const [sort, setSort] = useRememberedSort();
  // Đổi ô «Cơ sở đang xem» thì bỏ chọn hết.
  // Mã và cơ sở của các dòng đã chọn (hộp Giao nêu mã dù đổi trang hay nhóm); cập nhật khi chọn.
  const { selected, setSelected, selectedInfo, setSelectedInfo } = useBranchSelection<{
    code: string;
    branch: string;
  }>(access.branchFilter);
  // Trang và số thẻ Kanban đã tải thêm gắn với bộ lọc: đổi bộ lọc hay sắp xếp thì về trang đầu (không cần effect).
  const [paging, setPaging] = useListMemory('paging', { key: '', page: 0, more: 0 }, isPlainObject);
  const [assignOpen, setAssignOpen] = useState(false);
  const [importOpen, setImportOpen] = useState(false);
  const [exporting, setExporting] = useState(false);
  // Soi UX 22/12 (TS-L9 dòng 27): bấm «Xuất» là tải ngay cả kho SĐT; nay hỏi lại phạm vi, số dòng, số cột trước.
  const [exportOpen, setExportOpen] = useState(false);
  // Soi UX 22/12 (TS-01 dòng 27, mig 1039): có dòng đã chọn thì hộp Xuất cho chọn «chỉ dòng đã chọn» (mặc định, ít SĐT hơn).
  const [exportScope, setExportScope] = useState<'filter' | 'selected'>('filter');
  const [tick, setTick] = useState(0);
  const moving = useRef(false);
  // Thẻ đang chờ chọn nhóm con của giai đoạn đích (R-CRM-41).
  const [stageMove, setStageMove] = useState<{
    card: BoardCard;
    from: string;
    to: string;
    fromName: string;
  } | null>(null);

  const debouncedSearch = useDebounced(state.search);
  const { branchFilter } = access;
  const filters = useMemo(
    () => withViewBranch(buildLeadFilters({ ...state, search: debouncedSearch }), branchFilter),
    [state, debouncedSearch, branchFilter],
  );
  const filtersKey = JSON.stringify(filters);
  const sortValue = sortParam(sort);
  const groupFields = state.group.flatMap((k) => (GROUP_FIELD_OF[k] ? [GROUP_FIELD_OF[k]] : []));
  const grouped = groupFields.length > 0;

  const pagingKey = `${filtersKey}|${sortValue}`;
  const current = paging.key === pagingKey ? paging : { key: pagingKey, page: 0, more: 0 };
  const page = current.page;
  const moreCards = current.more;
  const setPage = (next: number) => setPaging({ ...current, page: next });

  const list = useLeadPage(
    filters,
    sortValue,
    page * (pageSize ?? 0),
    pageSize,
    view === 'list' && !grouped,
  );
  const dateLevels = useMemo(() => groupDateLevelsParam(config, state), [config, state]);
  const counts = useGroupCounts(filters, groupFields, view === 'list', dateLevels);
  const cardLimit =
    cardsPerColumn === null
      ? null
      : // Rà dữ liệu thật 23/12: «Xem thêm» nạp thẳng tới trần một cột (list_page_size_max), không 20 thẻ mỗi lần.
        moreCards > 0
        ? (maxPage ?? cardsPerColumn)
        : Math.min(cardsPerColumn, maxPage ?? cardsPerColumn);
  const board = useLeadBoard(filters, cardLimit, view === 'kanban');
  const leaves = useLeafRows(
    filters,
    sortValue,
    pageSize,
    `${filtersKey}|${sortValue}|${tick}`,
    (message) => toast({ tone: 'danger', title: message }),
    undefined,
    undefined,
    mergeLeadFilters,
  );

  // Nhóm: số đếm từ máy chủ, dòng tải khi mở từng nhóm lá.
  const grouping = useMemo(
    () =>
      grouped && counts.data
        ? buildLeadGroupTree(
            counts.data,
            groupFields,
            leaves.leaves,
            (key, spec) => leaves.more(key, spec.filters),
            leadGroupFilter(dateLevels),
          )
        : null,
    // groupFields suy ra từ state.group; leaves.more đổi theo bộ lọc.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [grouped, counts.data, state.group, dateLevels, leaves.leaves, leaves.more],
  );

  const listRows: LeadRow[] = useMemo(
    () => (grouping ? collectGroupRows(grouping.tree) : (list.data?.rows ?? [])),
    [grouping, list.data],
  );

  const select = (next: Set<string>) => {
    setSelected(next);
    setSelectedInfo((prev) => {
      const info = new Map<string, { code: string; branch: string }>();
      for (const id of next) {
        const row = listRows.find((r) => r.id === id);
        const old = prev.get(id);
        if (row) info.set(id, { code: row.code, branch: row.branch_code });
        else if (old) info.set(id, old);
      }
      return info;
    });
  };

  const total = grouped ? (counts.data?.total ?? 0) : (list.data?.total ?? 0);
  const activeQuery = view === 'kanban' ? board : grouped ? counts : list;
  const errorText = activeQuery.isError ? errorOf(activeQuery.error).message : null;

  // Số dòng sẽ xuất: tổng theo bộ lọc của kiểu xem đang mở; số cột: các cột đang hiện có trong file.
  const matchTotal =
    view === 'kanban' ? (board.data ?? []).reduce((sum, c) => sum + (c.total ?? 0), 0) : total;
  // Hàm xuất cắt theo tham số export_max_rows (mig 902): hộp nói đúng số dòng sẽ có trong file (Tester 19:08).
  const exportMax = useIntSetting('export_max_rows');
  const exportSelected = exportScope === 'selected' && selected.size > 0;
  const filterExport = exportCount(matchTotal, exportMax);
  const exportTotal = exportSelected ? selected.size : filterExport.rows;
  const exportCapped = !exportSelected && filterExport.capped;
  const exportColumns = visibleCsvColumns(config, state, LEAD_EXPORT_KEYS).length;

  const refresh = () => {
    setTick((t) => t + 1);
    void refreshData();
  };

  async function exportFile() {
    if (exporting) return;
    setExporting(true);
    try {
      // «Chỉ dòng đã chọn»: máy chủ vẫn kiểm phạm vi từng dòng và bộ lọc đang áp (mig 1039).
      const result = await exportLeads(
        supabase,
        exportSelected ? { ...filters, ids: [...selected] } : filters,
        sortValue,
      );
      const rows = result.rows.map((r) => {
        // Như ô Stage trên bảng: lead đã gộp, đã huỷ hiện nhãn đó thay cho giai đoạn.
        const gone =
          r.record_status === 'DA_GOP' ? 'Đã gộp' : r.record_status === 'DA_HUY' ? 'Đã huỷ' : null;
        return {
          ...r,
          // Ghép mã và tên như trên bảng («C1 Tên giai đoạn»).
          stage: gone ?? withCode(r.stage_code, r.stage),
          substage: withCode(r.substage_code, r.substage),
          next_appointment_at: r.next_appointment_at
            ? formatDateTime(String(r.next_appointment_at))
            : '',
          created_at: formatDateTime(String(r.created_at)),
        };
      });
      downloadText(
        `lead-${vnDayBounds().dateKey}.csv`,
        toCsv(rows, visibleCsvColumns(config, state, LEAD_EXPORT_KEYS)),
      );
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
      setExportOpen(false);
    }
  }

  // Chuyển thẻ (kéo thả hoặc menu ⋮): giai đoạn có nhóm con chọn tay thì hỏi nhóm con trước (R-CRM-41), không thì đổi luôn.
  function requestMove(card: BoardCard, from: string, to: string, fromName: string) {
    if (moving.current) return;
    if (from === to) return;
    if (blocksBackToFirst(from, to, card.has_opportunity === true)) {
      toast({ tone: 'danger', title: BACK_TO_FIRST_BLOCKED });
      return;
    }
    if (selectableSubstages(catalogs, to).length > 0) setStageMove({ card, from, to, fromName });
    else void moveCard(card, from, to, fromName, null);
  }

  async function moveCard(
    card: BoardCard,
    from: string,
    to: string,
    fromName: string,
    substage: string | null,
    throwOnError = false,
  ) {
    if (moving.current) return;
    moving.current = true;
    const previousSubstage = card.substage_code;
    try {
      // Nhóm con do người dùng chọn (R-CRM-41); C4D không bao giờ do người đặt (R-CRM-09).
      await changeLeadStage(supabase, card.id, to, substage);
      refresh();
      const canUndo = canRestore(catalogs, from, previousSubstage);
      toast({
        title: `Đã chuyển ${card.code} sang ${to}.`,
        ...(canUndo
          ? {
              action: {
                label: 'Hoàn tác',
                onClick: () => {
                  void changeLeadStage(supabase, card.id, from, previousSubstage, {
                    stage: to,
                    substage,
                  })
                    .then(() => {
                      refresh();
                      toast({ title: `Đã hoàn tác, ${card.code} về ${fromName}.` });
                    })
                    .catch((e: unknown) =>
                      toast({
                        tone: 'danger',
                        title: errorOf(e).message,
                      }),
                    );
                },
              },
            }
          : {}),
      });
    } catch (e) {
      if (throwOnError) throw e;
      toast({ tone: 'danger', title: errorOf(e).message });
    } finally {
      moving.current = false;
    }
  }

  const toggleAppointment = (key: string) => {
    const current = state.quick.appt ?? [];
    const next = current.includes(key) ? current.filter((v) => v !== key) : [...current, key];
    const quick = { ...state.quick };
    if (next.length === 0) delete quick.appt;
    else quick.appt = next;
    setState({ ...state, quick });
  };

  const columns = (board.data ?? []).map((c: BoardColumn) => ({
    code: c.stage_code,
    label: `${c.stage_code} ${c.name}`,
    cards: c.rows,
    total: c.total,
  }));
  const shownCards = columns.reduce((sum, c) => sum + c.cards.length, 0);
  const boardTotal = columns.reduce((sum, c) => sum + (c.total ?? 0), 0);

  const selectedCodes = [...selectedInfo.values()].map((i) => i.code);
  const selectedBranches = [...selectedInfo.values()].map((i) => i.branch);

  const canExport = access.can('LEAD', 'XUAT');
  const canAssign = access.can('LEAD', 'GIAO_VIEC');
  const canCreate = access.can('LEAD', 'TAO');

  return (
    <>
      <ListScreen
        belowToolbar={<ViewBranchChip branchId={branchFilter} />}
        config={config}
        state={state}
        onStateChange={setState}
        view={view}
        onViewChange={setView}
        rows={listRows}
        rowKey={(r) => r.id}
        rowLabel={(r) => `${r.code} ${r.parent_name}`}
        loading={
          view === 'kanban'
            ? board.isPending
            : activeQuery.isPending || activeQuery.isPlaceholderData
        }
        error={errorText}
        onRetry={() => void activeQuery.refetch()}
        actions={[
          ...(canCreate
            ? [
                {
                  label: 'Tạo',
                  icon: 'plus' as const,
                  primary: true,
                  onClick: () => openFrom('/crm/lead/moi'),
                },
              ]
            : []),
          ...(canCreate
            ? [
                {
                  label: 'Nhập',
                  icon: 'upload' as const,
                  onClick: () => setImportOpen(true),
                },
              ]
            : []),
          ...(canExport
            ? [
                {
                  label: 'Xuất',
                  icon: 'download' as const,
                  onClick: () => {
                    setExportScope(selected.size > 0 ? 'selected' : 'filter');
                    setExportOpen(true);
                  },
                  loading: exporting,
                },
              ]
            : []),
        ]}
        onRefresh={refresh}
        pager={
          view === 'kanban'
            ? {
                from: shownCards === 0 ? 0 : 1,
                to: shownCards,
                total: boardTotal,
                cards: true as const,
              }
            : grouped
              ? undefined
              : {
                  from: total === 0 ? 0 : page * (pageSize ?? 0) + 1,
                  to: page * (pageSize ?? 0) + listRows.length,
                  total,
                  ...(page > 0 ? { onPrev: () => setPage(page - 1) } : {}),
                  ...(page * (pageSize ?? 0) + listRows.length < total
                    ? { onNext: () => setPage(page + 1) }
                    : {}),
                }
        }
        sort={sort}
        onSortChange={(next) => setSort(nextSort(next))}
        selected={selected}
        onSelectedChange={select}
        bulk={
          view === 'list' ? (
            <BulkActionBar count={selected.size} onClear={() => select(new Set())}>
              {canAssign && (
                <Button icon="user" onClick={() => setAssignOpen(true)}>
                  Assign
                </Button>
              )}
              {/* Phạm vi hẹp (Tư vấn) chỉ huỷ từng cái. */}
              {!trash &&
                (cancelOptions?.bulk || (cancelOptions?.single && selected.size === 1)) && (
                  <Button variant="danger" icon="trash" onClick={() => setBulkAction('cancel')}>
                    Huỷ
                  </Button>
                )}
              {trash && cancelOptions?.restore && (
                <Button icon="refresh" onClick={() => setBulkAction('restore')}>
                  Khôi phục
                </Button>
              )}
            </BulkActionBar>
          ) : undefined
        }
        emptyMessage={branchAwareEmpty(
          // UX-I01: trống lần đầu phải nói bước tiếp và có nút (soát trạng thái trống 25/12).
          {
            title: 'Chưa có lead',
            hint: canCreate
              ? 'Bấm Tạo lead để ghi một lead, hoặc bấm Nhập để nạp nhiều lead từ file.'
              : 'Lead do sale tạo hoặc nhập từ file sẽ hiện ở đây.',
            action: canCreate
              ? { label: 'Tạo lead', onClick: () => openFrom('/crm/lead/moi') }
              : undefined,
          },
          'lead',
          access.branchFilter,
          access.pickableBranches,
          access.setSelectedBranch,
        )}
        groupTree={grouping?.tree}
        onGroupToggle={(key, open) => {
          const spec = grouping?.specs.get(key);
          if (spec) leaves.toggle(key, spec.filters, open);
        }}
        rowMuted={(r) => r.record_status !== 'DANG_DUNG'}
        onRowClick={(r) => openFrom(`/crm/lead/${r.id}`)}
        kanban={
          board.isPending ? (
            <Spinner label="Đang tải Kanban…" />
          ) : (
            <KanbanBoard
              columns={columns}
              cardKey={(c) => c.id}
              cardLabel={(c) => c.code}
              rule={freeMoveRule()}
              bar={{
                segments: BAR_SEGMENTS.map((s) => ({ ...s })),
                of: (c) => {
                  const tag = appointmentTag(c.next_appointment_at);
                  return tag.tone === 'danger'
                    ? 'overdue'
                    : tag.tone === 'warning'
                      ? 'today'
                      : tag.tone === 'success'
                        ? 'upcoming'
                        : 'none';
                },
                counts: (code) => {
                  const bar = board.data?.find((c) => c.stage_code === code)?.bar;
                  return bar
                    ? { upcoming: bar.ok, today: bar.today, overdue: bar.overdue, none: bar.none }
                    : undefined;
                },
              }}
              barActive={state.quick.appt ?? []}
              onBarSelect={toggleAppointment}
              onMove={(card, from, to) =>
                requestMove(card, from, to, columns.find((c) => c.code === from)?.label ?? from)
              }
              onBlocked={(reason) => toast({ tone: 'warning', title: reason })}
              onLoadMore={() => setPaging({ ...current, more: moreCards + 1 })}
              loadCap={maxPage}
              onOpenColumn={(code) => {
                // Cột quá trần: mở danh sách lọc sẵn Stage này (danh sách có phân trang đủ).
                setState({ ...state, quick: { ...state.quick, stage: [code] } });
                setView('list');
              }}
              {...(canCreate
                ? {
                    onAdd: () => openFrom('/crm/lead/moi'),
                    // Lead mới luôn bắt đầu ở C1 (R-CRM-39): dấu "+" chỉ ở cột đầu.
                    showAdd: (code: string) => code === columns[0]?.code,
                  }
                : {})}
              note={NOTE}
              renderCard={(c) => <LeadCard card={c} catalogs={catalogs} />}
            />
          )
        }
      />
      {stageMove && (
        <LeadStageDialog
          open
          onOpenChange={(open) => !open && setStageMove(null)}
          // Soi UX 22/12 (TS-L9 dòng 13): có tên phụ huynh, học sinh để nhận ra thẻ kéo nhầm.
          subtitle={[
            stageMove.card.code,
            stageMove.card.parent_name,
            stageMove.card.student_name,
            `đang ở ${stageMove.fromName}`,
          ]
            .filter(Boolean)
            .join(' · ')}
          stageLabel={columns.find((c) => c.code === stageMove.to)?.label ?? stageMove.to}
          stageCode={stageMove.to}
          options={selectableSubstages(catalogs, stageMove.to)}
          onSubmit={(substage) =>
            moveCard(
              stageMove.card,
              stageMove.from,
              stageMove.to,
              stageMove.fromName,
              substage,
              true,
            )
          }
        />
      )}
      {bulkAction === 'cancel' &&
        (cancelOptions?.bulk ? (
          <BulkCancelLeadDialog
            ids={[...selected]}
            max={cancelOptions.bulk_max}
            onClose={() => setBulkAction(null)}
            onDone={(r) => {
              select(new Set());
              refresh();
              if (r.skipped.length === 0) toast({ title: `Đã huỷ ${r.done} lead.` });
            }}
          />
        ) : (
          <CancelLeadDialog
            leadId={[...selected][0] ?? ''}
            summary={selectedCodes.join(', ')}
            open
            onClose={() => setBulkAction(null)}
            onCancelled={() => {
              select(new Set());
              refresh();
              toast({ title: 'Đã huỷ lead nhập nhầm.' });
            }}
          />
        ))}
      {bulkAction === 'restore' && (
        <RestoreLeadDialog
          ids={[...selected]}
          onClose={() => setBulkAction(null)}
          onDone={(r) => {
            select(new Set());
            refresh();
            if (r.skipped.length === 0) toast({ title: `Đã khôi phục ${r.done} lead.` });
          }}
        />
      )}
      <ImportLeadsDialog
        open={importOpen}
        onOpenChange={setImportOpen}
        onImported={(result) => {
          void refreshData();
          toast({ title: importSummary(result) });
        }}
      />
      <AssignDialog
        open={assignOpen}
        onOpenChange={setAssignOpen}
        entityType="LEAD"
        noun="lead"
        codes={selectedCodes}
        branchCodes={selectedBranches}
        onAssign={async (ownerId, ownerName, stage) => {
          const r = await assignRecords(supabase, 'LEAD', [...selected], ownerId, stage);
          select(new Set());
          refresh();
          if (r.skipped.length === 0) toast({ title: assignSummary('lead', ownerName, r) });
          return r;
        }}
      />
      <ConfirmDialog
        open={exportOpen}
        onOpenChange={(o) => !exporting && setExportOpen(o)}
        title="Xuất danh sách Lead?"
        summary={[
          ...(selected.size > 0
            ? []
            : [
                {
                  label: 'Phạm vi',
                  value: 'Mọi lead khớp bộ lọc và ô tìm đang áp (không chỉ trang đang xem)',
                },
              ]),
          { label: 'Số dòng', value: `${formatNumber(exportTotal)} dòng` },
          { label: 'Cột', value: `${formatNumber(exportColumns)} cột đang hiện` },
        ]}
        note={`${
          exportCapped
            ? `Khớp ${formatNumber(matchTotal)} lead; mỗi lần chỉ xuất tối đa ${formatNumber(exportTotal)} dòng đầu theo thứ tự đang sắp. `
            : ''
        }${
          // Ra soát 13:57 23/12 (#1797): máy chủ bỏ dòng đã chọn không còn khớp bộ lọc, nên nói trước file có thể ít hơn.
          exportSelected
            ? 'Dòng đã chọn không còn khớp bộ lọc đang áp sẽ không có trong file. '
            : ''
        }File có số điện thoại phụ huynh: chỉ lưu ở máy công việc, không gửi ra ngoài.`}
        description={
          selected.size > 0 ? (
            <fieldset className="flex flex-col gap-1">
              <legend className="mb-1 text-body font-medium">Phạm vi</legend>
              <Radio
                name="lead-export-scope"
                label={`Chỉ ${formatNumber(selected.size)} dòng đã chọn`}
                checked={exportScope === 'selected'}
                onChange={() => setExportScope('selected')}
                disabled={exporting}
              />
              <Radio
                name="lead-export-scope"
                label="Mọi lead khớp bộ lọc và ô tìm đang áp"
                checked={exportScope === 'filter'}
                onChange={() => setExportScope('filter')}
                disabled={exporting}
              />
            </fieldset>
          ) : undefined
        }
        confirmLabel={`Xuất ${formatNumber(exportTotal)} dòng`}
        confirmIcon="download"
        busy={exporting}
        onConfirm={() => void exportFile()}
      />
    </>
  );
}

function LeadCard({
  card,
  catalogs,
}: {
  card: BoardCard;
  catalogs: ReturnType<typeof useLeadCatalogs>;
}) {
  const tag = appointmentTag(card.next_appointment_at);
  const source = [
    catalogs.name('SOURCE', card.source_code),
    catalogs.name('SOURCE_CHANNEL', card.channel_code),
  ]
    .filter(Boolean)
    .join(' · ');
  return (
    <div className="flex flex-col gap-1.5">
      <Code>{card.code}</Code>
      <FromLink to={`/crm/lead/${card.id}`} className="font-semibold hover:underline">
        {leadTitle(card)}
      </FromLink>
      <p className="text-caption text-fg-muted">
        {formatPhone(card.parent_phone)} · {card.branch_code}
      </p>
      {source && <p className="text-caption text-fg-muted">{source}</p>}
      {card.substage_code && (
        <span>
          <Tag tone="brand">
            {card.substage_code} {catalogs.name('LEAD_SUBSTAGE', card.substage_code)}
          </Tag>
        </span>
      )}
      <div className="flex items-center justify-between gap-2">
        <Tag tone={tag.tone} dot>
          {tag.label}
        </Tag>
        {card.owner_name && <Avatar name={card.owner_name} />}
      </div>
    </div>
  );
}
