// GV2-03 Lịch dạy, kiểu «Kanban» (chỉ máy tính): cột theo trạng thái buổi, CHỈ XEM. Khung GV2-03_kanban và R-GV-18: không kéo thả
// (giáo viên không đổi được trạng thái buổi), mặc định 7 ngày tới. Cột «Huỷ» thu gọn, bấm để mở.
import { useId, useState } from 'react';
import { Link } from 'react-router';
import { errorOf } from '../../lib/db';
import { Button } from '../../ui/Button';
import { cn } from '../../ui/cn';
import { Tag } from '../../ui/Data';
import { Alert, Spinner } from '../../ui/Feedback';
import { ProgressChips, type RowFilter } from './ScheduleList';
import { CHON_NHOM } from './chonNhom';
import { withClassNames } from './classesLogic';
import { EDGE } from './scheduleEdge';
import {
  CANCELLED_COLUMN,
  LABEL_CHIPS,
  columnWidths,
  isCancelled,
  kanbanColumns,
  withLabels,
  type ListScope,
} from './scheduleListLogic';
import { cardEdge, cardTitle, dayChip, labelIcon, timeAndRoom } from './scheduleLogic';
import type { MySession } from './todayLogic';
import { useMyClassList } from './useClassNames';
import { useScopeSessions } from './useScopeSessions';

/** Số thẻ hiện trước khi bấm «Xem thêm N buổi» ở mỗi cột (khung GV2-03_kanban). */
const COLUMN_FIRST = 5; // allow-number: số thẻ theo khung thiết kế

export function ScheduleKanban({
  scope,
  weekStart,
  todayKey,
  classId = null,
  filterRows,
}: {
  /** Góc nhìn CHUNG của trang (hàng «Góc nhìn» dưới thanh công cụ): Kanban không còn bộ chip góc nhìn riêng, số đếm khớp Danh sách. */
  scope: ListScope;
  /** Thứ Hai của tuần đang chọn trên trang. */
  weekStart: string;
  todayKey: string;
  /** Lọc theo một lớp (?lop=). */
  classId?: string | null;
  /** Lọc theo ô tìm và Filters của thanh K03 (trang truyền xuống). */
  filterRows?: RowFilter;
}) {
  const [showCancelled, setShowCancelled] = useState(false);
  const [labels, setLabels] = useState<string[]>([]);
  // Cột đã bấm «Xem thêm» (mã cột).
  const [openColumns, setOpenColumns] = useState<string[]>([]);
  const other = useScopeSessions(scope, todayKey, { weekStart }, classId);
  const classes = useMyClassList();
  const named = other.data && { ...other.data, rows: withClassNames(other.data.rows, classes) };
  // Cảnh báo «Chỉ hiện n/total» so với số buổi máy chủ trả (chưa lọc).
  const loadedCount = named?.rows.length ?? 0;
  const data = named && { ...named, rows: filterRows ? filterRows(named.rows) : named.rows };
  const columns = data ? kanbanColumns(withLabels(data.rows, labels)) : [];
  const [legendOpen, setLegendOpen] = useState(false);
  const legendId = useId();
  return (
    <div className="flex flex-col gap-3">
      <div role="group" aria-label="Lọc theo nhãn" className="flex flex-wrap items-center gap-1">
        {LABEL_CHIPS.map((chip) => {
          const count = withLabels(data?.rows ?? [], [chip.code]).length;
          return (
            <Button
              key={chip.code}
              className={CHON_NHOM}
              aria-pressed={labels.includes(chip.code)}
              onClick={() =>
                setLabels((now) =>
                  now.includes(chip.code)
                    ? now.filter((c) => c !== chip.code)
                    : [...now, chip.code],
                )
              }
            >
              {chip.label}
              {data && <span className="tabular"> · {count}</span>}
            </Button>
          );
        })}
        {labels.length > 0 && (
          <Button variant="text" onClick={() => setLabels([])}>
            Bỏ lọc nhãn
          </Button>
        )}
        <Button
          size="sm"
          className="ml-auto"
          aria-label="Chú giải tiến độ buổi"
          aria-expanded={legendOpen}
          aria-controls={legendId}
          onClick={() => setLegendOpen(!legendOpen)}
        >
          ?
        </Button>
      </div>
      <p
        id={legendId}
        hidden={!legendOpen}
        className="text-caption text-fg-muted [&[hidden]]:hidden"
      >
        ĐD Điểm danh · ND Nội dung buổi · NX Nhận xét · BTVN buổi trước · Phiếu: đã xuất phiếu. Dấu
        tích: đã xong; x/y: còn thiếu; –: không áp dụng.
      </p>
      {other.isPending && <Spinner />}
      {other.isError && (
        <>
          <Alert tone="danger">{errorOf(other.error).message}</Alert>
          <div>
            <Button onClick={() => void other.refetch()}>Thử lại</Button>
          </div>
        </>
      )}
      {data && (
        <>
          {data.total > loadedCount && (
            <Alert tone="warning">
              Chỉ hiện {loadedCount}/{data.total} buổi.
            </Alert>
          )}
          <div
            className="grid items-start gap-3"
            style={{ gridTemplateColumns: columnWidths(columns) }}
          >
            {columns.map((column) => (
              <section
                key={column.code}
                aria-label={column.label}
                className="flex min-w-0 flex-col gap-2 rounded-control bg-surface-subtle p-2"
              >
                <h2 className="flex items-center justify-between px-1 text-body font-semibold">
                  {column.label}
                  <span className="tabular text-fg-muted">{column.rows.length}</span>
                </h2>
                {column.code === CANCELLED_COLUMN && column.rows.length > 0 && (
                  <Button
                    variant="text"
                    aria-expanded={showCancelled}
                    onClick={() => setShowCancelled((open) => !open)}
                  >
                    {showCancelled ? 'Thu gọn' : 'Mở cột Huỷ'}
                  </Button>
                )}
                {column.rows.length === 0 ? (
                  <p className="px-1 text-caption text-fg-muted">Không có buổi.</p>
                ) : column.code === CANCELLED_COLUMN && !showCancelled ? null : (
                  <>
                    <ul className="flex flex-col gap-2">
                      {(openColumns.includes(column.code)
                        ? column.rows
                        : column.rows.slice(0, COLUMN_FIRST)
                      ).map((s) => (
                        <li key={s.session_id}>
                          <Card session={s} />
                        </li>
                      ))}
                    </ul>
                    {!openColumns.includes(column.code) && column.rows.length > COLUMN_FIRST && (
                      <Button
                        variant="text"
                        onClick={() => setOpenColumns((now) => [...now, column.code])}
                      >
                        {`Xem thêm ${String(column.rows.length - COLUMN_FIRST)} buổi`}
                      </Button>
                    )}
                  </>
                )}
              </section>
            ))}
          </div>
          <p className="text-caption text-fg-muted">
            Cột theo trạng thái buổi, chỉ xem: thẻ không kéo thả. Chọn nhiều nhãn thì hiện buổi có
            một trong các nhãn đó. Trong mỗi cột, quá hạn xếp đầu, rồi còn thiếu, đang diễn ra. Bấm
            thẻ để mở màn Buổi dạy.
          </p>
        </>
      )}
    </div>
  );
}

function Card({ session: s }: { session: MySession }) {
  const day = dayChip(s.session_date);
  return (
    <Link
      to={`/gv/buoi/${s.session_id}`}
      draggable={false}
      className={cn(
        'flex flex-col gap-1 rounded-control border border-l-4 border-border bg-surface p-3 hover:bg-surface-subtle',
        EDGE[cardEdge(s)],
      )}
    >
      <span className="text-caption tabular text-fg-muted">
        {day.weekday} {day.day}/{s.session_date.slice(5, 7)} · {timeAndRoom(s)}
      </span>
      <span className="font-semibold break-words">{cardTitle(s)}</span>
      {isCancelled(s.status_code) && <Tag>{s.status_name ?? 'Huỷ'}</Tag>}
      {(s.labels?.length ?? 0) > 0 && (
        <span className="flex flex-wrap gap-1">
          {s.labels?.map((l) => (
            <Tag key={l.code} tone={l.tone} icon={labelIcon(l)}>
              {l.text}
            </Tag>
          ))}
        </span>
      )}
      {!isCancelled(s.status_code) && <ProgressChips session={s} />}
    </Link>
  );
}
