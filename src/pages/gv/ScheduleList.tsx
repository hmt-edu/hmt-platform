// GV2-03 Lịch dạy, kiểu «Danh sách»: máy tính là bảng, điện thoại là chip trạng thái + thẻ (thay Kanban, khung GV2-03_dt_danh_sach_trang_thai).
// Ba góc nhìn có sẵn: Tuần này (tuần đang chọn), Việc còn nợ, Chưa xuất báo cáo lớp. Chỉ buổi của mình (R-GV-08).
import { useState } from 'react';
import { Link, useNavigate } from 'react-router';
import { ListScreen } from '../../list/ListScreen';
import { applyFilters, buildGroupTree } from '../../list/state';
import type { ColumnDef, ListState } from '../../list/types';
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
  listOrder,
  progressChips,
  ratioText,
  sessionNumbers,
  type ListScope,
  type ProgressChip,
} from './scheduleListLogic';
import { labelIcon, statusTag, timeAndRoom, typeLabel } from './scheduleLogic';
import { formatDeadline, type MySession, type MySessionsResult } from './todayLogic';
import { useScopeSessions } from './useScopeSessions';

const dayMonth = (key: string) => `${key.slice(8, 10)}/${key.slice(5, 7)}`; // allow-number: cắt chuỗi yyyy-mm-dd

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
  {
    key: 'class',
    label: 'Lớp',
    render: (s) => (
      <>
        <span className="block">{s.subject_name ?? s.class_code}</span>
        <span className="block text-caption text-fg-muted">{s.class_code}</span>
      </>
    ),
  },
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
    key: 'exported',
    label: 'Đã xuất phiếu',
    numeric: true,
    render: (s) => ratioText(sessionNumbers(s).exported),
  },
  {
    key: 'deadline',
    label: 'Hạn hoàn tất',
    render: (s) => formatDeadline(s.deadline_at, s.session_date).replace(/^hạn /, ''),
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
    render: (s) =>
      s.labels?.length ? (
        <span className="flex flex-wrap gap-1">
          {s.labels.map((l) => (
            <Tag key={l.code} tone={l.tone} icon={labelIcon(l)}>
              {l.text}
            </Tag>
          ))}
        </span>
      ) : (
        '—'
      ),
  },
];

const EMPTY_STATE: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: '',
  datePreset: '',
};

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
  initialScope = 'tuan',
  classId = null,
}: {
  /** Buổi của tuần đang chọn (trang đã tải). */
  week: MySessionsResult;
  weekStart: string;
  todayKey: string;
  narrow: boolean;
  initialScope?: ListScope;
  /** Lọc theo một lớp (?lop=); `week` trang đã tải cũng đã lọc. */
  classId?: string | null;
}) {
  const navigate = useNavigate();
  const [scope, setScope] = useState<ListScope>(initialScope);
  const [status, setStatus] = useState<string | null>(null);
  const [state, setState] = useState<ListState>(EMPTY_STATE);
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
  const config = scheduleListConfig(COLUMNS, loaded, state);
  const rows = applyFilters(loaded, state, config, scheduleSearchText);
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
        onStateChange={setState}
        view="list"
        onViewChange={() => undefined}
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
            <div role="group" aria-label="Góc nhìn" className="flex flex-wrap gap-1">
              {LIST_SCOPES.map((item) => (
                <Button
                  key={item.value}
                  className={CHON_NHOM}
                  aria-pressed={scope === item.value}
                  onClick={() => {
                    setScope(item.value);
                    setStatus(null);
                  }}
                >
                  {item.label}
                </Button>
              ))}
            </div>
            {data && data.total > data.rows.length && (
              <Alert tone="warning">
                Chỉ hiện {data.rows.length}/{data.total} buổi.
              </Alert>
            )}
            {data && (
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
                    onClick={() => setStatus(g.code)}
                  >
                    {g.label} {rows.filter((s) => inStatusChip(s.status_code, g.code)).length}
                  </Button>
                ))}
              </div>
              <p className="text-caption text-fg-muted">
                ĐD Điểm danh · ND Nội dung buổi · NX Nhận xét · BTVN buổi trước · Phiếu: đã xuất
                phiếu. Dấu tích: đã xong; x/y: còn thiếu; –: không áp dụng.
              </p>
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
                <PhoneCards sessions={shown} />
              )}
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
