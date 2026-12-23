// GV2-03 Lịch dạy, kiểu «Kanban» (chỉ máy tính): cột theo trạng thái buổi, CHỈ XEM. Khung GV2-03_kanban và R-GV-18: không kéo thả
// (giáo viên không đổi được trạng thái buổi). Cột «Huỷ» thu gọn, bấm để mở. Dữ liệu là buổi trang đã tải theo góc nhìn và ô «Ngày học»
// (F1, anh Trường 08/12: cùng một lần tải với Lịch, Danh sách); lọc theo trường buổi ở Filters, không còn hàng chip nhãn riêng.
import { ClassCode } from './ClassCode';
import { sessionTarget } from './homeDashboardLogic';
import { useState } from 'react';
import { Link } from 'react-router';
import { Button, IconButton } from '../../ui/Button';
import { Icon, type IconName } from '../../ui/icons';
import { cn } from '../../ui/cn';
import { Alert } from '../../ui/Feedback';
import type { RowFilter } from './ScheduleList';
import { withClassNames } from './classesLogic';
import {
  CANCELLED_COLUMN,
  columnWidths,
  kanbanColumns,
  kanbanDraftFill,
} from './scheduleListLogic';
import { isPastDeadline } from './homeTodoLogic';
import { dayChip, statusFill, statusText, typeLabel } from './scheduleLogic';
import type { MySession, MySessionsResult } from './todayLogic';
import { useMyClassList } from './useClassNames';

/** Số thẻ hiện trước khi bấm «Xem thêm N buổi» ở mỗi cột (khung GV2-03_kanban). */
const COLUMN_FIRST = 5; // allow-number: số thẻ theo khung thiết kế

/** Chấm màu đầu cột (canvas S02c). */
const DOT: Record<string, string> = {
  DA_CHOT: 'bg-warning-solid',
  DONE: 'bg-brand-500', // artifact S02c: chấm Hoàn thành màu cam (không xanh)
};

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
  return (
    <div className="flex flex-col gap-3">
      <>
        {data.total > loadedCount && (
          <Alert tone="warning">
            Chỉ hiện {loadedCount}/{data.total} buổi.
          </Alert>
        )}
        {/* Canvas S02c: «1–16 / 16 ‹ ›». Kanban tải một lượt đủ buổi của khoảng ngày nên hai mũi tên khoá. */}
        <div className="flex items-center justify-end gap-1 text-body tabular text-fg-muted">
          <span data-testid="kanban-trang">
            {data.rows.length === 0 ? '0' : `1–${String(data.rows.length)}`} / {data.total}
          </span>
          <IconButton icon="chevronLeft" label="Trang trước" disabled />
          <IconButton icon="chevronRight" label="Trang sau" disabled />
        </div>
        <div
          className="grid min-h-[calc(100dvh-16rem)] gap-3"
          style={{
            gridTemplateColumns: columnWidths(
              columns,
              showCancelled ? undefined : CANCELLED_COLUMN,
            ),
          }}
        >
          {columns.map((column) => (
            <section
              key={column.code}
              aria-label={column.label}
              className="flex min-w-0 flex-col gap-2 rounded-control bg-surface-subtle p-2"
            >
              <h2 className="flex items-center justify-between px-1 text-body font-semibold">
                <span className="flex items-center gap-2">
                  <span
                    aria-hidden="true"
                    className={cn('size-2 rounded-full', DOT[column.code] ?? 'bg-neutral-400')}
                  />
                  {column.label}
                </span>
                <span className="tabular text-fg-muted">{column.rows.length}</span>
              </h2>
              {column.code === CANCELLED_COLUMN && column.rows.length > 0 && (
                <Button
                  variant="text"
                  aria-expanded={showCancelled}
                  onClick={() => setShowCancelled((open) => !open)}
                >
                  {showCancelled ? 'Thu gọn' : `Mở cột Huỷ (${String(column.rows.length)})`}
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
      </>
    </div>
  );
}

function Card({ session: s }: { session: MySession }) {
  const day = dayChip(s.session_date);
  const overdue = isPastDeadline(s, new Date());
  const late = overdue && s.status_code === 'DA_CHOT';
  const place = [s.branch_name, s.room_name?.trim()].filter(Boolean).join(' · ');
  const number = s.session_no ? `B${String(s.session_no)}` : typeLabel(s);
  // Artifact S02c: Nháp biểu tượng danh sách (≡), Chốt lịch đồng hồ, Hoàn thành dấu tích, Quá hạn cảnh báo.
  const icon: IconName = late
    ? 'alert'
    : s.status_code === 'DONE'
      ? 'check'
      : s.status_code === 'DA_CHOT'
        ? 'clock'
        : 'viewList';
  return (
    <Link
      to={sessionTarget(s, new Date())}
      draggable={false}
      className={cn(
        // RS-511 L3 (canvas S02c): thẻ tô màu theo trạng thái buổi, cùng bảng màu với ô lịch.
        'flex flex-col gap-0.5 rounded-control p-3 hover:underline',
        kanbanDraftFill(s.status_code) ?? statusFill(s.status_code, overdue),
      )}
    >
      <span className="font-semibold break-words">
        <ClassCode code={s.class_code} />
      </span>
      <span className="text-body tabular text-fg">
        {day.weekday} {day.day}/{s.session_date.slice(5, 7)} · {s.start_time.slice(0, 5)}–
        {s.end_time.slice(0, 5)} · {number}
      </span>
      {place && <span className="text-caption text-fg-label">{place}</span>}
      <span className="flex items-center gap-1 text-body font-semibold">
        <Icon name={icon} size={16} />
        {late ? 'Quá hạn' : statusText(s)}
      </span>
    </Link>
  );
}
