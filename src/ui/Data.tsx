// Hiển thị dữ liệu: nhãn trạng thái, khung chờ, phân trang, bảng (K03), thanh thao tác hàng loạt.
import {
  useCallback,
  useId,
  useLayoutEffect,
  useRef,
  useState,
  type CSSProperties,
  type MouseEvent,
  type ReactNode,
} from 'react';
import { formatNumber } from '../lib/format';
import { Button, IconButton } from './Button';
import { cn } from './cn';
import { Icon, type IconName } from './icons';
import { NARROW_TABLE, useMedia } from './useMedia';
import { pinnedLefts } from './pinnedLefts';
import { useFitViewport } from './fitViewport';
import { hasHiddenEnd } from './scrollEnd';

export type TagTone = 'neutral' | 'success' | 'warning' | 'danger' | 'info' | 'brand';

// Theo .hmt-tag của gói: cao 22px, bo 4px, chữ 12/500; nền nhạt, chữ đậm đủ tương phản.
const TAG_TONES: Record<TagTone, string> = {
  neutral: 'bg-surface-subtle text-fg-label',
  success: 'bg-success-subtle text-on-success-subtle',
  warning: 'bg-warning-subtle text-on-warning-subtle',
  danger: 'bg-danger-subtle text-on-danger-subtle',
  info: 'bg-info-subtle text-on-info-subtle',
  brand: 'bg-brand-100 text-brand-800',
};

/** Thẻ trạng thái: luôn có chữ, kèm chấm hoặc biểu tượng khi cần (không chỉ dùng màu). */
export function Tag({
  tone = 'neutral',
  icon,
  dot = false,
  wrap = false,
  pill = false,
  children,
}: {
  tone?: TagTone | undefined;
  icon?: IconName | undefined;
  /** Cho xuống dòng (rộng tối đa 8rem, cao tự giãn, chữ canh trái). Mặc định tắt: thẻ một dòng cao 22px. */
  wrap?: boolean | undefined;
  /** Chấm tròn cùng màu chữ ở đầu thẻ (kiểu "Hôm nay 16:00"). */
  dot?: boolean | undefined;
  /** Viên thuốc bo tròn hẳn (chip học sinh cổng Giáo viên, artifact S03). Mặc định bo 4px theo .hmt-tag. */
  pill?: boolean | undefined;
  children: ReactNode;
}) {
  return (
    <span
      className={cn(
        'inline-flex items-center gap-1 text-caption',
        // Artifact S03 .sl .p: cao 24, bo tròn, chữ 12/600.
        pill ? 'h-6 min-w-0 rounded-full px-2.5 font-semibold' : 'rounded-tag px-2 font-medium',
        wrap ? 'min-h-[22px] max-w-32 py-0.5 text-left' : !pill && 'h-[22px]',
        !wrap && 'whitespace-nowrap',
        // Viên thuốc trung tính của cổng GV dùng xám LẠNH của canvas (S03 .sl .p; Chat 10:50 17/12), không xám ấm chung.
        pill && tone === 'neutral'
          ? 'bg-[var(--gv-cool-100)] text-[var(--gv-cool-700)]'
          : TAG_TONES[tone],
      )}
    >
      {dot && <span aria-hidden="true" className="size-2 shrink-0 rounded-full bg-current" />}
      {icon && <Icon name={icon} size={16} />}
      {/* Viên thuốc co được khi hàng chật: chữ dài (ghi chú vận hành) cắt bằng dấu ba chấm thay vì tràn dòng. */}
      {pill ? <span className="truncate">{children}</span> : children}
    </span>
  );
}

/** Mã nghiệp vụ (CO000121, DH-CS1-2610-0001): chữ số đều chiều rộng, màu phụ. */
export function Code({ children }: { children: ReactNode }) {
  return (
    <span className="tabular text-caption font-medium tracking-[0.01em] text-fg-muted">
      {children}
    </span>
  );
}

/** Khung chờ cho nội dung có cấu trúc; tắt hiệu ứng khi người dùng giảm chuyển động. */
export function Skeleton({ className }: { className?: string | undefined }) {
  return (
    <span
      aria-hidden="true"
      className={cn(
        'block h-4 animate-pulse rounded-tag bg-surface-subtle motion-reduce:animate-none',
        className,
      )}
    />
  );
}

/** Phân trang: "1–25 trên 1.287", nút trang trước / sau. Đổi trang giữ nguyên bộ lọc. */
export function Pagination({
  page,
  pageSize,
  total,
  onPageChange,
}: {
  /** Trang hiện tại, tính từ 1. */
  page: number;
  pageSize: number;
  total: number;
  onPageChange: (page: number) => void;
}) {
  const pages = Math.max(1, Math.ceil(total / pageSize));
  const from = total === 0 ? 0 : (page - 1) * pageSize + 1;
  const to = Math.min(total, page * pageSize);
  return (
    <nav
      aria-label="Phân trang"
      className="flex flex-wrap items-center justify-between gap-2 text-caption font-semibold text-fg-muted"
    >
      <p className="tabular" aria-live="polite">
        {formatNumber(from)}–{formatNumber(to)} trên {formatNumber(total)} · {pageSize} dòng mỗi
        trang
      </p>
      {pages > 1 && (
        <div className="flex items-center gap-2">
          <IconButton
            icon="chevronLeft"
            label="Trang trước"
            disabled={page <= 1}
            onClick={() => onPageChange(page - 1)}
          />
          <span className="tabular text-fg" aria-current="page">
            Trang {page}/{pages}
          </span>
          <IconButton
            icon="chevronRight"
            label="Trang sau"
            disabled={page >= pages}
            onClick={() => onPageChange(page + 1)}
          />
        </div>
      )}
    </nav>
  );
}

/** Nút nhóm (Group By) của bảng: tên, số dòng, nhóm con hoặc dòng của nhóm lá. */
export type TableGroup<Row> = {
  key: string;
  label: string;
  count: number;
  children: TableGroup<Row>[];
  rows: Row[];
  /** Nhóm lá tải dòng khi mở (Group By ở máy chủ): đang tải, và nút "Xem thêm" khi còn dòng chưa tải. */
  loading?: boolean | undefined;
  more?: { remaining: number; loading: boolean; onMore: () => void } | undefined;
  /** TẠM (#1472, mig 891): bỏ khi #1472 gộp. Nhóm lá chưa mở được dòng (máy chủ chưa có bộ lọc cho trường này): hiện câu này thay cho dòng. */
  hint?: string | undefined;
};

type DisplayItem<Row> =
  | { kind: 'group'; group: TableGroup<Row>; depth: number; open: boolean }
  | { kind: 'row'; row: Row }
  | { kind: 'more'; group: TableGroup<Row>; depth: number }
  | { kind: 'loading'; group: TableGroup<Row>; depth: number }
  | { kind: 'hint'; group: TableGroup<Row>; depth: number };

/** `toggled`: các nhóm người dùng đã đảo trạng thái so với mặc định (mặc định mở, hoặc đóng khi `defaultOpen` sai). */
function flatten<Row>(
  groups: TableGroup<Row>[],
  toggled: ReadonlySet<string>,
  defaultOpen: boolean,
  depth = 0,
): DisplayItem<Row>[] {
  return groups.flatMap<DisplayItem<Row>>((group) => {
    const open = defaultOpen !== toggled.has(group.key);
    const leaf: DisplayItem<Row>[] = [
      ...group.rows.map((row) => ({ kind: 'row' as const, row })),
      ...(group.loading && group.rows.length === 0
        ? [{ kind: 'loading' as const, group, depth: depth + 1 }]
        : []),
      ...(group.more ? [{ kind: 'more' as const, group, depth: depth + 1 }] : []),
      ...(group.hint ? [{ kind: 'hint' as const, group, depth: depth + 1 }] : []),
    ];
    const inner: DisplayItem<Row>[] = open
      ? group.children.length > 0
        ? flatten(group.children, toggled, defaultOpen, depth + 1)
        : leaf
      : [];
    return [{ kind: 'group' as const, group, depth, open }, ...inner];
  });
}

export type SortState = { key: string; direction: 'asc' | 'desc' } | null;

export type Column<Row> = {
  key: string;
  header: string;
  cell: (row: Row) => ReactNode;
  /** Số, tiền, ngày giờ: canh phải, chữ số đều cột. */
  numeric?: boolean | undefined;
  sortable?: boolean | undefined;
  /** Cột làm tiêu đề thẻ khi bảng thành danh sách thẻ trên điện thoại (mặc định: cột đầu). */
  primary?: boolean | undefined;
  className?: string | undefined;
  /**
   * Ghim trái khi bảng cuộn ngang (Soi UX Đào tạo dòng 62): chỉ các cột ghim liền nhau từ cột đầu mới được ghim,
   * kèm ô chọn nếu bảng chọn được. Tiêu đề nhóm (Group By) cũng dính trái để không thành dòng trống khi cuộn.
   */
  pinned?: boolean | undefined;
  /**
   * Ghim phải khi bảng cuộn ngang (Soi UX Đào tạo dòng 165, 166): cột nút thao tác luôn thấy ở mép phải màn 1280,
   * không phải cuộn mới bấm được. Chỉ có tác dụng khi cột là CỘT CUỐI đang hiện (Soi UX Đào tạo dòng 171): cột giữa bảng
   * mà dính phải thì trượt đè các cột sau nó và cột tên khi cuộn ngang, nên bảng bỏ qua cờ này.
   * 'always' (Điểm danh, Chat 11:54 24/12): cột luôn thấy dù đứng giữa bảng: dính phải khi chưa cuộn tới, cuộn qua thì dính
   * ngay sau các cột ghim trái (không đè cột ghim trái), các cột thường trượt dưới nó.
   */
  pinnedEnd?: boolean | 'always' | undefined;
};

/** Thanh thao tác hàng loạt: hiện khi chọn ít nhất một dòng, đọc số đã chọn cho trình đọc màn hình. */
export function BulkActionBar({
  count,
  onClear,
  children,
  unit,
}: {
  count: number;
  /** Đơn vị sau số đếm (khung SOI2_LOP03_dang_chon: «Đã chọn 3 em»); không có thì chỉ số. */
  unit?: string | undefined;
  onClear: () => void;
  children: ReactNode;
}) {
  if (count === 0) return null;
  return (
    <div className="flex flex-wrap items-center gap-2 rounded-control border border-brand-200 bg-selected px-3 py-2 text-on-selected">
      <p aria-live="polite" className="font-medium">
        Đã chọn {count}
        {unit ? ` ${unit}` : ''}
      </p>
      <div className="flex flex-1 flex-wrap items-center gap-2">{children}</div>
      <Button variant="ghost" onClick={onClear}>
        Bỏ chọn
      </Button>
    </div>
  );
}

// Theo .hmt-table của gói: đầu cột 32px nền xám nhạt, hàng 36px, lề ô 10px (ô đầu, ô cuối 16px).
const CELL = 'px-2.5 align-middle first:pl-4 last:pr-4';
/** Bề rộng tối thiểu mỗi cột của bảng danh sách (rem): đủ cho SĐT, mã, ngày một dòng. */
const LIST_COLUMN_MIN_REM = 7.5; // allow-number: kích thước giao diện; 9 cột ≈ 1080px vừa laptop 1366 có thanh bên (Ra soát 17:11)
const CHECKBOX = 'size-4 accent-[var(--action-primary-bg)]';

/**
 * Bảng danh sách (K03). Dưới 640px tự thành danh sách thẻ: cột đầu là tiêu đề thẻ,
 * các cột khác thành cặp nhãn và giá trị.
 */
export function Table<Row>({
  caption,
  scrollFocusable = false,
  columns,
  rows,
  rowKey,
  rowLabel,
  loading = false,
  empty,
  sort = null,
  onSortChange,
  selected,
  onSelectedChange,
  skeletonRows = 5,
  groups,
  groupsDefaultOpen = true,
  onGroupToggle,
  rowMuted,
  onRowClick,
  keepHeader = false,
  fitViewport = false,
  footer,
  scopeKey,
}: {
  /** Tên bảng cho trình đọc màn hình. */
  caption: string;
  /** Bảng rộng cuộn ngang mà không có ô nào bấm được (Dòng đơn): cho vùng cuộn nhận bàn phím để người dùng bàn phím cuộn được. */
  scrollFocusable?: boolean | undefined;
  columns: Column<Row>[];
  rows: Row[];
  rowKey: (row: Row) => string;
  /** Tên dòng để đọc ô chọn: "Chọn <tên>". */
  rowLabel: (row: Row) => string;
  loading?: boolean | undefined;
  /** Nội dung khi không có dòng nào (StateView gọn). */
  empty: ReactNode;
  sort?: SortState | undefined;
  onSortChange?: ((sort: SortState) => void) | undefined;
  /** Có thì bảng chọn nhiều dòng được. */
  selected?: ReadonlySet<string> | undefined;
  onSelectedChange?: ((selected: Set<string>) => void) | undefined;
  skeletonRows?: number | undefined;
  /** Có thì bảng hiện theo nhóm (Group By), `rows` chỉ dùng để chọn tất cả và đếm. */
  groups?: TableGroup<Row>[] | undefined;
  /** Mặc định các nhóm mở; đặt sai thì mọi nhóm đóng tới khi người dùng mở (nhóm tải dòng khi mở). */
  groupsDefaultOpen?: boolean | undefined;
  /** Báo khi người dùng mở hoặc đóng một nhóm (để tải dòng của nhóm lá). */
  onGroupToggle?: ((key: string, open: boolean) => void) | undefined;
  /** Dòng làm mờ (bản đã gộp: chỉ đọc). */
  rowMuted?: ((row: Row) => boolean) | undefined;
  /** Bấm vào chỗ trống của dòng thì mở bản ghi (bấm nút, liên kết, ô chọn trong dòng vẫn làm việc của chúng). */
  onRowClick?: ((row: Row) => void) | undefined;
  /** Không có dòng nào vẫn hiện đủ đầu cột, `empty` nằm trong thân bảng (hồ sơ 360°: tab trống vẫn thấy cột). */
  keepHeader?: boolean | undefined;
  /**
   * Bảng của màn danh sách (Soi UX 22/12, lô TS-L4): khung bảng cao tối đa vừa màn và tự cuộn cả hai chiều,
   * nên hàng tiêu đề dính trên khi cuộn dọc; mỗi cột có bề rộng tối thiểu nên bật thêm cột thì bảng cuộn ngang
   * trong khung thay vì ép chữ gãy nhiều dòng.
   */
  fitViewport?: boolean | undefined;
  /**
   * Chân hộp bảng (khuôn K03 «SOI2_DS_khuon_2_dong», dao-tao 131): chỉ dùng cùng fitViewport. Nằm TRONG hộp trắng,
   * ở đáy hộp, có vạch trên; phần dòng cuộn riêng bên trên nên chân bảng và hàng tiêu đề cột đứng yên.
   */
  footer?: ReactNode;
  /**
   * Phạm vi dữ liệu (ví dụ cơ sở đang chọn). Đổi phạm vi mà đang tải thì hiện khung chờ, không giữ dòng của phạm vi cũ.
   */
  scopeKey?: string | null | undefined;
}) {
  const [toggled, setToggled] = useState<ReadonlySet<string>>(new Set());
  // Phạm vi của các dòng đang hiện: chỉ cập nhật khi đã tải xong.
  const [shownScope, setShownScope] = useState<string | null>(scopeKey ?? null);
  if (!loading && shownScope !== (scopeKey ?? null)) setShownScope(scopeKey ?? null);
  const items: DisplayItem<Row>[] = groups
    ? flatten(groups, toggled, groupsDefaultOpen)
    : rows.map((row) => ({ kind: 'row' as const, row }));
  const toggleGroup = (key: string) => {
    const next = new Set(toggled);
    if (next.has(key)) next.delete(key);
    else next.add(key);
    setToggled(next);
    onGroupToggle?.(key, groupsDefaultOpen !== next.has(key));
  };
  const narrow = useMedia(NARROW_TABLE);
  const headingId = useId();
  const selectable = selected !== undefined && onSelectedChange !== undefined;
  // Cột ghim: các cột `pinned` liền nhau từ đầu; đo bề rộng tiêu đề thật để đặt vị trí trái, đo lại khi bảng đổi cỡ.
  const firstFree = columns.findIndex((c) => !c.pinned);
  const pinCount = firstFree === -1 ? columns.length : firstFree;
  const pinSlots = pinCount > 0 ? pinCount + (selectable ? 1 : 0) : 0;
  const headCells = useRef<(HTMLTableCellElement | null)[]>([]);
  const [fitBox, fitHeightPx] = useFitViewport(fitViewport === true && !narrow);
  // Khung cuộn (để biết bảng còn phần khuất bên phải không, cho bóng mép cột ghim phải).
  const [boxNode, setBoxNode] = useState<HTMLDivElement | null>(null);
  const [endHidden, setEndHidden] = useState(false);
  // Bảng thường: hộp trắng cũng là khung cuộn. Bảng danh sách (fitViewport): đo chiều cao trên hộp ngoài (có chân bảng),
  // khung cuộn là phần dòng bên trong.
  const boxRef = useCallback(
    (node: HTMLDivElement | null) => {
      if (!fitViewport) setBoxNode(node);
      else fitBox(node);
    },
    [fitBox, fitViewport],
  );
  const [lefts, setLefts] = useState<number[]>([]);
  // Tổng bề rộng các ô ghim trái: chỗ dính trái của cột 'always'.
  const [pinWidth, setPinWidth] = useState(0);
  const columnSig = columns.map((c) => c.key).join(',');
  const isEmpty = !loading && (groups ? groups.length === 0 : rows.length === 0);
  // Bảng (thẻ <table>) đang có trên trang: bảng trống không giữ đầu cột thì chỉ hiện khung trống, không có ô tiêu đề để đo.
  // Phải đo lại khi bảng hiện lại (Ra soát 10:34 24/12: gõ tìm không ra dòng rồi xoá chữ, cả ba cột ghim nhận left 0 và đè nhau).
  const tableShown = !(isEmpty && !keepHeader);
  useLayoutEffect(() => {
    if (pinSlots === 0 || narrow || !tableShown) return;
    const measure = () => {
      const widths = headCells.current.slice(0, pinSlots).map((cell) => cell?.offsetWidth ?? 0);
      const next = pinnedLefts(widths);
      setLefts((prev) => (prev.join(',') === next.join(',') ? prev : next));
      setPinWidth(widths.reduce((a, b) => a + b, 0));
    };
    measure();
    const table = headCells.current[0]?.closest('table');
    if (!table || typeof ResizeObserver === 'undefined') return;
    const observer = new ResizeObserver(measure);
    observer.observe(table);
    return () => observer.disconnect();
  }, [pinSlots, narrow, columnSig, tableShown]);
  const pin = (slot: number, head: boolean): { className?: string; style?: CSSProperties } =>
    slot < pinSlots
      ? {
          className: cn(
            'sticky',
            // Soi UX Đào tạo dòng 171: cột ghim trái nằm TRÊN cột ghim phải (z cao hơn). Bảng hẹp mà cột ghim phải (cột cuối)
            // chạm cột ghim trái (Giờ, Học sinh) thì cột ghim phải chui dưới, không che tên.
            head ? 'z-30 bg-surface-subtle' : 'z-[2] bg-inherit',
            slot === pinSlots - 1 && 'shadow-[inset_-1px_0_0_var(--color-border)]',
          ),
          style: { left: lefts[slot] ?? 0 },
        }
      : {};
  const slotOf = (index: number) => index + (selectable ? 1 : 0);
  // Ghim phải (dòng 165, 166): dính mép phải, nền đặc, vạch trái; bỏ trên điện thoại (bảng thành thẻ).
  // Chỉ cột cuối đang hiện mới ghim (dòng 171): cột giữa dính phải sẽ đè lên các cột đứng sau nó.
  const lastIndex = columns.length - 1;
  // 'always' đứng giữa: dính cả hai phía (trái = sau các cột ghim trái, phải = mép phải), vạch cả hai bên.
  const floats = (column: Column<Row>, index: number) =>
    column.pinnedEnd === 'always' && index !== lastIndex && !narrow;
  const pinEnd = (column: Column<Row>, index: number, head: boolean): string | false =>
    ((column.pinnedEnd !== undefined && column.pinnedEnd !== false && index === lastIndex) ||
      floats(column, index)) &&
    !narrow &&
    cn(
      'sticky right-0',
      floats(column, index)
        ? 'shadow-[inset_1px_0_0_var(--color-border),inset_-1px_0_0_var(--color-border)]'
        : // Tester dòng 31 (Tái tục 1633px): chưa cuộn hết thì cột ghim đè đuôi cột trước; thêm bóng mép trái để thấy còn chữ bên dưới.
          endHidden && boxNode !== null
          ? 'shadow-[inset_1px_0_0_var(--color-border),-8px_0_8px_-6px_rgb(0_0_0/0.18)]'
          : 'shadow-[inset_1px_0_0_var(--color-border)]',
      head ? 'z-20 bg-surface-subtle' : 'z-[1] bg-inherit',
    );
  const endStyle = (column: Column<Row>, index: number, base: CSSProperties | undefined) =>
    floats(column, index) ? { ...base, left: pinWidth } : base;
  const hasPinEnd = columns.some(
    (c, i) =>
      (i === lastIndex && c.pinnedEnd !== undefined && c.pinnedEnd !== false) || floats(c, i),
  );
  // Đo lại khi cuộn, khi khung hay bảng đổi cỡ (đổi cột, tải thêm dòng).
  useLayoutEffect(() => {
    if (!hasPinEnd || narrow || !boxNode) return;
    const measure = () =>
      setEndHidden(hasHiddenEnd(boxNode.scrollLeft, boxNode.clientWidth, boxNode.scrollWidth));
    measure();
    boxNode.addEventListener('scroll', measure, { passive: true });
    const observer = typeof ResizeObserver === 'undefined' ? null : new ResizeObserver(measure);
    observer?.observe(boxNode);
    const table = boxNode.querySelector('table');
    if (table) observer?.observe(table);
    return () => {
      boxNode.removeEventListener('scroll', measure);
      observer?.disconnect();
    };
  }, [hasPinEnd, narrow, boxNode, columnSig, tableShown]);
  const keys = rows.map(rowKey);
  const allSelected = selectable && keys.length > 0 && keys.every((k) => selected.has(k));
  const someSelected = selectable && keys.some((k) => selected.has(k));

  const toggleRow = (key: string) => {
    if (!selectable) return;
    const next = new Set(selected);
    if (next.has(key)) next.delete(key);
    else next.add(key);
    onSelectedChange(next);
  };
  const toggleAll = () => {
    if (!selectable) return;
    const next = new Set(selected);
    if (allSelected) keys.forEach((k) => next.delete(k));
    else keys.forEach((k) => next.add(k));
    onSelectedChange(next);
  };
  const rowClick = (row: Row) =>
    onRowClick
      ? {
          onClick: (event: MouseEvent<HTMLElement>) => {
            if ((event.target as HTMLElement).closest('a,button,input,label,select,textarea'))
              return;
            onRowClick(row);
          },
        }
      : {};
  const toggleSort = (key: string) => {
    if (!onSortChange) return;
    if (sort?.key !== key) onSortChange({ key, direction: 'asc' });
    else if (sort.direction === 'asc') onSortChange({ key, direction: 'desc' });
    else onSortChange(null);
  };

  // Lỗi e2e goi-ban.spec:72 (23/12): đang tải lại mà đã có dòng (giữ dữ liệu cũ khi đổi lọc, tải lại sau khi lưu) thì giữ nguyên
  // dòng, chỉ làm mờ. Trước đây thay cả bảng bằng khung chờ nên nút «⋯» bị gỡ, menu đang mở đóng mất giữa lúc người dùng bấm.
  // Chat 00:10 24/12: đổi cơ sở thì vẫn hiện khung chờ, không để dữ liệu cơ sở cũ nằm lại.
  const sameScope = shownScope === (scopeKey ?? null);
  const hasRows = sameScope && (groups ? groups.length > 0 : rows.length > 0);
  const showSkeleton = loading && !hasRows;
  // Dòng cũ đang mờ thì không bấm được (chọn dòng, nút trên dòng) để không áp nhầm sang bộ lọc mới; menu đang mở nằm ngoài bảng nên vẫn dùng được.
  const dimmed = loading && hasRows;
  const dimClass = dimmed && 'pointer-events-none select-none opacity-60 transition-opacity';
  if (isEmpty && !keepHeader) {
    // Khuôn K03 (dao-tao 131): bảng danh sách trống cũng là hộp trắng kéo tới đáy màn như khi có dòng.
    return (
      <div
        ref={fitViewport ? boxRef : undefined}
        className="rounded-card border border-border bg-surface"
        style={fitHeightPx !== undefined ? { height: fitHeightPx } : undefined}
      >
        {empty}
      </div>
    );
  }

  // Bảng trống giữ đầu cột cũng hiện dạng bảng trên điện thoại (cuộn ngang) vì thẻ không có đầu cột.
  if (narrow && !isEmpty) {
    const first = columns.find((c) => c.primary) ?? columns[0];
    const rest = columns.filter((c) => c !== first);
    const cardList = (
      <ul
        aria-label={caption}
        aria-busy={loading || undefined}
        className={cn('flex flex-col gap-2', dimClass)}
      >
        {showSkeleton
          ? Array.from({ length: skeletonRows }, (_, i) => (
              <li key={i} className="rounded-card border border-border bg-surface p-3">
                <Skeleton className="mb-2 w-1/2" />
                <Skeleton className="w-3/4" />
              </li>
            ))
          : items.map((item) => {
              if (item.kind === 'group') {
                return (
                  <li key={item.group.key} style={{ paddingLeft: `${item.depth * 12}px` }}>
                    <GroupToggle
                      group={item.group}
                      depth={item.depth}
                      open={item.open}
                      onToggle={toggleGroup}
                    />
                  </li>
                );
              }
              if (item.kind === 'loading') {
                return (
                  <li key={`${item.group.key}#loading`} className="p-3">
                    <Skeleton className="w-3/4" />
                  </li>
                );
              }
              if (item.kind === 'hint') {
                return (
                  <li
                    key={`${item.group.key}#hint`}
                    className="p-2 text-caption text-fg-muted"
                    style={{ paddingLeft: `${item.depth * 12}px` }}
                  >
                    {item.group.hint}
                  </li>
                );
              }
              if (item.kind === 'more') {
                return (
                  <li
                    key={`${item.group.key}#more`}
                    style={{ paddingLeft: `${item.depth * 12}px` }}
                  >
                    <MoreButton group={item.group} />
                  </li>
                );
              }
              const row = item.row;
              const key = rowKey(row);
              return (
                <li
                  key={key}
                  {...rowClick(row)}
                  className={cn(
                    'rounded-card border border-border bg-surface p-3',
                    onRowClick && 'cursor-pointer',
                    selectable && selected.has(key) && 'border-l-[3px] border-l-action bg-selected',
                    rowMuted?.(row) && 'text-fg-muted', // Chat 17:25 24/12: chữ phụ đủ tương phản (≥ 4,5), không làm mờ cả dòng
                  )}
                >
                  <div className="flex items-start gap-3">
                    {selectable && (
                      <span className="flex size-11 shrink-0 items-center justify-center">
                        <input
                          type="checkbox"
                          className={CHECKBOX}
                          checked={selected.has(key)}
                          onChange={() => toggleRow(key)}
                          aria-label={`Chọn ${rowLabel(row)}`}
                        />
                      </span>
                    )}
                    <div className="min-w-0 flex-1">
                      <div className="font-medium">{first?.cell(row)}</div>
                      <dl className="mt-2 grid grid-cols-[auto_1fr] gap-x-3 gap-y-1">
                        {rest.map((column) => (
                          <div key={column.key} className="contents">
                            <dt className="text-caption font-semibold text-fg-muted">
                              {column.header}
                            </dt>
                            {/* Soát 390 (Chat 21:00 24/12): mã dài một dòng (CS9-2627-TOAN-K08-CB-A-001) lố mép thẻ; trong thẻ cho xuống dòng. */}
                            <dd
                              className={cn(
                                'min-w-0 [overflow-wrap:anywhere] [&_.whitespace-nowrap]:whitespace-normal',
                                column.numeric && 'tabular',
                              )}
                            >
                              {column.cell(row)}
                            </dd>
                          </div>
                        ))}
                      </dl>
                    </div>
                  </div>
                </li>
              );
            })}
      </ul>
    );
    // Soát chéo code-d 18:44 (#2014): điện thoại vẽ thẻ thay bảng; chân hộp (phân trang) vẫn hiện dưới danh sách thẻ.
    if (!footer) return cardList;
    return (
      <div className="flex flex-col gap-2">
        {cardList}
        <div className="flex justify-end">{footer}</div>
      </div>
    );
  }

  const frame = (
    <div
      ref={fitViewport ? setBoxNode : boxRef}
      className={cn(
        // relative: <caption sr-only> (absolute) nằm trong khung cuộn, không tràn ra kéo dài trang. isolate: tiêu đề bảng
        // dính (z-10) chỉ xếp lớp trong hộp bảng, không bao giờ đè thanh trên (cũng z-10) (Chat 09:37 29/12).
        'relative isolate',
        fitViewport
          ? 'min-h-0 flex-auto overflow-auto'
          : 'overflow-x-auto rounded-box border border-border bg-surface',
      )}
      {...(scrollFocusable || fitViewport
        ? {
            tabIndex: 0,
            role: 'region',
            // Khung cuộn của danh sách ghi «Bảng …» để không trùng nhãn với ô lọc cùng chữ (e2e Sắp hết giờ, CI #1637).
            'aria-label': scrollFocusable ? caption : `Bảng ${caption}`,
          }
        : {})}
    >
      <table
        className="w-full border-collapse text-body"
        style={fitViewport ? { minWidth: `${columns.length * LIST_COLUMN_MIN_REM}rem` } : undefined}
        aria-busy={loading || undefined}
      >
        <caption id={headingId} className="sr-only">
          {caption}
        </caption>
        <thead className="sticky top-0 z-10 bg-surface-subtle text-caption font-semibold text-fg-label">
          <tr className="h-table-head">
            {selectable && (
              <th
                scope="col"
                ref={(node) => {
                  headCells.current[0] = node;
                }}
                className={cn('w-11 px-3 text-left', pin(0, true).className)}
                style={pin(0, true).style}
              >
                <input
                  type="checkbox"
                  className={CHECKBOX}
                  checked={allSelected}
                  ref={(node) => {
                    if (node) node.indeterminate = someSelected && !allSelected;
                  }}
                  onChange={toggleAll}
                  aria-label="Chọn tất cả dòng trong trang"
                />
              </th>
            )}
            {columns.map((column, index) => {
              const active = sort?.key === column.key ? sort.direction : null;
              const pinned = pin(slotOf(index), true);
              return (
                <th
                  key={column.key}
                  ref={(node) => {
                    headCells.current[slotOf(index)] = node;
                  }}
                  style={endStyle(column, index, pinned.style)}
                  scope="col"
                  aria-sort={
                    active === 'asc' ? 'ascending' : active === 'desc' ? 'descending' : undefined
                  }
                  className={cn(
                    CELL,
                    'font-medium whitespace-nowrap',
                    column.numeric ? 'text-right' : 'text-left',
                    pinned.className,
                    pinEnd(column, index, true),
                  )}
                >
                  {column.sortable && onSortChange ? (
                    <button
                      type="button"
                      onClick={() => toggleSort(column.key)}
                      className="focus-ring inline-flex items-center gap-1 rounded-tag"
                    >
                      {column.header}
                      <Icon
                        name={
                          active === 'asc' ? 'sortAsc' : active === 'desc' ? 'sortDesc' : 'sort'
                        }
                        size={16}
                      />
                    </button>
                  ) : (
                    column.header
                  )}
                </th>
              );
            })}
          </tr>
        </thead>
        <tbody className={cn(dimClass)}>
          {isEmpty && (
            <tr>
              <td colSpan={columns.length + (selectable ? 1 : 0)}>{empty}</td>
            </tr>
          )}
          {showSkeleton
            ? Array.from({ length: skeletonRows }, (_, i) => (
                <tr key={i} className="h-row border-b border-surface-subtle last:border-b-0">
                  {selectable && <td className={CELL} />}
                  {columns.map((column) => (
                    <td key={column.key} className={CELL}>
                      <Skeleton className="w-3/4" />
                    </td>
                  ))}
                </tr>
              ))
            : items.map((item) => {
                if (item.kind === 'group') {
                  return (
                    // Khuôn K1_nhom_bang: chỉ nhóm cấp 1 nền be; cấp sau nền trắng; mỗi dòng nhóm có đường kẻ.
                    <tr
                      key={item.group.key}
                      className={cn(
                        'h-[34px] border-b border-border',
                        item.depth === 0 ? 'bg-canvas' : 'bg-surface',
                      )}
                    >
                      <td
                        colSpan={columns.length + (selectable ? 1 : 0)}
                        style={{ paddingLeft: `${16 + item.depth * 20}px` }}
                      >
                        {pinSlots > 0 ? (
                          <div
                            className="sticky w-fit"
                            style={{ left: `${16 + item.depth * 20}px` }}
                          >
                            <GroupToggle
                              group={item.group}
                              depth={item.depth}
                              open={item.open}
                              onToggle={toggleGroup}
                            />
                          </div>
                        ) : (
                          <GroupToggle
                            group={item.group}
                            depth={item.depth}
                            open={item.open}
                            onToggle={toggleGroup}
                          />
                        )}
                      </td>
                    </tr>
                  );
                }
                if (item.kind === 'loading') {
                  return (
                    <tr key={`${item.group.key}#loading`} className="h-row">
                      <td
                        colSpan={columns.length + (selectable ? 1 : 0)}
                        style={{ paddingLeft: `${16 + item.depth * 20}px` }}
                      >
                        <Skeleton className="w-1/3" />
                      </td>
                    </tr>
                  );
                }
                if (item.kind === 'hint') {
                  return (
                    <tr key={`${item.group.key}#hint`} className="h-[34px]">
                      <td
                        colSpan={columns.length + (selectable ? 1 : 0)}
                        className="text-caption text-fg-muted"
                        style={{ paddingLeft: `${16 + item.depth * 20}px` }}
                      >
                        {item.group.hint}
                      </td>
                    </tr>
                  );
                }
                if (item.kind === 'more') {
                  return (
                    <tr key={`${item.group.key}#more`} className="h-[34px]">
                      <td
                        colSpan={columns.length + (selectable ? 1 : 0)}
                        style={{ paddingLeft: `${16 + item.depth * 20}px` }}
                      >
                        <MoreButton group={item.group} />
                      </td>
                    </tr>
                  );
                }
                const row = item.row;
                const key = rowKey(row);
                const isSelected = selectable && selected.has(key);
                return (
                  <tr
                    key={key}
                    {...rowClick(row)}
                    className={cn(
                      'h-row border-b border-surface-subtle last:border-b-0 hover:bg-hover',
                      // Ô ghim lấy nền của dòng (bg-inherit): dòng cần nền đặc để chữ cuộn bên dưới không lộ ra.
                      (pinSlots > 0 || hasPinEnd) && !isSelected && 'bg-surface',
                      onRowClick && 'cursor-pointer',
                      isSelected && 'bg-selected shadow-[inset_3px_0_0_var(--border-selected)]',
                      rowMuted?.(row) && 'text-fg-muted', // Chat 17:25 24/12: chữ phụ đủ tương phản (≥ 4,5), không làm mờ cả dòng
                    )}
                  >
                    {selectable && (
                      <td className={cn(CELL, pin(0, false).className)} style={pin(0, false).style}>
                        <input
                          type="checkbox"
                          className={CHECKBOX}
                          checked={isSelected}
                          onChange={() => toggleRow(key)}
                          aria-label={`Chọn ${rowLabel(row)}`}
                        />
                      </td>
                    )}
                    {columns.map((column, index) => (
                      <td
                        key={column.key}
                        style={endStyle(column, index, pin(slotOf(index), false).style)}
                        className={cn(
                          CELL,
                          'py-1.5',
                          column.numeric && 'tabular text-right whitespace-nowrap',
                          column.className,
                          pin(slotOf(index), false).className,
                          pinEnd(column, index, false),
                        )}
                      >
                        {column.cell(row)}
                      </td>
                    ))}
                  </tr>
                );
              })}
        </tbody>
      </table>
    </div>
  );
  if (!fitViewport) return frame;
  // Khuôn K03 (dao-tao 131, khung SOI2_DS_khuon_2_dong, SOI2_DS_khuon_day_cuon): hộp trắng cao đúng phần còn lại của
  // màn (ít dòng thì nền trắng vẫn kéo tới đáy), phân trang ở đáy hộp; bảng dài thì chỉ phần dòng cuộn.
  // Chưa đo được (lần vẽ đầu, bảng trong hộp thoại nằm ngoài <main>) thì giữ trần cao cũ, hộp theo nội dung.
  return (
    <div
      ref={boxRef}
      className={cn(
        'relative isolate flex flex-col overflow-hidden rounded-box border border-border bg-surface',
        fitHeightPx === undefined && 'max-h-[calc(100dvh-14rem)]',
      )}
      style={fitHeightPx !== undefined ? { height: fitHeightPx } : undefined}
    >
      {frame}
      {footer && (
        <div className="flex flex-none justify-end border-t border-border px-4 py-2">{footer}</div>
      )}
    </div>
  );
}

function GroupToggle<Row>({
  group,
  depth,
  open,
  onToggle,
}: {
  group: TableGroup<Row>;
  depth: number;
  open: boolean;
  onToggle: (key: string) => void;
}) {
  return (
    <button
      type="button"
      aria-expanded={open}
      onClick={() => onToggle(group.key)}
      className={cn(
        'focus-ring tap inline-flex min-h-8 items-center gap-1.5 rounded-control text-left text-body',
        depth === 0 ? 'font-semibold' : 'font-medium',
      )}
    >
      <Icon name={open ? 'chevronDown' : 'chevronRight'} size={16} />
      {group.label}
      <span className="tabular font-medium text-fg-muted">({group.count})</span>
    </button>
  );
}

/** Nút "Xem thêm" cuối một nhóm lá còn dòng chưa tải. */
function MoreButton<Row>({ group }: { group: TableGroup<Row> }) {
  if (!group.more) return null;
  return (
    <Button variant="text" loading={group.more.loading} onClick={group.more.onMore}>
      Xem thêm (còn {group.more.remaining})
    </Button>
  );
}
