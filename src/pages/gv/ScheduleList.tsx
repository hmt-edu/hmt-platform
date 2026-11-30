// GV2-03 Lịch dạy, kiểu «Danh sách»: máy tính là bảng, điện thoại là chip trạng thái + thẻ (thay Kanban, khung GV2-03_dt_danh_sach_trang_thai).
// Ba góc nhìn có sẵn: Tuần này (tuần đang chọn), Việc còn nợ, Chưa xuất báo cáo lớp. Chỉ buổi của mình (R-GV-08).
import { useQuery } from '@tanstack/react-query';
import { useState } from 'react';
import { Link, useNavigate } from 'react-router';
import { errorOf, rpc, useDb } from '../../lib/db';
import { Button } from '../../ui/Button';
import { cn } from '../../ui/cn';
import { Table, Tag, type Column } from '../../ui/Data';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { Icon } from '../../ui/icons';
import { SessionList } from './ScheduleViews';
import {
  LIST_SCOPES,
  NOT_EXPORTED_LABEL,
  STATUS_GROUPS,
  activeStatus,
  listOrder,
  progressChips,
  ratioText,
  sessionNumbers,
  type ListScope,
  type ProgressChip,
} from './scheduleListLogic';
import { labelIcon, statusTag, timeAndRoom, typeLabel } from './scheduleLogic';
import { addDays, formatDeadline, type MySession, type MySessionsResult } from './todayLogic';
import { LOOKBACK_DAYS } from './todoLogic';

const ROW_LIMIT = 100; // allow-number: trần số dòng một lần gọi của máy chủ

const dayMonth = (key: string) => `${key.slice(8, 10)}/${key.slice(5, 7)}`; // allow-number: cắt chuỗi yyyy-mm-dd

const COLUMNS: Column<MySession>[] = [
  {
    key: 'date',
    header: 'Ngày',
    primary: true,
    cell: (s) => (
      <Link to={`/gv/buoi/${s.session_id}`} className="font-semibold text-link hover:underline">
        {dayMonth(s.session_date)}
      </Link>
    ),
  },
  {
    key: 'time',
    header: 'Giờ',
    cell: (s) => `${s.start_time.slice(0, 5)}–${s.end_time.slice(0, 5)}`,
  },
  {
    key: 'class',
    header: 'Lớp',
    cell: (s) => (
      <>
        <span className="block">{s.subject_name ?? s.class_code}</span>
        <span className="block text-caption text-fg-muted">{s.class_code}</span>
      </>
    ),
  },
  { key: 'no', header: 'Buổi', cell: (s) => s.session_no ?? typeLabel(s) },
  {
    key: 'present',
    header: 'Có mặt',
    numeric: true,
    cell: (s) => ratioText(sessionNumbers(s).present),
  },
  {
    key: 'review',
    header: 'Nhận xét',
    numeric: true,
    cell: (s) => ratioText(sessionNumbers(s).review),
  },
  {
    key: 'homework',
    header: 'BTVN đã chấm',
    numeric: true,
    cell: (s) => ratioText(sessionNumbers(s).homework),
  },
  {
    key: 'exported',
    header: 'Đã xuất phiếu',
    numeric: true,
    cell: (s) => ratioText(sessionNumbers(s).exported),
  },
  {
    key: 'deadline',
    header: 'Hạn hoàn tất',
    cell: (s) => formatDeadline(s.deadline_at, s.session_date).replace(/^hạn /, ''),
  },
  {
    key: 'status',
    header: 'Trạng thái',
    cell: (s) => {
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
    header: 'Nhãn',
    cell: (s) =>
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

const CHIP_TONE: Record<ProgressChip['state'], string> = {
  done: 'text-on-success-subtle',
  left: 'font-semibold text-on-warning-subtle',
  none: 'text-fg-muted',
};

function ProgressChips({ session }: { session: MySession }) {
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
  narrow,
}: {
  /** Buổi của tuần đang chọn (trang đã tải). */
  week: MySessionsResult;
  todayKey: string;
  narrow: boolean;
}) {
  const supabase = useDb();
  const navigate = useNavigate();
  const [scope, setScope] = useState<ListScope>('tuan');
  const [status, setStatus] = useState<string | null>(null);
  const other = useQuery({
    queryKey: ['gv-schedule-list', scope, todayKey],
    enabled: scope !== 'tuan',
    queryFn: () =>
      rpc<MySessionsResult>(
        supabase,
        'teacher_my_sessions',
        scope === 'no'
          ? { p_mode: 'CAN_LAM', p_limit: ROW_LIMIT }
          : {
              p_mode: 'NGAY',
              p_from: addDays(todayKey, -LOOKBACK_DAYS),
              p_to: todayKey,
              p_labels: [NOT_EXPORTED_LABEL],
              p_limit: ROW_LIMIT,
            },
      ),
  });
  const data = scope === 'tuan' ? week : other.data;
  const rows = listOrder(data?.rows ?? []);
  const current = activeStatus(rows, status);
  const shown = narrow ? rows.filter((s) => s.status_code === current) : rows;

  return (
    <div className="flex flex-col gap-3">
      <div role="group" aria-label="Góc nhìn" className="flex flex-wrap gap-1">
        {LIST_SCOPES.map((item) => (
          <Button
            key={item.value}
            variant={scope === item.value ? 'primary' : 'secondary'}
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
      {scope !== 'tuan' && other.isPending && <Spinner />}
      {scope !== 'tuan' && other.isError && (
        <>
          <Alert tone="danger">{errorOf(other.error).message}</Alert>
          <div>
            <Button onClick={() => void other.refetch()}>Thử lại</Button>
          </div>
        </>
      )}
      {data && (
        <>
          {data.total > data.rows.length && (
            <Alert tone="warning">
              Chỉ hiện {data.rows.length}/{data.total} buổi.
            </Alert>
          )}
          <h2 className="text-body font-semibold">
            {scope === 'no' ? `${data.total} buổi còn nợ việc` : `${data.total} buổi`}
          </h2>
          {narrow && (
            <div role="group" aria-label="Trạng thái buổi" className="flex flex-wrap gap-2">
              {STATUS_GROUPS.map((g) => (
                <Button
                  key={g.code}
                  variant={current === g.code ? 'primary' : 'secondary'}
                  aria-pressed={current === g.code}
                  onClick={() => setStatus(g.code)}
                >
                  {g.label} {rows.filter((s) => s.status_code === g.code).length}
                </Button>
              ))}
            </div>
          )}
          {rows.length === 0 ? (
            <StateView kind="empty" title="Không có buổi nào trong góc nhìn này" headingLevel={2}>
              Chọn góc nhìn khác để xem.
            </StateView>
          ) : narrow ? (
            <>
              <p className="text-caption text-fg-muted">
                ĐD Điểm danh · ND Nội dung buổi · NX Nhận xét · BTVN buổi trước · Phiếu: đã xuất
                phiếu. Dấu tích: đã xong; x/y: còn thiếu; –: không áp dụng.
              </p>
              <SessionList
                sessions={shown}
                emptyText="Không có buổi ở trạng thái này."
                metaOf={(s) => `${dayMonth(s.session_date)} · ${timeAndRoom(s)}`}
                extra={(s) => <ProgressChips session={s} />}
              />
            </>
          ) : (
            <>
              <Table<MySession>
                caption="Danh sách buổi dạy"
                scrollFocusable
                columns={COLUMNS}
                rows={shown}
                rowKey={(s) => s.session_id}
                rowLabel={(s) => `${dayMonth(s.session_date)} ${s.class_code}`}
                onRowClick={(s) => void navigate(`/gv/buoi/${s.session_id}`)}
                empty={null}
              />
              <p className="text-caption text-fg-muted">
                Bấm một dòng để mở màn Buổi dạy. Quá hạn xếp đầu. Số trước dấu / là số em đã xong,
                số sau là số em cần làm.
              </p>
            </>
          )}
        </>
      )}
    </div>
  );
}
