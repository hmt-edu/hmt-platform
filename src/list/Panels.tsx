// Bốn khung mở ra của K1 (Filters, Group By, Cột, Favorites) và hộp Lọc nâng cao, theo gói thiết kế v2.
// Máy tính: khung nổi, áp dụng ngay. Điện thoại: tấm trượt từ dưới lên, có nút Áp dụng.
import { useId, useState, type DragEvent, type ReactNode } from 'react';
import { fromIsoDate, toIsoDate } from '../lib/dateText';
import { Button, IconButton } from '../ui/Button';
import { cn } from '../ui/cn';
import { Checkbox, Radio, INPUT_CLASS } from '../ui/Field';
import { Icon } from '../ui/icons';
import { Combobox, DateInput } from '../ui/Inputs';
import { Dialog, Drawer, Popover, Select } from '../ui/Overlays';
import {
  GROUP_DATE_LEVEL_LABELS,
  MAX_GROUP_LEVELS,
  blankCondition,
  groupDateLevelOf,
  pruneDependent,
  defaultColumnKeys,
  setGroupDateLevel,
  sortByLabel,
  toggleGroupKey,
  lockedColumnKeys,
  visibleColumnKeys,
} from './state';
import {
  OPERATORS_BY_TYPE,
  type Condition,
  type GroupDateLevel,
  type ListConfig,
  type ListState,
  type Operator,
} from './types';

/**
 * Khung neo dưới nút (máy tính) hoặc tấm trượt dưới màn hình (điện thoại). `footer` chỉ hiện ở tấm trượt
 * (nút Xoá lọc, Áp dụng); trên máy tính các thay đổi có hiệu lực ngay nên không cần.
 */
export function PanelHost({
  sheet,
  open,
  onOpenChange,
  trigger,
  title,
  footer,
  width = 'w-80',
  align = 'end',
  children,
}: {
  sheet: boolean;
  open: boolean;
  onOpenChange: (open: boolean) => void;
  trigger: ReactNode;
  title: string;
  footer?: ReactNode;
  width?: string;
  align?: 'start' | 'end';
  children: ReactNode;
}) {
  if (sheet) {
    return (
      <>
        <span onClick={() => onOpenChange(true)} className="contents">
          {trigger}
        </span>
        <Drawer open={open} onOpenChange={onOpenChange} title={title} side="bottom" footer={footer}>
          <div className="p-4">{children}</div>
        </Drawer>
      </>
    );
  }
  return (
    <Popover
      open={open}
      onOpenChange={onOpenChange}
      align={align}
      className={cn(width, 'p-0')}
      trigger={trigger}
    >
      <div className="flex max-h-[70dvh] flex-col overflow-y-auto">{children}</div>
    </Popover>
  );
}

const SECTION_TITLE = 'text-caption font-semibold text-fg-muted';

/** Filters: lọc nhanh theo nhóm (cùng nhóm HOẶC, khác nhóm VÀ) + lối vào Lọc nâng cao. */
export function QuickFilterPanel<Row>({
  config,
  state,
  onChange,
  onAdvanced,
}: {
  config: ListConfig<Row>;
  state: ListState;
  onChange: (next: ListState) => void;
  onAdvanced: () => void;
}) {
  const toggle = (group: string, value: string, single = false) => {
    const current = state.quick[group] ?? [];
    const next = current.includes(value)
      ? current.filter((v) => v !== value)
      : single
        ? [value]
        : [...current, value];
    const quick = { ...state.quick };
    if (next.length === 0) delete quick[group];
    else quick[group] = next;
    onChange({ ...state, quick });
  };
  return (
    <div className="flex flex-col">
      <p className="px-4 pt-3 pb-1 font-display text-h4">Lọc nhanh</p>
      {config.quickGroups.map((group, index) => (
        <div
          role="group"
          aria-label={group.label}
          key={group.key}
          className={cn('flex flex-col px-4 py-2', index > 0 && 'border-t border-border')}
        >
          <p aria-hidden="true" className={cn(SECTION_TITLE, 'mb-1')}>
            {group.label}
          </p>
          {group.options.map((option) => (
            <div key={option.value}>
              {/* Nhóm chỉ chọn được một thì vẽ nút tròn. */}
              {group.single ? (
                <Radio
                  name={`quick-${group.key}`}
                  label={option.label}
                  checked={(state.quick[group.key] ?? []).includes(option.value)}
                  onChange={() => toggle(group.key, option.value, true)}
                />
              ) : (
                <Checkbox
                  label={option.label}
                  checked={(state.quick[group.key] ?? []).includes(option.value)}
                  onChange={() => toggle(group.key, option.value)}
                />
              )}
              {option.hint && (
                <p className="-mt-1 pl-6 text-caption text-fg-muted">{option.hint}</p>
              )}
            </div>
          ))}
        </div>
      ))}
      {config.filterFields.length > 0 && (
        <button
          type="button"
          onClick={onAdvanced}
          className="focus-ring tap flex min-h-11 items-center gap-2 border-t border-border px-4 text-left text-body hover:bg-hover"
        >
          <Icon name="config" size={16} />
          <span className="flex-1">Lọc nâng cao…</span>
          <Icon name="chevronRight" size={16} className="text-fg-muted" />
        </button>
      )}
    </div>
  );
}

/** Group By: chọn tới số cấp tối đa của màn theo thứ tự bấm; bấm lại để bỏ (cấp sau dồn lên); đủ cấp thì các trường còn lại mờ. Trường ngày có ô chọn mức gom. */
export function GroupPanel<Row>({
  config,
  state,
  onChange,
}: {
  config: ListConfig<Row>;
  state: ListState;
  onChange: (next: ListState) => void;
}) {
  const maxLevels = config.maxGroupLevels ?? MAX_GROUP_LEVELS;
  // Màn chỉ một cấp thì không khoá trường nào: bấm trường khác là đổi.
  const single = maxLevels === 1;
  const full = !single && state.group.length >= maxLevels;
  const order = state.group.map((k) => config.groupFields.find((f) => f.key === k)?.label ?? k);
  const toggle = (key: string) =>
    onChange({ ...state, group: toggleGroupKey(state.group, key, maxLevels) });
  // Số cấp bị giới hạn (nhỏ hơn số trường) thì hiện câu nhắc có số cấp; màn không giới hạn (Lịch dạy GV) thì nhắc chung.
  const limited = config.maxGroupLevels === undefined || maxLevels < config.groupFields.length;
  return (
    <div className="flex flex-col">
      <p className="px-4 pt-3 pb-1 font-display text-h4">Nhóm theo</p>
      {/* Khuôn K1_nhom, K1_nhom0: dòng «Thứ tự nhóm» ở đầu bảng, có đường kẻ ngăn với danh sách trường. */}
      <p className="mb-1 border-b border-border px-4 pb-2 text-body">
        <span className="text-fg-muted">Thứ tự nhóm: </span>
        {order.length > 0 ? (
          <b className="font-semibold">{order.join(' › ')}</b>
        ) : (
          <span className="text-fg-muted">chưa chọn</span>
        )}
      </p>
      <ul className="flex flex-col px-2 pb-1">
        {sortByLabel(config.groupFields).map((field) => {
          const level = state.group.indexOf(field.key);
          const picked = level >= 0;
          const dim = full && !picked;
          return (
            <li key={field.key}>
              <button
                type="button"
                aria-pressed={picked}
                aria-disabled={dim || undefined}
                onClick={() => toggle(field.key)}
                className={cn(
                  'focus-ring tap flex min-h-9 w-full items-center gap-2 rounded-control px-2 text-left text-body',
                  dim ? 'cursor-not-allowed text-fg-disabled' : 'hover:bg-hover',
                  picked && 'bg-brand-50 font-semibold',
                )}
              >
                <span className="flex size-5 shrink-0 items-center justify-center">
                  {picked && <Icon name="checkMark" size={16} className="text-link" />}
                </span>
                <span className="flex-1">{field.label}</span>
                {picked && (
                  <span className="tabular rounded-full bg-selected px-2 text-caption text-on-selected">
                    Cấp {level + 1}
                  </span>
                )}
              </button>
              {picked && field.dateLevel && (
                // TẠM: chờ khung Design cho ô mức gom ngày (anh OK Q-14 16:36 17/12); dùng ô chọn chuẩn như bảng Filters.
                <div className="px-2 pb-2 pl-9">
                  <Select
                    label={`Mức gom của ${field.label}`}
                    value={groupDateLevelOf(state, field.key)}
                    onChange={(next) =>
                      onChange(setGroupDateLevel(state, field.key, next as GroupDateLevel))
                    }
                    options={(Object.keys(GROUP_DATE_LEVEL_LABELS) as GroupDateLevel[]).map(
                      (k) => ({
                        value: k,
                        label: GROUP_DATE_LEVEL_LABELS[k],
                      }),
                    )}
                  />
                </div>
              )}
            </li>
          );
        })}
      </ul>
      <p className="mt-1 border-t border-border px-4 pt-2 pb-3 text-caption text-fg-muted">
        {!limited
          ? 'Chọn nhiều cấp, theo thứ tự bấm. Bấm lại để bỏ.'
          : single
            ? 'Chọn 1 trường để nhóm, bấm trường khác để đổi.'
            : full
              ? `Đã đủ ${String(maxLevels)} cấp. Bỏ một trường để chọn trường khác. Bấm lại một trường để bỏ chọn.`
              : `Chọn tối đa ${String(maxLevels)} cấp, theo thứ tự bấm. Bấm lại để bỏ.`}
      </p>
    </div>
  );
}

/** Cột hiển thị: tick cột, kéo hoặc dùng nút mũi tên để đổi thứ tự, Mặc định. Cột khoá luôn hiện. */
export function ColumnsPanel<Row>({
  config,
  state,
  onChange,
}: {
  config: ListConfig<Row>;
  state: ListState;
  onChange: (next: ListState) => void;
}) {
  const visible = visibleColumnKeys(config, state);
  const locked = config.columns.filter((c) => c.locked);
  const pinned = lockedColumnKeys(config);
  // Danh sách hiển thị: cột đang hiện theo thứ tự, rồi các cột đang ẩn theo khai báo; cột khoá `pinEnd` ở cuối cùng.
  const fresh = [
    ...visible.filter((k) => !pinned.end.includes(k)),
    ...config.columns.filter((c) => !visible.includes(c.key)).map((c) => c.key),
    ...pinned.end,
  ];
  // Tester 24/12: tick xong mục nhảy chỗ (cột vừa hiện lên khối trên, cột vừa ẩn xuống khối dưới), dễ bấm nhầm.
  // Panel đang mở thì giữ nguyên thứ tự đang thấy; chỉ kéo, mũi tên hoặc «Mặc định» mới đổi chỗ.
  const [stable, setStable] = useState<string[] | null>(null);
  const order =
    stable && stable.length === fresh.length && fresh.every((k) => stable.includes(k))
      ? stable
      : fresh;
  const [dragging, setDragging] = useState<string | null>(null);

  const commit = (nextOrder: string[], nextVisible: string[]) => {
    const shown = nextOrder.filter((k) => nextVisible.includes(k));
    setStable(nextOrder);
    onChange({ ...state, columns: shown });
  };
  const toggle = (key: string) => {
    const next = visible.includes(key) ? visible.filter((k) => k !== key) : [...visible, key];
    commit(order, next);
  };
  const move = (key: string, delta: number) => {
    const from = order.indexOf(key);
    const to = from + delta;
    if (to < 0 || to >= order.length) return;
    const next = [...order];
    next.splice(from, 1);
    next.splice(to, 0, key);
    // Cột khoá đứng đầu, cột khoá `pinEnd` đứng cuối: không cho chen qua chúng.
    if (to < pinned.start.length || to >= order.length - pinned.end.length) return;
    commit(next, visible);
  };
  const drop = (event: DragEvent, targetKey: string) => {
    event.preventDefault();
    if (!dragging || dragging === targetKey) return;
    const next = order.filter((k) => k !== dragging);
    next.splice(next.indexOf(targetKey), 0, dragging);
    commit(next, visible);
    setDragging(null);
  };

  return (
    <div className="flex flex-col">
      <div className="flex items-baseline justify-between px-4 pt-3 pb-1">
        <p className="font-display text-h4">Cột hiển thị</p>
        <p className="tabular text-caption text-fg-muted">
          {visible.length} / {config.columns.length}
        </p>
      </div>
      <ul className="flex flex-col px-2">
        {order.map((key) => {
          const column = config.columns.find((c) => c.key === key);
          if (!column) return null;
          const on = visible.includes(key);
          return (
            <li
              key={key}
              draggable={!column.locked}
              onDragStart={() => setDragging(key)}
              onDragOver={(e) => !column.locked && e.preventDefault()}
              onDrop={(e) => !column.locked && drop(e, key)}
              className="flex min-h-9 items-center gap-1 rounded-control hover:bg-hover"
            >
              <span aria-hidden="true" className="flex w-5 justify-center text-fg-muted">
                ⠿
              </span>
              <label className="flex min-h-9 flex-1 items-center gap-2 max-md:min-h-11">
                <input
                  type="checkbox"
                  checked={on}
                  disabled={column.locked}
                  onChange={() => toggle(key)}
                  className="focus-ring size-4 accent-[var(--action-primary-bg)]"
                />
                <span className="text-body">{column.label}</span>
              </label>
              {column.locked ? (
                <Icon name="forbidden" size={16} className="mr-2 text-fg-muted" />
              ) : (
                on && (
                  <span className="flex">
                    <IconButton
                      icon="sortAsc"
                      label={`Đưa lên: ${column.label}`}
                      onClick={() => move(key, -1)}
                    />
                    <IconButton
                      icon="sortDesc"
                      label={`Đưa xuống: ${column.label}`}
                      onClick={() => move(key, 1)}
                    />
                  </span>
                )
              )}
            </li>
          );
        })}
      </ul>
      <p className="px-4 pt-1 pb-2 text-caption text-fg-muted">
        Tick để hiện hoặc ẩn. Kéo tay nắm bên trái hoặc dùng nút mũi tên để đổi thứ tự.
        {locked.length > 0 && ` ${locked.map((c) => c.label).join(' và ')} luôn hiện.`}
      </p>
      <div className="flex justify-end border-t border-border px-4 py-3">
        <Button
          onClick={() => {
            setStable(null);
            onChange({ ...state, columns: defaultColumnKeys(config) });
          }}
        >
          Mặc định
        </Button>
      </div>
    </div>
  );
}

/** Hộp Lọc nâng cao: các dòng điều kiện nối bằng VÀ, gộp với lọc nhanh đang chọn. */
export function AdvancedDialog<Row>({
  open,
  onOpenChange,
  config,
  conditions,
  onApply,
}: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  config: ListConfig<Row>;
  conditions: Condition[];
  onApply: (conditions: Condition[]) => void;
}) {
  if (!open) return null;
  return (
    <AdvancedBody
      onOpenChange={onOpenChange}
      config={config}
      initial={conditions}
      onApply={onApply}
    />
  );
}

function AdvancedBody<Row>({
  onOpenChange,
  config,
  initial,
  onApply,
}: {
  onOpenChange: (open: boolean) => void;
  config: ListConfig<Row>;
  initial: Condition[];
  onApply: (conditions: Condition[]) => void;
}) {
  const first = config.filterFields[0];
  const [rows, setRows] = useState<Condition[]>(initial);
  // Báo lỗi ô nhập từ lần bấm Áp dụng đầu tiên (đang gõ dở thì chưa báo).
  const [tried, setTried] = useState(false);
  const errorOfRow = (row: Condition) =>
    typeof row.value === 'string' && row.value.trim() !== ''
      ? config.filterFields.find((f) => f.key === row.field)?.validate?.(row.value.trim())
      : undefined;
  const update = (id: string, patch: Partial<Condition>) =>
    setRows((current) =>
      pruneDependent(
        current.map((r) => (r.id === id ? { ...r, ...patch } : r)),
        config.filterFields,
      ),
    );

  return (
    <Dialog
      open
      wide
      onOpenChange={onOpenChange}
      title="Lọc nâng cao"
      footer={
        <>
          <Button
            onClick={() => {
              onApply([]);
              onOpenChange(false);
            }}
          >
            Xoá lọc
          </Button>
          <Button
            variant="primary"
            onClick={() => {
              if (rows.some((row) => errorOfRow(row) !== undefined)) {
                setTried(true);
                return;
              }
              onApply(rows);
              onOpenChange(false);
            }}
          >
            Áp dụng
          </Button>
        </>
      }
    >
      {rows.length === 0 && (
        <p className="text-fg-muted">Chưa có điều kiện nào. Bấm “Thêm điều kiện”.</p>
      )}
      <ul className="flex flex-col gap-2">
        {rows.map((row, index) => {
          const field = config.filterFields.find((f) => f.key === row.field);
          const type = field?.type ?? 'text';
          return (
            <li
              key={row.id}
              className="grid grid-cols-[1fr_auto] items-start gap-2 md:grid-cols-[1fr_1fr_2fr_auto]"
            >
              <Select
                label={`Trường, điều kiện ${index + 1}`}
                value={row.field}
                onChange={(key) => {
                  const next = config.filterFields.find((f) => f.key === key);
                  if (next) update(row.id, { ...blankCondition(next), id: row.id });
                }}
                options={sortByLabel(config.filterFields).map((f) => ({
                  value: f.key,
                  label: f.label,
                }))}
              />
              <Select
                label={`Phép so sánh, điều kiện ${index + 1}`}
                value={row.op}
                onChange={(op) => update(row.id, { op: op as Operator })}
                options={OPERATORS_BY_TYPE[type]
                  .filter((o) => !field?.ops || field.ops.includes(o.op))
                  .map((o) => ({ value: o.op, label: o.label }))}
              />
              <div className="col-span-2 md:col-span-1">
                <ValueInput
                  index={index}
                  type={type}
                  options={field?.narrow?.(rows) ?? field?.options}
                  value={row.value}
                  error={tried ? errorOfRow(row) : undefined}
                  onChange={(value) => update(row.id, { value })}
                />
              </div>
              <IconButton
                icon="trash"
                label={`Xoá điều kiện ${index + 1}`}
                className="row-start-1 col-start-2 md:col-start-4"
                onClick={() => setRows((current) => current.filter((r) => r.id !== row.id))}
              />
            </li>
          );
        })}
      </ul>
      <div>
        <Button
          variant="text"
          icon="plus"
          disabled={!first}
          onClick={() => first && setRows((current) => [...current, blankCondition(first)])}
        >
          Thêm điều kiện
        </Button>
      </div>
      <p className="text-caption text-fg-muted">
        Bản ghi phải khớp tất cả các điều kiện. Bộ lọc này gộp với các lọc nhanh đang chọn.
      </p>
    </Dialog>
  );
}

function ValueInput({
  index,
  type,
  options,
  value,
  error,
  onChange,
}: {
  index: number;
  type: 'text' | 'select' | 'multi' | 'date';
  options: { value: string; label: string }[] | undefined;
  value: string | string[];
  error?: string | undefined;
  onChange: (value: string | string[]) => void;
}) {
  const errorId = useId();
  const label = `Giá trị, điều kiện ${index + 1}`;
  if (type === 'select') {
    return (
      <Select
        label={label}
        value={typeof value === 'string' ? value : ''}
        onChange={onChange}
        options={options ?? []}
        placeholder="Chọn…"
      />
    );
  }
  if (type === 'multi') {
    return (
      <Combobox
        compact
        multiple
        label={label}
        placeholder="Chọn…"
        options={options ?? []}
        value={Array.isArray(value) ? value : []}
        onChange={onChange}
      />
    );
  }
  if (type === 'date') {
    // Ngày lưu dạng "yyyy-mm-dd"; hiện và gõ luôn là dd/mm/yyyy (không phụ thuộc ngôn ngữ trình duyệt).
    return (
      <DateInput
        compact
        label={label}
        value={typeof value === 'string' ? fromIsoDate(value) : null}
        onChange={(date) => onChange(date ? toIsoDate(date) : '')}
      />
    );
  }
  return (
    // Nhãn chỉ để đọc màn hình, như các ô khác trong hàng (nhãn hiện ra làm lệch hàng).
    <>
      <input
        type="text"
        aria-label={label}
        aria-invalid={error ? true : undefined}
        aria-describedby={error ? errorId : undefined}
        className={INPUT_CLASS}
        value={typeof value === 'string' ? value : ''}
        onChange={(e) => onChange(e.target.value)}
      />
      {error && (
        <p id={errorId} role="alert" className="mt-1 text-caption text-danger">
          {error}
        </p>
      )}
    </>
  );
}
