// TS-07 Cơ hội (danh sách) và Kanban L1–L8: khuôn K1 và K2 nối với các hàm Cơ hội trong cơ sở dữ liệu.
// Lọc, sắp xếp, phân trang, Group By, số đếm Kanban đều tính ở máy chủ; trình duyệt chỉ giữ trang đang xem.
// Nút Tạo mở trang tạo cơ hội trực tiếp (R-CRM-01; tạo từ lead là TS-06). Chưa có Nhập (P3f). Kéo thẻ Kanban chỉ đi tới (R-CRM-02), L6 do hệ thống
// chuyển (R-CRM-13); thả vào cột hợp lệ mở hộp TS-09.
import { useNavigateFrom } from '../../layout/crumbTrail';
import {
  isPlainObject,
  useListMemory,
  useRememberedListState,
  useRememberedSort,
  useRememberedView,
} from '../../list/listMemory';
import { useMemo, useState } from 'react';
import { useSearchParams } from 'react-router';
import { AssignDialog } from '../../features/assign/AssignDialog';
import { assignRecords } from '../../features/assign/assignApi';
import { assignSummary } from '../../features/assign/assignStage';
import { KanbanBoard } from '../../list/Kanban';
import { forwardOnlyRule } from '../../list/kanbanLogic';
import { ListScreen } from '../../list/ListScreen';
import { useStaffFilterOptions } from '../../features/assign/useRecordStaff';
import { groupDateLevelsParam } from '../../list/state';
import type { ListState } from '../../list/types';
import { errorOf, useDb, useIntSetting } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import { vnDayBounds } from '../../lib/vnDay';
import { ViewBranchChip } from '../../layout/ViewBranchChip';
import { branchAwareEmpty } from '../../nav/branchEmpty';
import { useAccess } from '../../nav/AccessContext';
import { useBranchSelection } from '../../nav/useBranchSelection';
import { withViewBranch } from '../../nav/viewBranch';
import { Button } from '../../ui/Button';
import { BulkActionBar, Code, Tag, type SortState } from '../../ui/Data';
import { Avatar, Spinner } from '../../ui/Feedback';
import { useToast } from '../../ui/toastContext';
import { downloadText, toCsv, visibleCsvColumns } from '../lead/csv';
import { buildLeadGroupTree, collectGroupRows } from '../lead/leadGroups';
import {
  GROUP_FIELD_OF,
  buildLeadFilters,
  type LeadFilters,
  leadGroupFilter,
  mergeLeadFilters,
} from '../lead/leadFilters';
import { appointmentTag, codeAndName, formatPhone } from '../lead/leadFormat';
import { useLeafRows } from '../lead/useLeadData';
import { useLeadCatalogs } from '../lead/useCatalogs';
import {
  EMPTY_OPP_STATE,
  INITIAL_OPP_STATE,
  LOST_LABEL,
  careEmptyHint,
  careFilter,
  withCare,
  buildOppConfig,
  OPP_EXPORT_KEYS,
  oppExportRow,
  directFilter,
  oppTitle,
  substageShort,
} from './oppConfig';
import { OPP_STAGE_ORDER, SYSTEM_STAGE } from './oppStage';
import type { OppBoardCard, OppBoardColumn, OpportunityRow } from './oppTypes';
import { StageMoveHost } from './StageMoveHost';
import { renewToast } from './oppCare';
import { RenewDialog } from './RenewDialog';
import {
  exportOpportunities,
  renewOpportunities,
  useOppBoard,
  useOppGroupCounts,
  useOppPage,
  useRefreshOpps,
} from './useOppData';
import { FromLink } from '../../layout/FromLink';

const NOTE =
  'Cơ hội chỉ đi tới, không lùi. L6 do hệ thống chuyển khi phiếu Test Hoàn thành; Nhóm con L8 do hệ thống đặt theo đơn hàng. Kéo thẻ vào cột phía trước thì hiện hộp chuyển giai đoạn.';

const BAR_SEGMENTS = [
  { key: 'upcoming', label: 'Sắp tới', tone: 'success' },
  { key: 'today', label: 'Hôm nay', tone: 'warning' },
  { key: 'overdue', label: 'Quá hạn', tone: 'danger' },
  { key: 'none', label: 'Chưa có lịch', tone: 'neutral' },
] as const;

/** Sắp xếp: các kiểu máy chủ hỗ trợ (mới nhất, cũ nhất, lịch hẹn gần nhất, tên học sinh A-Z); khác thì mặc định. */
function sortParam(sort: SortState): string | undefined {
  if (!sort) return undefined;
  if (sort.key === 'created') return sort.direction === 'asc' ? 'created_asc' : 'created_desc';
  if (sort.key === 'next' && sort.direction === 'asc') return 'next_appointment_asc';
  if (sort.key === 'opportunity' && sort.direction === 'asc') return 'name_asc';
  return undefined;
}

export function OpportunityListPage() {
  const supabase = useDb();
  const openFrom = useNavigateFrom();
  const access = useAccess();
  const toast = useToast();
  const refreshData = useRefreshOpps();
  const catalogs = useLeadCatalogs();
  const pageSize = useIntSetting('list_page_size_default');
  const maxPage = useIntSetting('list_page_size_max');
  const cardsPerColumn = useIntSetting('kanban_cards_per_column');
  const groupMaxLevels = useIntSetting('list_group_by_max_levels');

  // Mở từ nút "Cơ hội" của trang Lead: chỉ cơ hội của lead đó (bỏ chip thì về danh sách chung).
  const [params, setParams] = useSearchParams();
  const parentLead = params.get('lead');
  const parentCode = params.get('ma') ?? '';
  const careDefault = parentLead ? 'all' : 'active';
  const [state, setRawState] = useRememberedListState(() =>
    withCare(parentLead ? EMPTY_OPP_STATE : INITIAL_OPP_STATE, careDefault),
  );
  const setState = (next: ListState) => setRawState(withCare(next, careDefault));
  const [view, setView] = useRememberedView('list');
  const [sort, setSort] = useRememberedSort();
  // Đổi ô «Cơ sở đang xem» thì bỏ chọn hết.
  const { selected, setSelected, selectedInfo, setSelectedInfo } = useBranchSelection<{
    code: string;
    branch: string;
  }>(access.branchFilter);
  const [paging, setPaging] = useListMemory('paging', { key: '', page: 0, more: 0 }, isPlainObject);
  const [assignOpen, setAssignOpen] = useState(false);
  const [renewOpen, setRenewOpen] = useState(false);
  const [exporting, setExporting] = useState(false);
  const [tick, setTick] = useState(0);
  const [moving, setMoving] = useState<{ id: string; to: string } | null>(null);

  const debouncedSearch = useDebounced(state.search);
  // Cơ hội của một Lead (mở từ bản ghi Lead) không lọc theo ô «Cơ sở đang xem».
  const viewBranch = parentLead ? null : access.branchFilter;
  const filters = useMemo(
    () =>
      withViewBranch<LeadFilters>(
        {
          ...buildLeadFilters({ ...state, search: debouncedSearch }),
          ...(parentLead ? { lead_id: parentLead } : {}),
          ...directFilter(state),
          ...careFilter(state),
        },
        viewBranch,
      ),
    [state, debouncedSearch, parentLead, viewBranch],
  );
  const filtersKey = JSON.stringify(filters);
  // Số ở lựa chọn «Tạo trực tiếp»: tổng của chính danh sách khi thêm lọc đó (chỉ cần số đếm nên lấy một dòng).
  const direct = useOppPage({ ...filters, direct_only: true }, undefined, 0, 1, true);
  const directTotal = direct.isPlaceholderData ? undefined : direct.data?.total;
  const staff = useStaffFilterOptions('OPPORTUNITY');
  const config = useMemo(
    () => ({
      ...buildOppConfig(catalogs, access, directTotal, staff),
      maxGroupLevels: groupMaxLevels ?? undefined,
    }),
    [catalogs, access, directTotal, staff, groupMaxLevels],
  );
  const sortValue = sortParam(sort);
  const groupFields = state.group.flatMap((k) => (GROUP_FIELD_OF[k] ? [GROUP_FIELD_OF[k]] : []));
  const grouped = groupFields.length > 0;

  const pagingKey = `${filtersKey}|${sortValue}`;
  const current = paging.key === pagingKey ? paging : { key: pagingKey, page: 0, more: 0 };
  const page = current.page;
  const moreCards = current.more;
  const setPage = (next: number) => setPaging({ ...current, page: next });

  const list = useOppPage(
    filters,
    sortValue,
    page * (pageSize ?? 0),
    pageSize,
    view === 'list' && !grouped,
  );
  const dateLevels = useMemo(() => groupDateLevelsParam(config, state), [config, state]);
  const counts = useOppGroupCounts(filters, groupFields, view === 'list', dateLevels);
  const cardLimit =
    cardsPerColumn === null
      ? null
      : // Rà dữ liệu thật 23/12: «Xem thêm» nạp thẳng tới trần một cột (list_page_size_max), không 20 thẻ mỗi lần.
        moreCards > 0
        ? (maxPage ?? cardsPerColumn)
        : Math.min(cardsPerColumn, maxPage ?? cardsPerColumn);
  const board = useOppBoard(filters, cardLimit, view === 'kanban');
  const leaves = useLeafRows<OpportunityRow>(
    filters,
    sortValue,
    pageSize,
    `${filtersKey}|${sortValue}|${tick}`,
    (message) => toast({ tone: 'danger', title: message }),
    'list_opportunities',
    undefined,
    mergeLeadFilters,
  );

  const grouping = useMemo(
    () =>
      grouped && counts.data
        ? buildLeadGroupTree<OpportunityRow>(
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

  const listRows: OpportunityRow[] = useMemo(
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

  const refresh = () => {
    setTick((t) => t + 1);
    void refreshData();
  };

  async function exportFile() {
    if (exporting) return;
    setExporting(true);
    try {
      const result = await exportOpportunities(supabase, filters, sortValue);
      const rows = result.rows.map(oppExportRow);
      downloadText(
        `co-hoi-${vnDayBounds().dateKey}.csv`,
        toCsv(rows, visibleCsvColumns(config, state, OPP_EXPORT_KEYS)),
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
    }
  }

  const toggleAppointment = (key: string) => {
    const currentKeys = state.quick.appt ?? [];
    const next = currentKeys.includes(key)
      ? currentKeys.filter((v) => v !== key)
      : [...currentKeys, key];
    const quick = { ...state.quick };
    if (next.length === 0) delete quick.appt;
    else quick.appt = next;
    setState({ ...state, quick });
  };

  const columns = (board.data ?? []).map((c: OppBoardColumn) => ({
    code: c.stage_code,
    label: `${c.stage_code} ${c.name}`,
    cards: c.rows,
    total: c.total,
  }));
  const shownCards = columns.reduce((sum, c) => sum + c.cards.length, 0);
  const boardTotal = columns.reduce((sum, c) => sum + (c.total ?? 0), 0);

  const selectedCodes = [...selectedInfo.values()].map((i) => i.code);
  const selectedBranches = [...selectedInfo.values()].map((i) => i.branch);

  const canExport = access.can('OPPORTUNITY', 'XUAT');
  const canCreate = access.can('OPPORTUNITY', 'TAO');
  const canAssign = access.can('OPPORTUNITY', 'GIAO_VIEC');
  const canEdit = access.can('OPPORTUNITY', 'SUA');
  // Tái khai thác hàng loạt (mig 896, Q-48): cần quyền Sửa và Tạo cơ hội; dòng không qua luật máy chủ bỏ qua, báo lý do.
  const canRenew = canEdit && canCreate;

  async function renewSelected(ownerId: string | null) {
    const result = await renewOpportunities(supabase, [...selected], ownerId);
    select(new Set());
    refresh();
    toast(renewToast(result));
  }

  return (
    <>
      <ListScreen
        belowToolbar={<ViewBranchChip branchId={viewBranch} />}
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
                  onClick: () => openFrom('/crm/co-hoi/moi'),
                },
              ]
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
        onSortChange={(next) => setSort(next && sortParam(next) ? next : null)}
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
              {canRenew && <Button onClick={() => setRenewOpen(true)}>Tái khai thác</Button>}
            </BulkActionBar>
          ) : undefined
        }
        filteredHint={careEmptyHint(state)}
        emptyMessage={branchAwareEmpty(
          {
            title: 'Chưa có cơ hội',
            hint: canCreate
              ? 'Bấm Tạo cơ hội, hoặc tạo cơ hội từ trang Lead.'
              : 'Cơ hội tạo từ trang Lead sẽ hiện ở đây.',
            // UX-I01: trống lần đầu có nút việc kế (soát trạng thái trống 25/12).
            action: canCreate
              ? { label: 'Tạo cơ hội', onClick: () => openFrom('/crm/co-hoi/moi') }
              : undefined,
          },
          'cơ hội',
          access.branchFilter,
          access.pickableBranches,
          access.setSelectedBranch,
        )}
        parent={
          parentLead
            ? {
                entityLabel: 'Lead',
                code: parentCode,
                childLabel: 'Cơ hội',
                onOpenParent: () => void openFrom(`/crm/lead/${parentLead}`),
                onClear: () => setParams({}),
              }
            : undefined
        }
        groupTree={grouping?.tree}
        onGroupToggle={(key, open) => {
          const spec = grouping?.specs.get(key);
          if (spec) leaves.toggle(key, spec.filters, open);
        }}
        rowMuted={(r) => r.record_status === 'DA_GOP' || r.care_status === 'lost'}
        onRowClick={(r) => openFrom(`/crm/co-hoi/${r.id}`)}
        kanban={
          board.isPending ? (
            <Spinner label="Đang tải Kanban…" />
          ) : (
            <KanbanBoard
              columns={columns}
              cardKey={(c) => c.id}
              cardLabel={(c) => c.code}
              rule={forwardOnlyRule(OPP_STAGE_ORDER, [SYSTEM_STAGE])}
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
              onMove={(card, _from, to) => {
                if (!canEdit) {
                  toast({ tone: 'warning', title: 'Bạn không có quyền đổi giai đoạn cơ hội.' });
                  return;
                }
                setMoving({ id: card.id, to });
              }}
              onBlocked={(reason) => toast({ tone: 'warning', title: reason })}
              onLoadMore={() => setPaging({ ...current, more: moreCards + 1 })}
              loadCap={maxPage}
              onOpenColumn={(code) => {
                // Cột quá trần: mở danh sách lọc sẵn Stage này (danh sách có phân trang đủ).
                setState({ ...state, quick: { ...state.quick, stage: [code] } });
                setView('list');
              }}
              note={boardTotal === 0 ? (careEmptyHint(state) ?? NOTE) : NOTE}
              renderCard={(c) => (
                <OppCard
                  card={c}
                  catalogs={catalogs}
                  stageCode={
                    board.data?.find((col) => col.rows.some((r) => r.id === c.id))?.stage_code
                  }
                />
              )}
            />
          )
        }
      />
      {moving && (
        <StageMoveHost
          key={`${moving.id}:${moving.to}`}
          id={moving.id}
          target={moving.to}
          onClose={() => setMoving(null)}
          onDone={(stageName) => {
            setMoving(null);
            refresh();
            toast({ title: `Đã chuyển sang ${stageName}.` });
          }}
          onFillMissing={(id) => openFrom(`/crm/co-hoi/${id}`)}
          onOpenTest={(testId) => openFrom(`/crm/phieu-kiem-tra/${testId}`)}
        />
      )}
      <RenewDialog
        open={renewOpen}
        onOpenChange={setRenewOpen}
        codes={selectedCodes}
        branchCodes={selectedBranches}
        canAssign={canAssign}
        onRenew={renewSelected}
      />
      <AssignDialog
        open={assignOpen}
        onOpenChange={setAssignOpen}
        entityType="OPPORTUNITY"
        noun="cơ hội"
        codes={selectedCodes}
        branchCodes={selectedBranches}
        onAssign={async (ownerId, ownerName, stage) => {
          const r = await assignRecords(supabase, 'OPPORTUNITY', [...selected], ownerId, stage);
          select(new Set());
          refresh();
          if (r.skipped.length === 0) toast({ title: assignSummary('cơ hội', ownerName, r) });
          return r;
        }}
      />
    </>
  );
}

export function OppCard({
  card,
  catalogs,
  stageCode,
}: {
  card: OppBoardCard;
  catalogs: Pick<ReturnType<typeof useLeadCatalogs>, 'name'>;
  /** Cột Stage chứa thẻ: chip Sub-stage bỏ phần lặp tên Stage. */
  stageCode?: string | undefined;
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
      <FromLink to={`/crm/co-hoi/${card.id}`} className="font-semibold hover:underline">
        {oppTitle(card)}
      </FromLink>
      <p className="text-caption text-fg-muted">
        {formatPhone(card.parent_phone)} · {card.branch_code}
      </p>
      {source && <p className="text-caption text-fg-muted">{source}</p>}
      {card.care_status === 'lost' && (
        <span>
          <Tag tone="warning">{LOST_LABEL}</Tag>
        </span>
      )}
      {/* Rà dữ liệu thật 23/12 (Soi UX TS dòng 65): chip Sub-stage dài («L4A Tiềm năng, cần gửi thêm thông tin») tràn mép thẻ.
          Thẻ đã nằm trong cột Stage nên bỏ phần lặp tên Stage, chip gập dòng trong thẻ, rê chuột thấy đủ tên. */}
      {card.substage_code && (
        <span
          className="flex min-w-0"
          title={codeAndName(card.substage_code, catalogs.name('OPP_SUBSTAGE', card.substage_code))}
        >
          <Tag tone="brand" wrap>
            {substageShort(
              card.substage_code,
              catalogs.name('OPP_SUBSTAGE', card.substage_code),
              stageCode ? catalogs.name('OPP_STAGE', stageCode) : undefined,
            )}
          </Tag>
        </span>
      )}
      {/* Chưa có lịch là bình thường, không gắn chip (mọi thẻ đều có thì chip mất tác dụng báo hiệu); chỉ hiện lịch sắp tới,
          hôm nay, quá hạn. */}
      <div className="flex items-center justify-between gap-2">
        {card.next_appointment_at ? (
          <Tag tone={tag.tone} dot>
            {tag.label}
          </Tag>
        ) : (
          <span />
        )}
        {card.owner_name && <Avatar name={card.owner_name} />}
      </div>
    </div>
  );
}
