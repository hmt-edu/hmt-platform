// Khuôn K1 Danh sách: tiêu đề + nút hành động, tìm kiếm, kiểu xem (danh sách, Kanban, Calendar), Ngày, Filters,
// Group By, Favorites, Cột, chip điều kiện, bảng (có nhóm hai cấp), phân trang. Mọi nội dung nghiệp vụ do
// cấu hình truyền vào; khung không viết cứng bộ lọc của màn nào.
import { useFilteredListCrumb } from '../layout/CrumbTail';
import { useSelectedBranchOrNull } from '../nav/AccessContext';
import { useState, type ReactNode } from 'react';
import { Button, IconButton } from '../ui/Button';
import { cn } from '../ui/cn';
import { Table, type Column, type SortState, type TableGroup } from '../ui/Data';
import { StateView } from '../ui/Feedback';
import { Icon, type IconName } from '../ui/icons';
import { DateRange } from '../ui/Inputs';
import { DropdownMenu, Select, type MenuItem } from '../ui/Overlays';
import { formatNumber } from '../lib/format';
import { customRangeDays, customRangePreset } from '../lib/dateRange';
import { useMedia } from '../ui/useMedia';
import { RefreshStatus } from '../ui/RefreshStatus';
import { useRefreshAction } from '../ui/useRefreshAction';
import { useDefaultFavorite } from './defaultFavorite';
import { FavoritesList, SaveFilterForm } from './Favorites';
import { ListForbidden } from './ListForbidden';
import type { ListForbiddenSpec } from './forbiddenSpec';
import { usePersistedColumns } from './persistColumns';
import { AdvancedDialog, ColumnsPanel, GroupPanel, PanelHost, QuickFilterPanel } from './Panels';
import {
  DATE_PRESETS,
  buildGroupTree,
  chipsOf,
  clearFilters,
  emptyState,
  removeChip,
  summarize,
  visibleColumnKeys,
} from './state';
import type { ListConfig, ListState, ViewMode } from './types';

const VIEW_ICON: Record<ViewMode, { icon: IconName; label: string }> = {
  list: { icon: 'viewList', label: 'Danh sách' },
  kanban: { icon: 'viewKanban', label: 'Kanban' },
  calendar: { icon: 'calendar', label: 'Lịch' },
};

const LABELLED_ORDER: ViewMode[] = ['calendar', 'list', 'kanban'];

type Action = {
  label: string;
  icon?: IconName;
  onClick: () => void;
  primary?: boolean;
  loading?: boolean;
  /** Có thì nút mở menu thả xuống chọn một trong các mục (YC-01 «Tạo yêu cầu»: Học bù, Củng cố, Bổ trợ); onClick không dùng. */
  menu?: MenuItem[] | undefined;
};

// Giá trị riêng của ô "Khoảng thời gian" khi đang chọn khoảng ngày.
const CUSTOM = 'custom';

export function ListScreen<Row>({
  config,
  state,
  onStateChange,
  view,
  onViewChange,
  labelledViews = false,
  plainDateChip = false,
  inlineFilters = false,
  mergedFilterMenu = false,
  viewIcons,
  rows,
  rowKey,
  rowLabel,
  loading = false,
  error,
  forbidden,
  onRetry,
  actions = [],
  onRefresh,
  searchHint,
  pager,
  sort,
  onSortChange,
  selected,
  onSelectedChange,
  bulk,
  kanban,
  calendar,
  emptyMessage,
  filteredHint,
  parent,
  groupTree,
  groupsOpenByDefault,
  belowToolbar,
  onGroupToggle,
  rowMuted,
  onRowClick,
  cards,
  hideTitle = false,
  viewLabels,
  noFilterButtons = false,
  hideColumns = false,
  pagerInToolbar = false,
  applyLabel,
  defaultFavorites,
}: {
  config: ListConfig<Row>;
  state: ListState;
  onStateChange: (next: ListState) => void;
  view: ViewMode;
  onViewChange: (view: ViewMode) => void;
  /** Cổng Giáo viên (artifact «Lịch · Danh sách · Kanban»): nút kiểu xem có chữ, rời nhau, nút đang chọn nền cam đặc; thứ tự Lịch, Danh sách, Kanban. Mặc định tắt (CRM giữ nguyên). */
  labelledViews?: boolean;
  /** Cổng Giáo viên (artifact Lịch dạy): chip ô «Ngày học» hiện biểu tượng phễu và chỉ chữ mốc («Tuần này»), không «Ngày học:». Mặc định tắt (CRM giữ nguyên). */
  plainDateChip?: boolean;
  /** Cổng Giáo viên (artifact Lớp của tôi): Filters, Group By, Favorites (có ⌄) nằm cùng một hàng với ô tìm và nút kiểu xem; không Làm mới, Cột, không phân trang ở thanh trên (màn tự vẽ chân bảng); nút kiểu xem đang chọn nền cam đặc. Mặc định tắt (CRM giữ nguyên). */
  inlineFilters?: boolean;
  /**
   * Cổng GV (artifact S02b): Filters, Group By, Favorites gộp MỘT bảng xổ ba cột mở từ ⌄ trong ô tìm; không vẽ ba nút rời.
   * Mặc định tắt: CRM không đổi.
   */
  mergedFilterMenu?: boolean;
  /** Đổi biểu tượng nút kiểu xem của riêng màn. */
  viewIcons?: Partial<Record<ViewMode, IconName>>;
  rows: Row[];
  rowKey: (row: Row) => string;
  rowLabel: (row: Row) => string;
  loading?: boolean | undefined;
  error?: string | null | undefined;
  /** Máy chủ báo không có quyền xem: hiện khung «Không có quyền» của canvas thay cho khung lỗi chung. */
  forbidden?: ListForbiddenSpec | undefined;
  onRetry?: (() => void) | undefined;
  actions?: Action[] | undefined;
  onRefresh?: (() => unknown) | undefined;
  searchHint?: string | undefined;
  /** Phân trang kiểu "1–8 / 8" ở thanh trên; không truyền thì ẩn. */
  pager?:
    | {
        from: number;
        to: number;
        total: number;
        onPrev?: () => void;
        onNext?: () => void;
        /** Số đếm thẻ Kanban của chính bảng (không phải trang danh sách): ở Kanban ghi «Đang hiện X / Y thẻ». */
        cards?: true;
      }
    | undefined;
  sort?: SortState | undefined;
  onSortChange?: ((sort: SortState) => void) | undefined;
  selected?: ReadonlySet<string> | undefined;
  onSelectedChange?: ((selected: Set<string>) => void) | undefined;
  /** Thanh thao tác hàng loạt khi có dòng được chọn. */
  bulk?: ReactNode;
  kanban?: ReactNode;
  calendar?: ReactNode;
  emptyMessage?:
    | { title: string; hint: string; action?: { label: string; onClick: () => void } | undefined }
    | undefined;
  /** Câu gợi ý riêng của màn khi lọc, tìm ra 0 dòng (thay câu chung «Thử bớt điều kiện hoặc đổi từ khoá.»). */
  filteredHint?: string | undefined;
  /**
   * Group By ở máy chủ: cây nhóm do màn dựng từ số đếm của máy chủ (nhóm lá tải dòng khi mở). Có thì khung không tự nhóm
   * `rows` ở trình duyệt, mọi nhóm đóng tới khi mở; `rows` chỉ là các dòng đã tải (để chọn tất cả).
   */
  groupTree?: TableGroup<Row>[] | undefined;
  /** Nhóm mở sẵn hay đóng sẵn khi truyền `groupTree`; mặc định đóng (nhóm của máy chủ tải dòng khi mở). Nhóm do màn tự dựng từ dòng đã tải thì đặt true. */
  groupsOpenByDefault?: boolean | undefined;
  /** Dải thông báo của màn dưới thanh lọc (ví dụ "Còn N lịch quá hạn đang bị ẩn bởi bộ lọc thời gian"). */
  belowToolbar?: ReactNode;
  onGroupToggle?: ((key: string, open: boolean) => void) | undefined;
  /** Thẻ riêng của màn thay cho bảng ở kiểu Danh sách (khung điện thoại vẽ khác bảng); truyền khi màn muốn dùng. */
  cards?: ReactNode;
  /** Đổi nhãn nút kiểu xem của riêng màn (ví dụ Lớp của tôi: kiểu «kanban» là Dạng thẻ). */
  viewLabels?: Partial<Record<ViewMode, string>> | undefined;
  /** Màn đã có tiêu đề riêng phía trên (ví dụ Lịch dạy với ba kiểu xem) thì khung không vẽ tiêu đề lần hai. */
  hideTitle?: boolean | undefined;
  /** Bỏ nút Filters, Group By, Favorites (cổng Giáo viên, kiểu Lịch và Kanban: anh chốt Q3 11/12). Chip điều kiện vẫn gỡ được. */
  noFilterButtons?: boolean | undefined;
  /** Cổng GV (artifact S02b): «1–n / n ‹ ›» cùng hàng với ô tìm, trước nhóm kiểu xem; mặc định ở hàng bộ lọc như CRM. */
  pagerInToolbar?: boolean | undefined;
  /** Ẩn nút «Cột»: màn đang vẽ thẻ riêng nên chọn cột không đổi gì. */
  hideColumns?: boolean | undefined;
  /** Điện thoại: chữ nút áp dụng ở tấm trượt Filters, Group By theo bản đang chọn dở (ví dụ kèm số dòng sẽ khớp). */
  applyLabel?: ((draft: ListState) => string) | undefined;
  /** Favorite có sẵn của màn, hiện đầu danh sách Favorites với nhãn «Mặc định» (không lưu ở máy chủ). */
  defaultFavorites?: { name: string; filters: Partial<ListState> }[] | undefined;
  /** Dòng làm mờ (bản "Đã gộp": chỉ đọc). */
  rowMuted?: ((row: Row) => boolean) | undefined;
  /** Bấm cả dòng để mở bản ghi (giữ liên kết ở cột tên cho bàn phím, trình đọc màn hình). */
  onRowClick?: ((row: Row) => void) | undefined;
  /**
   * Danh sách mở từ nút liên kết (smart button) của một bản ghi cha: hiện đường dẫn "Cơ hội / CO000121 / Lịch hẹn"
   * (bấm mã để quay lại bản ghi) và chip lọc "Cơ hội: CO000121" (bỏ chip thì bỏ lọc theo bản ghi cha).
   */
  parent?:
    | {
        entityLabel: string;
        code: string;
        childLabel: string;
        onOpenParent: () => void;
        onClear: () => void;
      }
    | undefined;
}) {
  const sheet = useMedia('(max-width: 639px)');
  // Đổi cơ sở ở thanh trên: bảng hiện khung chờ, không giữ dòng của cơ sở cũ (Chat 00:10 24/12).
  const branchScope = useSelectedBranchOrNull();
  usePersistedColumns(config.screenCode, state, onStateChange);
  useDefaultFavorite(
    config.screenCode,
    emptyState(config),
    state,
    onStateChange,
    parent !== undefined,
  );
  useFilteredListCrumb(parent !== undefined);
  const [open, setOpen] = useState<'filters' | 'group' | 'cols' | 'fav' | 'save' | 'date' | null>(
    null,
  );
  const [advanced, setAdvanced] = useState(false);
  const reload = useRefreshAction(onRefresh);
  const [pickingRange, setPickingRange] = useState(false);
  const customRange = customRangeDays(state.datePreset);
  const showRange = pickingRange || customRange !== null;
  // Điện thoại: thay đổi nằm trong bản nháp tới khi bấm Áp dụng.
  const [draft, setDraft] = useState<ListState>(state);
  const working = sheet ? draft : state;
  const change = (next: ListState) => (sheet ? setDraft(next) : onStateChange(next));
  const openPanel = (name: typeof open) => {
    setDraft(state);
    setOpen(name);
  };
  const close = () => setOpen(null);
  const apply = () => {
    onStateChange(draft);
    close();
  };

  const dateRange = showRange && (
    <DateRange
      label="Từ ngày đến ngày"
      value={customRange}
      defaultOpen={pickingRange}
      onClose={() => setPickingRange(false)}
      onChange={(range) => {
        setPickingRange(false);
        const datePreset = !range ? '' : (range.preset ?? customRangePreset(range.from, range.to));
        onStateChange({ ...state, datePreset });
      }}
    />
  );

  const visibleView = config.views.includes(view) ? view : 'list';
  // Chỉ Danh sách gom theo Group By; kiểu khác (Kanban, Lịch) không gom nên ẩn chip cho khỏi hiểu nhầm (Ra soát 20/12). Lựa chọn
  // vẫn giữ, về Danh sách thì chip hiện lại.
  const groupIgnored = visibleView !== 'list' && state.group.length > 0;
  const chips = chipsOf(state, config).filter((chip) => !(groupIgnored && chip.kind === 'group'));
  const chipFace = (chip: (typeof chips)[number]) =>
    plainDateChip && chip.kind === 'date' ? (
      <>
        {/* Artifact S02a: phễu 12px trắng trong ô vuông 20px nâu cam, bo 4px. */}
        <span
          aria-hidden="true"
          className="inline-flex size-5 shrink-0 items-center justify-center rounded-tag bg-brand-700 text-neutral-0"
        >
          {/* Hệ biểu tượng chỉ có cỡ 16, 20, 24: thu về 12px bằng lớp size-3 cho đúng artifact. */}
          <Icon name="filter" size={16} className="size-3" />
        </span>
        {chip.label.split(': ').slice(1).join(': ')}
      </>
    ) : (
      chip.label
    );
  /** Artifact S02a (Ra soát 20:55 16/12): chip ngày của cổng GV không viền, bo 6px, nền cam nhạt, chữ nâu cam. */
  const plainChip = (chip: (typeof chips)[number]) => plainDateChip && chip.kind === 'date';
  const PLAIN_CHIP =
    'inline-flex h-control-sm items-center gap-1.5 rounded-control bg-brand-50 pr-1 pl-1 text-caption font-semibold text-brand-700';
  const columnKeys = visibleColumnKeys(config, state);
  const columns: Column<Row>[] = columnKeys.flatMap((key) => {
    const c = config.columns.find((x) => x.key === key);
    return c
      ? [
          {
            key: c.key,
            header: c.label,
            cell: c.render,
            numeric: c.numeric,
            sortable: c.sortable,
            primary: c.primary,
            pinned: c.pinned,
            pinnedEnd: c.pinnedEnd,
          },
        ]
      : [];
  });
  const tree =
    groupTree ??
    (state.group.length > 0
      ? buildGroupTree(rows, state.group, config.groupFields, 0, '', config.maxGroupLevels)
      : undefined);

  const sheetFooter = (
    <>
      <Button
        onClick={() => {
          setDraft(clearFilters(draft));
        }}
      >
        Xoá lọc
      </Button>
      <Button variant="primary" onClick={apply}>
        {applyLabel?.(draft) ?? 'Áp dụng'}
      </Button>
    </>
  );
  const colsFooter = (
    <Button variant="primary" onClick={apply}>
      Áp dụng
    </Button>
  );

  const triggerClass = 'w-full';
  const filterButtons = (
    <>
      <PanelHost
        sheet={sheet}
        open={open === 'filters'}
        onOpenChange={(o) => (o ? openPanel('filters') : close())}
        title="Filters"
        footer={sheetFooter}
        trigger={
          <Button icon="filter" className={sheet ? triggerClass : undefined}>
            Filters
            {inlineFilters && <Icon name="chevronDown" size={16} />}
          </Button>
        }
      >
        <QuickFilterPanel
          config={config}
          state={working}
          onChange={change}
          onAdvanced={() => {
            close();
            setAdvanced(true);
          }}
        />
      </PanelHost>
      {/* Màn chưa có trường nhóm (máy chủ chưa hỗ trợ Group By) thì ẩn nút, không hiện nút rỗng. */}
      {config.groupFields.length > 0 && (
        <PanelHost
          sheet={sheet}
          open={open === 'group'}
          onOpenChange={(o) => (o ? openPanel('group') : close())}
          title="Group By"
          footer={sheetFooter}
          trigger={
            <Button icon="groupBy" className={sheet ? triggerClass : undefined}>
              Group By
              {inlineFilters && <Icon name="chevronDown" size={16} />}
            </Button>
          }
        >
          <GroupPanel config={config} state={working} onChange={change} />
        </PanelHost>
      )}
      <PanelHost
        sheet={sheet}
        open={open === 'fav' || open === 'save'}
        onOpenChange={(o) => (o ? openPanel('fav') : close())}
        title="Favorites"
        width="w-[22rem]"
        trigger={
          <Button icon="star" className={sheet ? triggerClass : undefined}>
            Favorites
            {inlineFilters && <Icon name="chevronDown" size={16} />}
          </Button>
        }
      >
        {open === 'save' ? (
          <SaveFilterForm
            screenCode={config.screenCode}
            state={state}
            summary={summarize(state, config)}
            onDone={close}
          />
        ) : (
          <FavoritesList
            screenCode={config.screenCode}
            onApply={(filters) => {
              onStateChange({ ...emptyState(config), ...filters });
              close();
            }}
            onSaveCurrent={() => setOpen('save')}
            canSaveCurrent={chipsOf(state, config).length > 0}
            builtIn={defaultFavorites ?? []}
          />
        )}
      </PanelHost>
    </>
  );

  // Phân trang ở thanh trên và lặp lại ở chân bảng (Soi UX 22/12, lô TS-L4): cuối trang 50 dòng không phải cuộn ngược lên.
  // Thư Chat 02:50 (#1709): ở Kanban chỉ hiện số khi màn truyền số đếm của bảng (cards); số trang danh sách
  // không đúng với bảng (Ticket, Tái tục, Lớp) nên không hiện.
  const kanbanView = visibleView === 'kanban' && Boolean(kanban);
  // Soi UX TS dòng 6 (kiểm staging 23/12): bật Group By thì màn bỏ phân trang, ô đếm biến mất và Filters, Group By, Favorites
  // trượt phải ~150px. Nay giữ ô đếm ở đúng chỗ: «186 · 3 nhóm» (tổng các nhóm gốc), mũi tên trang giữ chỗ nhưng ẩn.
  // Chat 17:45 24/12: màn Group By ở máy chủ (Gói bán, Phiếu chi) vẫn truyền pager của danh sách phẳng nên ô đếm ghi «1–0 / 79».
  // Đang nhóm thì ô đếm luôn theo nhóm, bỏ qua pager.
  const groupedCount =
    !kanbanView && state.group.length > 0 && tree && tree.length > 0
      ? {
          rows: tree.reduce((n, g) => n + g.count, 0),
          groups: tree.length,
        }
      : null;
  const renderGroupedCount = (live: boolean) =>
    groupedCount && (
      <div
        className="tabular flex shrink-0 items-center gap-1 whitespace-nowrap text-body text-fg-label"
        aria-live={live ? 'polite' : undefined}
      >
        <span>
          {`${formatNumber(groupedCount.rows)} · ${formatNumber(groupedCount.groups)} nhóm`}
        </span>
        <span aria-hidden="true" inert className="invisible flex items-center gap-1">
          <IconButton icon="chevronLeft" label="Trang trước" disabled />
          <IconButton icon="chevronRight" label="Trang sau" disabled />
        </span>
      </div>
    );
  const renderPager = (live: boolean) =>
    groupedCount
      ? renderGroupedCount(live)
      : pager &&
        (!kanbanView || pager.cards) && (
          <div
            // Rà dữ liệu thật 23/12: «Đang hiện 151 / 2510 thẻ» bị thanh công cụ cắt chữ: không co, không xuống dòng.
            className="tabular flex shrink-0 items-center gap-1 whitespace-nowrap text-body text-fg-label"
            aria-live={live ? 'polite' : undefined}
          >
            {/* Soi UX TS dòng 12: Kanban tải thêm bằng «Xem thêm» từng cột; thanh trên chỉ đếm thẻ đang hiện, không vẽ mũi tên trang. */}
            {kanbanView ? (
              <span>
                {loading
                  ? '…'
                  : `Đang hiện ${formatNumber(pager.to)} / ${formatNumber(pager.total)} thẻ`}
              </span>
            ) : (
              <>
                {/* Soi UX KH dòng 9, GD-07 dòng 70 (cùng cách #1676): lần tải đầu chưa có số thì ghi «Đang tải…», không hiện «0–0 / 0». */}
                <span>
                  {/* Soi UX TS dòng 66: tải xong mà không có dòng thì ghi «0 dòng», không ghi «0–0 / 0». */}
                  {loading && pager.total === 0
                    ? 'Đang tải…'
                    : pager.total === 0
                      ? '0 dòng'
                      : `${pager.from}–${pager.to} / ${pager.total}`}
                </span>
                <IconButton
                  icon="chevronLeft"
                  label="Trang trước"
                  disabled={!pager.onPrev}
                  onClick={pager.onPrev}
                />
                <IconButton
                  icon="chevronRight"
                  label="Trang sau"
                  disabled={!pager.onNext}
                  onClick={pager.onNext}
                />
              </>
            )}
          </div>
        );
  const pagerNode = renderPager(true);
  // Bảng đang hiện (không lỗi, không Kanban/Lịch/thẻ): chỉ khi đó mới lặp phân trang ở chân bảng.
  const showsTable =
    !forbidden &&
    !error &&
    !(visibleView === 'kanban' && kanban) &&
    !(visibleView === 'calendar' && calendar) &&
    !cards;

  return (
    // data-fit-root: bảng vừa màn chỉ tính phần của danh sách nằm dưới bảng (chân bảng, phân trang), xem ui/fitViewport.
    <div className="flex flex-col gap-3" data-fit-root="">
      {parent && (
        <nav aria-label="Đường dẫn" className="text-body text-fg-muted">
          <ol className="flex flex-wrap items-center gap-1.5">
            <li>{parent.entityLabel}</li>
            <Icon name="chevronRight" size={16} />
            <li>
              <button
                type="button"
                onClick={parent.onOpenParent}
                className="focus-ring rounded-tag font-medium text-link hover:underline"
              >
                {parent.code}
              </button>
            </li>
            <Icon name="chevronRight" size={16} />
            <li aria-current="page" className="font-semibold text-fg">
              {parent.childLabel}
            </li>
          </ol>
        </nav>
      )}
      <div className="flex flex-wrap items-center gap-2">
        {!hideTitle && <h1 className="mr-1 font-display text-h2">{config.title}</h1>}
        {actions.map((a) =>
          a.menu ? (
            <DropdownMenu
              key={a.label}
              align="start"
              trigger={
                <Button
                  variant={a.primary ? 'primary' : 'secondary'}
                  icon={a.icon ?? 'chevronDown'}
                >
                  {a.label}
                </Button>
              }
              items={a.menu}
            />
          ) : (
            <Button
              key={a.label}
              variant={a.primary ? 'primary' : 'secondary'}
              icon={a.icon}
              loading={a.loading}
              onClick={a.onClick}
            >
              {a.label}
            </Button>
          ),
        )}
        {/* Màn không có ô tìm (searchPlaceholder rỗng, vd. Việc chờ tôi duyệt) không vẽ ô trống không nhãn (axe: label). */}
        {noFilterButtons && (
          <div className="order-last flex min-w-60 flex-1 basis-full flex-wrap items-center gap-2 md:order-none md:basis-0">
            <div className="flex min-h-[34px] min-w-0 flex-1 flex-wrap items-center gap-1.5 rounded-control border border-border-strong bg-surface pr-1 pl-2.5">
              <Icon name="search" size={16} className="shrink-0 text-fg-muted" />
              {chips
                .filter((chip) => chip.kind !== 'search')
                .map((chip) => (
                  <span
                    key={chip.id}
                    className={
                      plainChip(chip)
                        ? PLAIN_CHIP
                        : 'inline-flex h-control-sm items-center gap-1 rounded-full border border-brand-200 bg-brand-50 pr-1 pl-2.5 text-caption font-medium text-brand-800'
                    }
                  >
                    {chipFace(chip)}
                    <button
                      type="button"
                      aria-label={`Bỏ điều kiện: ${chip.label}`}
                      onClick={() => onStateChange(removeChip(state, chip.id))}
                      className="focus-ring inline-flex size-5 items-center justify-center rounded-full hover:bg-selected"
                    >
                      <Icon name="close" size={16} />
                    </button>
                  </span>
                ))}
              <input
                type="search"
                aria-label={searchHint ?? config.searchPlaceholder}
                placeholder={config.searchPlaceholder}
                value={state.search}
                onChange={(e) => onStateChange({ ...state, search: e.target.value })}
                className="focus-ring tap h-8 min-w-40 flex-1 bg-transparent text-body placeholder:text-fg-muted"
              />
              <PanelHost
                sheet={sheet}
                open={open === 'date'}
                onOpenChange={(o) => (o ? openPanel('date') : close())}
                title="Ngày học"
                trigger={<IconButton icon="chevronDown" label="Chọn ngày học" />}
              >
                <div className="flex flex-col items-start gap-1 p-3">
                  <p className="text-caption font-semibold text-fg-muted">Ngày học</p>
                  {(config.datePresets ?? DATE_PRESETS)
                    .filter((p) => p.key !== '')
                    .map((p) => (
                      <Button
                        key={p.key}
                        variant="text"
                        aria-pressed={state.datePreset === p.key}
                        onClick={() => {
                          setPickingRange(false);
                          onStateChange({ ...state, datePreset: p.key });
                          close();
                        }}
                      >
                        {p.label}
                      </Button>
                    ))}
                  <Button
                    variant="text"
                    onClick={() => {
                      setPickingRange(true);
                      close();
                    }}
                  >
                    Chọn khoảng ngày…
                  </Button>
                </div>
              </PanelHost>
            </div>
            {dateRange}
          </div>
        )}
        {!noFilterButtons && config.searchPlaceholder !== '' && (
          <div className="relative order-last min-w-60 flex-1 basis-full md:order-none md:basis-0">
            <Icon
              name="search"
              size={16}
              className="pointer-events-none absolute top-1/2 left-2.5 -translate-y-1/2 text-fg-muted"
            />
            <input
              type="search"
              aria-label={searchHint ?? config.searchPlaceholder}
              placeholder={config.searchPlaceholder}
              value={state.search}
              onChange={(e) => onStateChange({ ...state, search: e.target.value })}
              className={cn(
                'focus-ring tap h-[34px] w-full rounded-control border border-border-strong bg-surface pl-8 text-body placeholder:text-fg-muted focus-visible:border-focus',
                mergedFilterMenu && !sheet ? 'pr-9' : 'pr-2.5',
              )}
            />
            {mergedFilterMenu && !sheet && (
              <div className="absolute top-1/2 right-0.5 -translate-y-1/2">
                <PanelHost
                  sheet={false}
                  open={open === 'filters' || open === 'group' || open === 'fav' || open === 'save'}
                  onOpenChange={(o) => (o ? openPanel('filters') : close())}
                  title="Filters"
                  width="w-[52rem]"
                  footer={sheetFooter}
                  trigger={<IconButton icon="chevronDown" label="Filters, Group By, Favorites" />}
                >
                  <div className="grid grid-cols-3 divide-x divide-border">
                    <section aria-label="Filters" className="p-3">
                      <p className="mb-2 flex items-center gap-1.5 text-caption font-semibold text-fg-muted">
                        <Icon name="filter" size={16} />
                        Filters
                      </p>
                      <QuickFilterPanel
                        config={config}
                        state={working}
                        onChange={change}
                        onAdvanced={() => {
                          close();
                          setAdvanced(true);
                        }}
                      />
                    </section>
                    {config.groupFields.length > 0 && (
                      <section aria-label="Group By" className="p-3">
                        <p className="mb-2 flex items-center gap-1.5 text-caption font-semibold text-fg-muted">
                          <Icon name="groupBy" size={16} />
                          Group By
                        </p>
                        <GroupPanel config={config} state={working} onChange={change} />
                      </section>
                    )}
                    <section aria-label="Favorites" className="p-3">
                      <p className="mb-2 flex items-center gap-1.5 text-caption font-semibold text-fg-muted">
                        <Icon name="star" size={16} />
                        Favorites
                      </p>
                      {open === 'save' ? (
                        <SaveFilterForm
                          screenCode={config.screenCode}
                          state={state}
                          summary={summarize(state, config)}
                          onDone={close}
                        />
                      ) : (
                        <FavoritesList
                          screenCode={config.screenCode}
                          onApply={(filters) => {
                            onStateChange({ ...emptyState(config), ...filters });
                            close();
                          }}
                          onSaveCurrent={() => setOpen('save')}
                          canSaveCurrent={chipsOf(state, config).length > 0}
                          builtIn={defaultFavorites ?? []}
                        />
                      )}
                    </section>
                  </div>
                </PanelHost>
              </div>
            )}
          </div>
        )}
        <div className="ml-auto flex items-center gap-2">
          {pagerInToolbar && pagerNode}
          {inlineFilters && !mergedFilterMenu && !sheet && filterButtons}
          {onRefresh && !inlineFilters && (
            <>
              <RefreshStatus state={reload} showTime />
              <Button icon="refresh" loading={reload.busy} onClick={reload.refresh}>
                Làm mới
              </Button>
            </>
          )}
          {visibleView === 'list' && !hideColumns && !inlineFilters && (
            <PanelHost
              sheet={sheet}
              open={open === 'cols'}
              onOpenChange={(o) => (o ? openPanel('cols') : close())}
              title="Cột hiển thị"
              footer={colsFooter}
              trigger={<Button icon="columns">Cột</Button>}
            >
              <ColumnsPanel config={config} state={working} onChange={change} />
            </PanelHost>
          )}
          {config.views.length > 1 && labelledViews && (
            <div
              role="group"
              aria-label="Kiểu xem"
              className="inline-flex overflow-hidden rounded-control border border-border-strong"
            >
              {LABELLED_ORDER.filter((v) => config.views.includes(v)).map((v) => (
                <Button
                  key={v}
                  icon={v === 'kanban' ? 'viewGrid' : VIEW_ICON[v].icon}
                  variant={visibleView === v ? 'primary' : 'secondary'}
                  className="rounded-none border-0"
                  aria-pressed={visibleView === v}
                  onClick={() => onViewChange(v)}
                >
                  {viewLabels?.[v] ?? VIEW_ICON[v].label}
                </Button>
              ))}
            </div>
          )}
          {config.views.length > 1 && !labelledViews && (
            <div
              role="group"
              aria-label="Kiểu xem"
              className="inline-flex overflow-hidden rounded-control border border-border-strong"
            >
              {config.views.map((v) => (
                <button
                  key={v}
                  type="button"
                  aria-pressed={visibleView === v}
                  aria-label={viewLabels?.[v] ?? VIEW_ICON[v].label}
                  title={viewLabels?.[v] ?? VIEW_ICON[v].label}
                  onClick={() => onViewChange(v)}
                  className={cn(
                    'focus-ring tap flex size-[34px] items-center justify-center border-r border-border last:border-r-0 max-md:size-11',
                    visibleView === v
                      ? inlineFilters
                        ? 'bg-brand-600 text-neutral-0'
                        : 'bg-selected text-brand-800'
                      : 'bg-surface hover:bg-hover',
                  )}
                >
                  <Icon name={viewIcons?.[v] ?? VIEW_ICON[v].icon} />
                </button>
              ))}
            </div>
          )}
        </div>
      </div>

      <div
        className={cn(
          'flex flex-wrap items-center gap-2',
          (noFilterButtons || (inlineFilters && !sheet && config.dateFields.length === 0)) &&
            'hidden',
        )}
      >
        {config.dateFields.length > 0 && (
          <div className="inline-flex flex-wrap gap-0">
            <Select
              label="Trường ngày"
              icon="calendar"
              value={state.dateField}
              onChange={(dateField) => onStateChange({ ...state, dateField })}
              options={config.dateFields.map((f) => ({ value: f.key, label: f.label }))}
              className="rounded-r-none"
            />
            <Select
              label="Khoảng thời gian"
              value={showRange ? CUSTOM : state.datePreset === '' ? 'all' : state.datePreset}
              onChange={(v) => {
                if (v === CUSTOM) return setPickingRange(true);
                setPickingRange(false);
                onStateChange({ ...state, datePreset: v === 'all' ? '' : v });
              }}
              options={[
                ...(config.datePresets ?? DATE_PRESETS).map((p) => ({
                  value: p.key === '' ? 'all' : p.key,
                  label: p.label,
                })),
                { value: CUSTOM, label: 'Tuỳ chọn khoảng ngày…' },
              ]}
              className="-ml-px rounded-l-none"
            />
            {dateRange}
          </div>
        )}
        <div className={cn('ml-auto flex flex-wrap items-center gap-2', sheet && 'w-full')}>
          {/* Lỗi Ra soát nêu ở #1370: bật inlineFilters mà màn có ô ngày thì ba nút hiện HAI lần; ở đây chỉ vẽ khi chưa ở hàng trên. */}
          {mergedFilterMenu && !sheet ? null : sheet ? (
            <div className="grid w-full grid-cols-3 gap-2">{filterButtons}</div>
          ) : inlineFilters ? null : (
            filterButtons
          )}
          {!pagerInToolbar && pagerNode}
        </div>
      </div>

      {!noFilterButtons && (chips.length > 0 || parent) && (
        <div
          className="flex flex-wrap items-center gap-2 border-t border-surface-subtle pt-2"
          aria-label="Điều kiện đang áp dụng"
        >
          {parent && (
            <span className="inline-flex h-control-sm items-center gap-1 rounded-full border border-brand-200 bg-brand-50 pr-1 pl-2.5 text-caption font-medium text-brand-800">
              {parent.entityLabel}: {parent.code}
              <button
                type="button"
                aria-label={`Bỏ điều kiện: ${parent.entityLabel}: ${parent.code}`}
                onClick={parent.onClear}
                className="focus-ring inline-flex size-5 items-center justify-center rounded-full hover:bg-selected"
              >
                <Icon name="close" size={16} />
              </button>
            </span>
          )}
          {chips.map((chip) => (
            <span
              key={chip.id}
              className={cn(
                plainChip(chip)
                  ? PLAIN_CHIP
                  : 'inline-flex h-control-sm items-center gap-1 rounded-full border pr-1 pl-2.5 text-caption font-medium',
                plainChip(chip)
                  ? ''
                  : chip.kind === 'group'
                    ? 'border-info-border bg-info-subtle text-on-info-subtle'
                    : chip.kind === 'search' || chip.kind === 'date'
                      ? 'border-border bg-surface-subtle text-fg'
                      : 'border-brand-200 bg-brand-50 text-brand-800',
              )}
            >
              {chipFace(chip)}
              <button
                type="button"
                aria-label={`Bỏ điều kiện: ${chip.label}`}
                onClick={() => onStateChange(removeChip(state, chip.id))}
                className="focus-ring inline-flex size-5 items-center justify-center rounded-full hover:bg-selected"
              >
                <Icon name="close" size={16} />
              </button>
            </span>
          ))}
          <span className="ml-auto flex items-center gap-4">
            <Button variant="text" onClick={() => onStateChange(clearFilters(state))}>
              Xoá tất cả
            </Button>
            {/* Soi UX TS dòng 8: chip «Save to Favorites» mở thẳng hộp lưu, không bắt bấm thêm một lần trong menu. */}
            <Button variant="text" onClick={() => openPanel('save')}>
              Save to Favorites
            </Button>
          </span>
        </div>
      )}
      {!noFilterButtons && groupIgnored && (
        <p className="text-caption text-fg-muted">Group By chỉ áp cho danh sách</p>
      )}
      {belowToolbar}

      <p className="sr-only" aria-live="polite">
        {chips.length} điều kiện đang áp dụng
      </p>

      {bulk}

      {forbidden ? (
        <div className="rounded-box border border-border bg-surface">
          <ListForbidden {...forbidden} />
        </div>
      ) : error ? (
        <div className="rounded-box border border-border bg-surface">
          <StateView
            kind="error"
            title="Không tải được danh sách"
            headingLevel={2}
            actions={onRetry && <Button onClick={onRetry}>Thử lại</Button>}
          >
            {error}
          </StateView>
        </div>
      ) : visibleView === 'kanban' && kanban ? (
        kanban
      ) : visibleView === 'calendar' && calendar ? (
        calendar
      ) : cards ? (
        cards
      ) : (
        <Table
          caption={config.title}
          columns={columns}
          rows={rows}
          rowKey={rowKey}
          rowLabel={rowLabel}
          loading={loading}
          scopeKey={branchScope}
          groups={tree}
          groupsDefaultOpen={groupsOpenByDefault ?? groupTree === undefined}
          onGroupToggle={onGroupToggle}
          rowMuted={rowMuted}
          onRowClick={onRowClick}
          sort={sort}
          onSortChange={onSortChange}
          selected={selected}
          onSelectedChange={onSelectedChange}
          fitViewport
          empty={
            <StateView
              kind="empty"
              title={
                chips.length > 0
                  ? 'Không có kết quả khớp bộ lọc'
                  : parent
                    ? `Chưa có ${parent.childLabel.toLowerCase()}`
                    : (emptyMessage?.title ?? 'Chưa có dữ liệu')
              }
              headingLevel={2}
              actions={
                chips.length > 0 ? (
                  <Button onClick={() => onStateChange(clearFilters(state))}>Xoá bộ lọc</Button>
                ) : !parent && emptyMessage?.action ? (
                  <Button variant="primary" onClick={emptyMessage.action.onClick}>
                    {emptyMessage.action.label}
                  </Button>
                ) : undefined
              }
            >
              {chips.length > 0
                ? (filteredHint ?? 'Thử bớt điều kiện hoặc đổi từ khoá.')
                : parent
                  ? `${parent.entityLabel} ${parent.code} chưa có ${parent.childLabel.toLowerCase()} nào.`
                  : (emptyMessage?.hint ?? 'Khi có dữ liệu, danh sách sẽ hiện ở đây.')}
            </StateView>
          }
        />
      )}
      {showsTable && rows.length > 0 && pager && (pager.onPrev || pager.onNext) && (
        <div className="flex justify-end">{renderPager(false)}</div>
      )}

      <AdvancedDialog
        open={advanced}
        onOpenChange={setAdvanced}
        config={config}
        conditions={state.conditions}
        onApply={(conditions) => onStateChange({ ...state, conditions })}
      />
    </div>
  );
}
