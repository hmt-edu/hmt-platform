// GV2-03 Lịch dạy, kiểu «Kanban» (chỉ máy tính): cột theo trạng thái buổi, CHỈ XEM. Khung GV2-03_kanban và R-GV-18: không kéo thả
// (giáo viên không đổi được trạng thái buổi). Cột «Huỷ» thu gọn, bấm để mở. Dữ liệu là buổi trang đã tải theo góc nhìn và ô «Ngày học»
// (F1, anh Trường 08/12: cùng một lần tải với Lịch, Danh sách); lọc theo trường buổi ở Filters, không còn hàng chip nhãn riêng.
import { useId, useState } from 'react';
import { Link } from 'react-router';
import { Button } from '../../ui/Button';
import { cn } from '../../ui/cn';
import { Tag } from '../../ui/Data';
import { Alert } from '../../ui/Feedback';
import { ProgressChips, type RowFilter } from './ScheduleList';
import { withClassNames } from './classesLogic';
import { EDGE } from './scheduleEdge';
import { CANCELLED_COLUMN, columnWidths, isCancelled, kanbanColumns } from './scheduleListLogic';
import { cardEdge, cardTitle, dayChip, labelIcon, timeAndRoom } from './scheduleLogic';
import type { MySession, MySessionsResult } from './todayLogic';
import { useMyClassList } from './useClassNames';

/** Số thẻ hiện trước khi bấm «Xem thêm N buổi» ở mỗi cột (khung GV2-03_kanban). */
const COLUMN_FIRST = 5; // allow-number: số thẻ theo khung thiết kế

export function ScheduleKanban({
  result,
  filterRows,
}: {
  /** Buổi trang đã tải (góc nhìn, ô «Ngày học», lớp ?lop=), gồm cả buổi Huỷ cho cột «Huỷ». */
  result: MySessionsResult;
  /** Lọc theo ô tìm và Filters của thanh K03 (trang truyền xuống). */
  filterRows?: RowFilter;
}) {
  const [showCancelled, setShowCancelled] = useState(false);
  // Cột đã bấm «Xem thêm» (mã cột).
  const [openColumns, setOpenColumns] = useState<string[]>([]);
  const classes = useMyClassList();
  const named = { ...result, rows: withClassNames(result.rows, classes) };
  // Cảnh báo «Chỉ hiện n/total» so với số buổi máy chủ trả (chưa lọc).
  const loadedCount = named.rows.length;
  const data = { ...named, rows: filterRows ? filterRows(named.rows) : named.rows };
  const columns = kanbanColumns(data.rows);
  const [legendOpen, setLegendOpen] = useState(false);
  const legendId = useId();
  return (
    <div className="flex flex-col gap-3">
      <div className="flex justify-end">
        <Button
          size="sm"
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
          Cột theo trạng thái buổi, chỉ xem: thẻ không kéo thả. Trong mỗi cột, quá hạn xếp đầu, rồi
          còn thiếu, đang diễn ra. Bấm thẻ để mở màn Buổi dạy.
        </p>
      </>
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
