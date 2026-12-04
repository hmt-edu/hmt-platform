// GV2-03 Lịch dạy, kiểu «Danh sách»: máy tính là bảng, điện thoại là chip trạng thái + thẻ (thay Kanban, khung GV2-03_dt_danh_sach_trang_thai).
// Ba góc nhìn có sẵn: Tuần này (tuần đang chọn), Việc còn nợ, Chưa xuất báo cáo lớp. Chỉ buổi của mình (R-GV-08).
import { useState, type ReactNode } from 'react';
import { Link, useNavigate } from 'react-router';
import { ListScreen } from '../../list/ListScreen';
import { applyFilters, buildGroupTree } from '../../list/state';
import type { ColumnDef, ListState, ViewMode } from '../../list/types';
import { errorOf } from '../../lib/db';
import { Button } from '../../ui/Button';
import { cn } from '../../ui/cn';
import { Tag } from '../../ui/Data';
import { Alert } from '../../ui/Feedback';
import { Icon } from '../../ui/icons';
import { SessionList } from './ScheduleViews';
import { CHON_NHOM } from './chonNhom';
import { scheduleListConfig, scheduleSearchText } from './scheduleListFilters';
import {
  LIST_SCOPES,
  STATUS_CHIPS,
  activeStatus,
  inStatusChip,
  deadlineCountdown,
  listOrder,
  splitLabels,
  progressChips,
  ratioText,
  sessionNumbers,
  type ListScope,
  type ProgressChip,
} from './scheduleListLogic';
import { labelIcon, statusTag, timeAndRoom, typeLabel } from './scheduleLogic';
import type { MySession, MySessionsResult } from './todayLogic';
import { useScopeSessions } from './useScopeSessions';

/** Số thẻ hiện trước khi bấm «Xem thêm» (khung GV2-03_dt_danh_sach_trang_thai). */
const PHONE_FIRST = 5; // allow-number: số thẻ theo khung thiết kế

/** Số nhãn hiện ở cột «Nhãn» (anh Trường 04/12). */
const MAX_LABELS = 2; // allow-number: số nhãn theo chỉ thị

/** Lọc các buổi theo ô tìm và Filters đang chọn ở thanh K03. */
export type RowFilter = (rows: MySession[]) => MySession[];

const dayMonth = (key: string) => `${key.slice(8, 10)}/${key.slice(5, 7)}`; // allow-number: cắt chuỗi yyyy-mm-dd

const DEADLINE_TONE: Record<string, string> = {
  QUA_HAN: 'font-semibold text-on-danger-subtle',
  DUOI_24H: 'font-semibold text-on-warning-subtle',
  CON_HAN: '',
};

/** Hạn hoàn tất dạng đếm; giờ thật nằm trong title để rê chuột xem. */
function DeadlineCell({ session }: { session: MySession }) {
  const d = deadlineCountdown(session.deadline_at, new Date());
  return (
    <span
      className={DEADLINE_TONE[d.state]}
      title={new Date(session.deadline_at).toLocaleString('vi-VN', {
        timeZone: 'Asia/Ho_Chi_Minh',
      })}
    >
      {d.text}
    </span>
  );
}

/** Tối đa 2 nhãn quan trọng nhất; còn lại gộp «+N khác», bấm để xem hết (không mở màn Buổi dạy). */
function LabelsCell({ labels }: { labels: MySession['labels'] & object }) {
  const [all, setAll] = useState(false);
  if (labels.length === 0) return '—';
  const { shown, rest } = splitLabels(labels, all ? labels.length : MAX_LABELS);
  return (
    <span className="flex flex-wrap gap-1">
      {shown.map((l) => (
        <Tag key={l.code} tone={l.tone} icon={labelIcon(l)}>
          {l.text}
        </Tag>
      ))}
      {rest.length > 0 && (
        <button
          type="button"
          title={rest.map((l) => l.text).join(', ')}
          onClick={(e) => {
            e.stopPropagation();
            setAll(true);
          }}
          className="focus-ring inline-flex h-[22px] items-center rounded-tag bg-surface-subtle px-2 text-caption font-medium hover:bg-hover"
        >
          +{rest.length} khác
        </button>
      )}
    </span>
  );
}

const COLUMNS: ColumnDef<MySession>[] = [
  {
    key: 'date',
    label: 'Ngày',
    primary: true,
    locked: true,
    render: (s) => (
      <Link to={`/gv/buoi/${s.session_id}`} className="font-semibold text-link hover:underline">
        {dayMonth(s.session_date)}
      </Link>
    ),
  },
  {
    key: 'time',
    label: 'Giờ',
    render: (s) => `${s.start_time.slice(0, 5)}–${s.end_time.slice(0, 5)}`,
  },
  { key: 'subject', label: 'Môn học', render: (s) => s.subject_name ?? '—' },
  { key: 'class', label: 'Mã lớp', render: (s) => s.class_code },
  { key: 'no', label: 'Buổi', render: (s) => s.session_no ?? typeLabel(s) },
  { key: 'type', label: 'Loại', defaultVisible: false, render: typeLabel },
  {
    key: 'room',
    label: 'Phòng',
    defaultVisible: false,
    render: (s) => s.room_name?.trim() || '—',
  },
  {
    key: 'size',
    label: 'Sĩ số',
    numeric: true,
    defaultVisible: false,
    render: (s) => s.progress?.attendance_total ?? '—',
  },
  {
    key: 'present',
    label: 'Có mặt',
    numeric: true,
    render: (s) => ratioText(sessionNumbers(s).present),
  },
  {
    key: 'review',
    label: 'Nhận xét',
    numeric: true,
    render: (s) => ratioText(sessionNumbers(s).review),
  },
  {
    key: 'homework',
    label: 'BTVN đã chấm',
    numeric: true,
    render: (s) => ratioText(sessionNumbers(s).homework),
  },
  {
    key: 'deadline',
    label: 'Hạn hoàn tất',
    render: (s) => <DeadlineCell session={s} />,
  },
  {
    key: 'status',
    label: 'Trạng thái',
    render: (s) => {
      const t = statusTag(s.status_code);
      return t ? (
        <Tag tone={t.tone} icon={t.icon}>
          {t.text}
        </Tag>
      ) : (
        '—'
      );
    },
  },
  {
    key: 'labels',
    label: 'Nhãn',
    render: (s) => <LabelsCell labels={s.labels ?? []} />,
  },
];

const CHIP_TONE: Record<ProgressChip['state'], string> = {
  done: 'text-on-success-subtle',
  left: 'font-semibold text-on-warning-subtle',
  none: 'text-fg-muted',
};

export function ProgressChips({ session }: { session: MySession }) {
  return (
    <span className="flex flex-wrap gap-x-3 text-body tabular">
      {progressChips(session).map((c) => (
        <span key={c.key} className={cn('flex items-center gap-1', CHIP_TONE[c.state])}>
          {c.state === 'done' && <Icon name="check" size={16} />}
          {c.text}
          {c.state === 'done' && <span className="sr-only"> đã xong</span>}
        </span>
      ))}
    </span>
  );
}

export function ScheduleList({
  week,
  todayKey,
  weekStart,
  narrow,
  scope,
  state,
  onStateChange,
  onScopeChange,
  onSaveView,
  frame,
  classId = null,
}: {
  /** Buổi của tuần đang chọn (trang đã tải). */
  week: MySessionsResult;
  weekStart: string;
  todayKey: string;
  narrow: boolean;
  /** Góc nhìn đang chọn (đặt ở thanh công cụ của trang; cũng nằm trong `state.quick`). */
  scope: ListScope;
  /** Trạng thái danh sách do trang giữ, để «Lưu góc nhìn» lưu cùng bộ lọc. */
  state: ListState;
  onStateChange: (state: ListState) => void;
  /** Chọn một góc nhìn ở hàng «Góc nhìn» dưới thanh công cụ (trang đổi state và sang Danh sách). */
  onScopeChange?: (scope: ListScope) => void;
  /** Mở hộp «Lưu góc nhìn» (bộ lọc yêu thích GV-203). */
  onSaveView?: () => void;
  /**
   * Máy tính: MỘT khung chung cho Lịch, Danh sách, Kanban (cùng thanh công cụ K03 như CRM, cùng khung chứa, nút kiểu xem ở cuối hàng công cụ).
   * Không truyền (điện thoại): chỉ kiểu Danh sách như trước.
   */
  frame?: {
    view: ViewMode;
    onViewChange: (view: ViewMode) => void;
    /** Lịch và Kanban tự tải dữ liệu: nhận hàm lọc theo thanh K03 (ô tìm, Filters) để áp lên các buổi của mình. */
    calendar: (filterRows: RowFilter) => ReactNode;
    kanban: (filterRows: RowFilter) => ReactNode;
  };
  /** Lọc theo một lớp (?lop=); `week` trang đã tải cũng đã lọc. */
  classId?: string | null;
}) {
  const navigate = useNavigate();
  const [status, setStatus] = useState<string | null>(null);
  // Điện thoại: hiện 5 thẻ đầu, «Xem thêm N buổi» mở hết (GV2-03_dt_danh_sach_trang_thai); đổi chip trạng thái thì gập lại.
  const [expanded, setExpanded] = useState(false);
  // Chip «Huỷ» trên điện thoại cần cả buổi Huỷ, mà tuần trang đã tải (dùng chung với Lịch) không có: tự tải lại tuần.
  const withCancelled = narrow && scope === 'tuan';
  const own = scope !== 'tuan' || withCancelled;
  const other = useScopeSessions(
    scope,
    todayKey,
    withCancelled ? { weekStart } : undefined,
    classId,
  );
  const data = own ? other.data : week;
  const loaded = listOrder(data?.rows ?? []);
  const baseConfig = scheduleListConfig(COLUMNS, loaded, state);
  const config = frame
    ? { ...baseConfig, views: ['list', 'kanban', 'calendar' as const] satisfies ViewMode[] }
    : baseConfig;
  const view: ViewMode = frame?.view ?? 'list';
  const filterRows: RowFilter = (all) => applyFilters(all, state, config, scheduleSearchText);
  const rows = filterRows(loaded);
  const filtered = rows.length !== loaded.length;
  const current = activeStatus(rows, status);
  const shown = narrow ? rows.filter((s) => inStatusChip(s.status_code, current)) : rows;
  const groups =
    state.group.length > 0 ? buildGroupTree(shown, state.group, config.groupFields) : null;

  return (
    <div className="flex flex-col gap-3">
      <ListScreen<MySession>
        hideTitle
        applyLabel={(draft) => {
          // Khung GV2-03_dt_loc: «Áp dụng (n buổi)», đếm trên các buổi đã tải theo bản lọc đang chọn.
          const matched = applyFilters(
            loaded,
            draft,
            scheduleListConfig(COLUMNS, loaded, draft),
            scheduleSearchText,
          );
          return `Áp dụng (${matched.length} buổi)`;
        }}
        config={config}
        state={state}
        onStateChange={onStateChange}
        view={view}
        onViewChange={frame?.onViewChange ?? (() => undefined)}
        kanban={frame?.kanban(filterRows)}
        calendar={frame?.calendar(filterRows)}
        rows={rows}
        rowKey={(s) => s.session_id}
        rowLabel={(s) => `${dayMonth(s.session_date)} ${s.class_code}`}
        onRowClick={(s) => void navigate(`/gv/buoi/${s.session_id}`)}
        loading={own && other.isPending}
        error={own && other.isError ? errorOf(other.error).message : null}
        onRetry={() => void other.refetch()}
        groupsOpenByDefault
        emptyMessage={
          filtered
            ? { title: 'Không có buổi nào khớp bộ lọc', hint: 'Bỏ bớt điều kiện để xem thêm.' }
            : { title: 'Không có buổi nào trong góc nhìn này', hint: 'Chọn góc nhìn khác để xem.' }
        }
        belowToolbar={
          <div className="flex flex-col gap-2">
            {frame && onScopeChange && (
              // Góc nhìn (GV2-03): chọn một góc nhìn thì sang Danh sách; dùng chung cho cả ba kiểu xem.
              <div role="group" aria-label="Góc nhìn" className="flex flex-wrap items-center gap-1">
                <span className="text-caption font-semibold text-fg-muted">Góc nhìn:</span>
                {LIST_SCOPES.map((item) => (
                  <Button
                    key={item.value}
                    className={CHON_NHOM}
                    aria-pressed={view !== 'calendar' && scope === item.value}
                    onClick={() => onScopeChange(item.value)}
                  >
                    {item.label}
                  </Button>
                ))}
                {onSaveView && (
                  <Button icon="star" onClick={onSaveView}>
                    Lưu góc nhìn
                  </Button>
                )}
              </div>
            )}
            {view === 'list' && data && data.total > data.rows.length && (
              <Alert tone="warning">
                Chỉ hiện {data.rows.length}/{data.total} buổi.
              </Alert>
            )}
            {view === 'list' && data && (
              <h2 className="text-body font-semibold">
                {filtered
                  ? `${rows.length} buổi khớp bộ lọc`
                  : scope === 'no'
                    ? `${data.total} buổi còn nợ việc`
                    : `${data.total} buổi`}
              </h2>
            )}
          </div>
        }
        cards={
          narrow && rows.length > 0 ? (
            <div className="flex flex-col gap-3">
              <div role="group" aria-label="Trạng thái buổi" className="flex flex-wrap gap-2">
                {STATUS_CHIPS.map((g) => (
                  <Button
                    key={g.code}
                    className={CHON_NHOM}
                    aria-pressed={current === g.code}
                    onClick={() => {
                      setStatus(g.code);
                      setExpanded(false);
                    }}
                  >
                    {g.label} {rows.filter((s) => inStatusChip(s.status_code, g.code)).length}
                  </Button>
                ))}
              </div>
              <details open className="rounded-control border border-border px-3 py-2">
                <summary className="focus-ring tap cursor-pointer text-body font-semibold">
                  Chú giải
                </summary>
                <p className="text-caption text-fg-muted">
                  ĐD Điểm danh · ND Nội dung buổi · NX Nhận xét · BTVN buổi trước · Phiếu: đã xuất
                  phiếu. Dấu tích: đã xong; x/y: còn thiếu; –: không áp dụng.
                </p>
              </details>
              {groups && groups.length > 0 ? (
                groups.map((g) => (
                  <section key={g.key} aria-label={g.label} className="flex flex-col gap-2">
                    <h3 className="text-body font-semibold text-fg-label">
                      {g.label} · {g.count} buổi
                    </h3>
                    {/* Điện thoại nhóm một cấp: cấp hai gộp lại trong thẻ của cấp một. */}
                    <PhoneCards sessions={g.children.flatMap((c) => c.rows).concat(g.rows)} />
                  </section>
                ))
              ) : (
                <>
                  <PhoneCards sessions={expanded ? shown : shown.slice(0, PHONE_FIRST)} />
                  {!expanded && shown.length > PHONE_FIRST && (
                    <Button onClick={() => setExpanded(true)}>
                      {`Xem thêm ${String(shown.length - PHONE_FIRST)} buổi`}
                    </Button>
                  )}
                </>
              )}
              <p className="text-caption text-fg-muted">
                Bấm một dòng để mở màn Buổi dạy. Số trước dấu / là số em đã xong, số sau là số em
                còn cần làm.
              </p>
            </div>
          ) : undefined
        }
      />
      {!narrow && rows.length > 0 && (
        <p className="text-caption text-fg-muted">
          Bấm một dòng để mở màn Buổi dạy. Quá hạn xếp đầu. Số trước dấu / là số em đã xong, số sau
          là số em cần làm.
        </p>
      )}
    </div>
  );
}

function PhoneCards({ sessions }: { sessions: MySession[] }) {
  return (
    <SessionList
      sessions={sessions}
      emptyText="Không có buổi ở trạng thái này."
      metaOf={(s) => `${dayMonth(s.session_date)} · ${timeAndRoom(s)}`}
      extra={(s) => <ProgressChips session={s} />}
    />
  );
}
