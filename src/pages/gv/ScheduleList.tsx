// GV2-03 Lịch dạy, kiểu «Danh sách»: máy tính là bảng, điện thoại là chip trạng thái + thẻ (thay Kanban, khung GV2-03_dt_danh_sach_trang_thai).
// Góc nhìn (Tuần này, Việc còn nợ, Chưa xuất báo cáo lớp) nằm trong Filters; hai Favorite mặc định «Quá hạn», «Việc còn nợ». Chỉ buổi của mình (R-GV-08).
import { sessionTarget } from './homeDashboardLogic';
import { useState, type ReactNode } from 'react';
import { Link, useNavigate } from 'react-router';
import { ListScreen } from '../../list/ListScreen';
import { applyFilters, buildGroupTree, type GroupNode } from '../../list/state';
import type { ColumnDef, ListState, ViewMode } from '../../list/types';
import { errorOf } from '../../lib/db';
import { Button } from '../../ui/Button';
import { cn } from '../../ui/cn';
import { Tag } from '../../ui/Data';
import { Alert } from '../../ui/Feedback';
import { Icon } from '../../ui/icons';
import { SessionList } from './ScheduleViews';
import { CHON_NHOM } from './chonNhom';
import { scheduleListConfig } from './scheduleListFilters';
import {
  ALL_TIME_PRESET,
  DEFAULT_FAVORITES,
  SCHEDULE_DATE_PRESETS,
  STATUS_CHIPS,
  activeStatus,
  inStatusChip,
  deadlineCountdown,
  listOrder,
  timeOrder,
  progressChips,
  ratioText,
  sessionNumbers,
  type ListScope,
  type ProgressChip,
} from './scheduleListLogic';
import {
  columnHeadParts,
  deadlineLabel,
  fullDate,
  statusTag,
  timeAndRoom,
  typeLabel,
} from './scheduleLogic';
import {
  classKindName,
  type MySession,
  type MySessionsResult,
  type SessionField,
} from './todayLogic';
import { useScopeSessions } from './useScopeSessions';
import { useStudentSearch } from './useStudentSearch';

/** Số thẻ hiện trước khi bấm «Xem thêm» (khung GV2-03_dt_danh_sach_trang_thai). */
const PHONE_FIRST = 5; // allow-number: số thẻ theo khung thiết kế

/** Mọi buổi nằm dưới một nhóm, dù nhóm có bao nhiêu cấp con. */
function leafRows(node: GroupNode<MySession>): MySession[] {
  return node.rows.concat(node.children.flatMap(leafRows));
}

/** Lọc các buổi theo ô tìm và Filters đang chọn ở thanh K03. */
export type RowFilter = (rows: MySession[]) => MySession[];

const dayMonth = (key: string) => `${key.slice(8, 10)}/${key.slice(5, 7)}`; // allow-number: cắt chuỗi yyyy-mm-dd

const DEADLINE_TONE: Record<string, string> = {
  QUA_HAN: 'font-semibold text-on-danger-subtle',
  DUOI_24H: 'font-semibold text-on-warning-subtle',
  CON_HAN: '',
};

const FIELD_TONE: Record<SessionField['tone'], string> = {
  danger: 'font-semibold text-on-danger-subtle',
  warning: 'font-semibold text-on-warning-subtle',
  success: 'text-on-success-subtle',
  info: '',
  neutral: '',
};

/** Một trường của buổi (máy chủ tính, migration 809): chữ có màu theo mức, không dùng tag. */
function FieldCell({ value }: { value: SessionField | null | undefined }) {
  return value ? <span className={FIELD_TONE[value.tone]}>{value.text}</span> : '—';
}

/**
 * Hạn hoàn tất: buổi chưa xong ghi dạng đếm (anh Trường 04/12), giờ thật nằm trong title để rê chuột xem;
 * buổi đã đóng dấu ghi «Đúng hạn» / «Trễ hạn Xh» của máy chủ; buổi Huỷ, Done chưa có dấu: «—».
 */
export function DeadlineCell({ session }: { session: MySession }) {
  const f = session.fields?.deadline;
  if (!f) return <FieldCell value={f} />;
  if (f.code === 'DUNG_HAN' || f.code === 'TRE_HAN')
    return <FieldCell value={{ ...f, text: deadlineLabel(f.text) }} />;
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

// RS-511 L2 (canvas S02b): mặc định đúng các cột của canvas, mỗi buổi một dòng; cột khác bật ở nút chọn cột.
const COLUMNS: ColumnDef<MySession>[] = [
  {
    key: 'weekday',
    label: 'Thứ',
    locked: true,
    // Artifact S02b: «Thứ 5», «CN» (không «T5»).
    render: (s) => columnHeadParts(s.session_date).weekday,
  },
  {
    key: 'date',
    label: 'Ngày',
    primary: true,
    locked: true,
    render: (s) => (
      // Artifact S02b: «17/12/2026» chữ đen, không cam, không đậm (mã lớp mới là chữ cam).
      <Link to={sessionTarget(s, new Date())} className="text-fg hover:underline">
        {fullDate(s.session_date)}
      </Link>
    ),
  },
  {
    key: 'time',
    label: 'Giờ',
    render: (s) => (
      <span className="whitespace-nowrap">
        {s.start_time.slice(0, 5)}–{s.end_time.slice(0, 5)}
      </span>
    ),
  },
  {
    key: 'class',
    label: 'Mã lớp',
    // Artifact S02b: mã lớp chữ cam. Không thêm liên kết thứ hai: cột Ngày đã mở buổi (một liên kết mỗi dòng).
    render: (s) => (
      <span className="font-semibold whitespace-nowrap text-brand-700">{s.class_code}</span>
    ),
  },
  { key: 'no', label: 'Buổi', render: (s) => s.session_no ?? typeLabel(s) },
  // Artifact S02b: «Chính», không «Buổi chính» (hết gãy dòng ở laptop).
  { key: 'type', label: 'Loại', render: (s) => typeLabel(s).replace(/^Buổi /, '') },
  {
    key: 'branch',
    label: 'Cơ sở',
    render: (s) => <span className="whitespace-nowrap">{s.branch_name ?? '—'}</span>,
  },
  {
    key: 'room',
    label: 'Phòng',

    render: (s) => s.room_name?.trim() || '—',
  },
  {
    key: 'size',
    label: 'Sĩ số',
    numeric: true,
    // Artifact S02b: «15 HS».
    render: (s) =>
      s.progress?.attendance_total === undefined ? '—' : `${s.progress.attendance_total} HS`,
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
  { key: 'subject', defaultVisible: false, label: 'Môn học', render: (s) => s.subject_name ?? '—' },
  {
    key: 'teacher',
    defaultVisible: false,
    label: 'Giáo viên',
    render: (s) => s.teacher_name ?? '—',
  },
  {
    key: 'delivery',
    defaultVisible: false,
    label: 'Hình thức',
    render: (s) => s.delivery_mode_name ?? '—',
  },
  { key: 'kind', defaultVisible: false, label: 'Loại lớp', render: (s) => classKindName(s) ?? '—' },
  {
    key: 'status',
    defaultVisible: false,
    label: 'Trạng thái',
    render: (s) => {
      const t = statusTag(s.status_code);
      return t ? (
        <Tag tone={t.tone} icon={t.icon}>
          {t.text}
        </Tag>
      ) : (
        (s.status_name ?? '—')
      );
    },
  },
  {
    key: 'work',
    defaultVisible: false,
    label: 'Tiến độ việc',
    render: (s) => <FieldCell value={s.fields?.work} />,
  },
  {
    key: 'report',
    defaultVisible: false,
    label: 'Báo cáo lớp',
    render: (s) => <FieldCell value={s.fields?.class_report} />,
  },
  {
    key: 'match',
    defaultVisible: false,
    label: 'Điểm danh khớp vận hành',
    render: (s) => <FieldCell value={s.fields?.attendance_match} />,
  },
  {
    key: 'substitute',
    defaultVisible: false,
    label: 'Dạy thay',
    render: (s) => (s.fields?.substitute ? 'Có' : '—'),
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
  frame,
  classId = null,
}: {
  /** Máy tính: buổi trang đã tải theo góc nhìn và ô «Ngày học»; điện thoại: buổi của tuần đang chọn. */
  week: MySessionsResult;
  weekStart: string;
  todayKey: string;
  narrow: boolean;
  /** Góc nhìn đang chọn (đặt ở thanh công cụ của trang; cũng nằm trong `state.quick`). */
  scope: ListScope;
  /** Trạng thái danh sách do trang giữ, để «Lưu góc nhìn» lưu cùng bộ lọc. */
  state: ListState;
  onStateChange: (state: ListState) => void;
  /**
   * Máy tính: MỘT khung chung cho Lịch, Danh sách, Kanban (cùng thanh công cụ K03 như CRM, cùng khung chứa, nút kiểu xem ở cuối hàng công cụ).
   * Không truyền (điện thoại): chỉ kiểu Danh sách như trước.
   */
  frame?: {
    view: ViewMode;
    onViewChange: (view: ViewMode) => void;
    /** Lịch và Kanban dùng chung dữ liệu trang đã tải: nhận hàm lọc theo thanh K03 (ô tìm, Filters, Ngày học). */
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
  // Máy tính (có `frame`): trang đã tải đúng góc nhìn và khoảng ngày cho cả ba kiểu xem (F1), không gọi thêm.
  // Điện thoại: chip «Huỷ» cần cả buổi Huỷ, mà tuần trang đã tải (dùng chung với Lịch) không có: tự tải lại tuần.
  const withCancelled = narrow && scope === 'tuan';
  const own = !frame && (scope !== 'tuan' || withCancelled);
  const other = useScopeSessions(
    scope,
    todayKey,
    withCancelled ? { weekStart } : undefined,
    classId,
    own,
  );
  const data = own ? other.data : week;
  // Đang nhóm (vd. theo Ngày): xếp theo thời gian để nhóm và dòng trong nhóm tăng dần; không nhóm: việc gấp lên đầu.
  const loaded = (state.group.length > 0 ? timeOrder : listOrder)(data?.rows ?? []);
  const baseConfig = scheduleListConfig(COLUMNS, loaded, state);
  // Ô tìm: môn, mã lớp và tên học sinh (máy chủ dò tên trong các buổi đã tải, mig 1133).
  const scheduleSearchText = useStudentSearch(loaded, state.search);
  // Ô «Ngày học»: kiểu Lịch và góc nhìn theo ngày không có «Tất cả thời gian» (anh Trường 08/12); góc nhìn Việc còn nợ, Chưa xuất
  // báo cáo lớp do máy chủ tải theo góc nhìn nên có thêm «Tất cả thời gian». Điện thoại giữ ô chung như trước.
  const config = frame
    ? {
        ...baseConfig,
        views: ['list', 'kanban', 'calendar' as const] satisfies ViewMode[],
        datePresets:
          frame.view === 'calendar' || scope === 'tuan'
            ? SCHEDULE_DATE_PRESETS
            : [ALL_TIME_PRESET, ...SCHEDULE_DATE_PRESETS],
      }
    : { ...baseConfig, datePresets: undefined };
  const view: ViewMode = frame?.view ?? 'list';
  const filterRows: RowFilter = (all) => applyFilters(all, state, config, scheduleSearchText);
  const rows = filterRows(loaded);
  const filtered = rows.length !== loaded.length;
  const current = activeStatus(rows, status);
  const shown = narrow ? rows.filter((s) => inStatusChip(s.status_code, current)) : rows;
  const groups =
    state.group.length > 0
      ? buildGroupTree(shown, state.group, config.groupFields, 0, '', config.maxGroupLevels)
      : null;

  return (
    <div className="flex flex-col gap-3" data-fit-root="page">
      <ListScreen<MySession>
        hideTitle
        // Artifact S02b: không có nút «Cột» ở máy tính.
        hideColumns={Boolean(frame)}
        mergedFilterMenu={Boolean(frame)}
        // Artifact S02b: «1–44 / 44 ‹ ›» cùng hàng với ô tìm; danh sách tải một lượt đủ buổi nên hai mũi tên khoá.
        pagerInToolbar
        pager={
          view === 'list' && !narrow && data
            ? { from: rows.length === 0 ? 0 : 1, to: rows.length, total: data.total }
            : undefined
        }
        noFilterButtons={view !== 'list'}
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
        labelledViews={Boolean(frame)}
        plainDateChip={Boolean(frame)}
        kanban={frame?.kanban(filterRows)}
        calendar={frame?.calendar(filterRows)}
        rows={rows}
        rowKey={(s) => s.session_id}
        rowLabel={(s) => `${dayMonth(s.session_date)} ${s.class_code}`}
        onRowClick={(s) => void navigate(sessionTarget(s, new Date()))}
        loading={own && other.isPending}
        error={own && other.isError ? errorOf(other.error).message : null}
        onRetry={() => void other.refetch()}
        groupsOpenByDefault
        emptyMessage={
          filtered
            ? { title: 'Không có buổi nào khớp bộ lọc', hint: 'Bỏ bớt điều kiện để xem thêm.' }
            : { title: 'Không có buổi nào trong góc nhìn này', hint: 'Chọn góc nhìn khác để xem.' }
        }
        defaultFavorites={DEFAULT_FAVORITES}
        belowToolbar={
          <div className="flex flex-col gap-2">
            {view === 'list' && data && data.total > data.rows.length && (
              <Alert tone="warning">
                Chỉ hiện {data.rows.length}/{data.total} buổi.
              </Alert>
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
                    <PhoneCards sessions={leafRows(g)} />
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
                Bấm một dòng để mở buổi dạy (buổi đã qua mở Điểm danh). Số trước dấu / là số em đã
                xong, số sau là số em còn cần làm.
              </p>
            </div>
          ) : undefined
        }
      />
      {/* F4: câu này chỉ nói về bảng Danh sách, không hiện ở Lịch, Kanban. */}
      {!narrow && view === 'list' && rows.length > 0 && (
        <p className="text-caption text-fg-muted">
          Hiển thị {rows.length} buổi · Buổi quá hạn và còn thiếu xếp đầu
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
