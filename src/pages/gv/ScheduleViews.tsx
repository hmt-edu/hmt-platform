// GV2-03 Lịch dạy: thẻ buổi (điện thoại, danh sách theo ngày) và lưới theo giờ (máy tính). Nhãn và màu do máy chủ tính (app.session_labels).
import { useEffect, useId, useRef, useState, type ReactNode } from 'react';
import { Link } from 'react-router';
import { Button } from '../../ui/Button';
import { cn } from '../../ui/cn';
import { Tag } from '../../ui/Data';
import { Icon } from '../../ui/icons';
import {
  cardEdge,
  blockTitle,
  cardTitle,
  dayChip,
  gridFits,
  gridHours,
  labelIcon,
  minutesOf,
  nowMark,
  placeInLanes,
  shortLabel,
  statusTag,
  timeAndRoom,
  type CardEdge,
} from './scheduleLogic';
import { EDGE } from './scheduleEdge';
import { formatDayHeading, hhmm, type MySession } from './todayLogic';

const MAX_LANES_WEEK = 2; // allow-number: bảy cột, chia quá hai làn thì ô không còn đọc được (hiển thị)
const MAX_LANES_DAY = 4; // allow-number: một cột rộng, chia tối đa bốn làn (hiển thị)
// Khung GV2-03_lich_tuan vẽ 44px một giờ; bảy cột thật hẹp hơn, chữ phải xuống dòng nên ô cao hơn để không cắt.
const HOUR_PX = 68; // allow-number: chiều cao một giờ trên lưới (hiển thị)
const MIN_EVENT_PX = 64; // allow-number: chiều cao tối thiểu một ô đủ ba dòng chữ (khung GV2-03_lich_tuan)
const MIN_EVENT_MINUTES = Math.ceil((MIN_EVENT_PX / HOUR_PX) * 60); // allow-number: đổi điểm ảnh sang phút
const MINUTES_PER_HOUR = 60; // allow-number: đổi đơn vị

const TICK_MS = 60_000; // allow-number: dời vạch «Bây giờ» mỗi phút (hiển thị)

/** Giờ hiện tại, cập nhật mỗi phút. */
function useMinuteClock(): Date {
  const [now, setNow] = useState(() => new Date());
  useEffect(() => {
    const id = window.setInterval(() => setNow(new Date()), TICK_MS);
    return () => window.clearInterval(id);
  }, []);
  return now;
}

const HEAD = 'flex h-9 items-center justify-center border-b border-border';
/** Đường kẻ ngang ở từng giờ, thẳng với nhãn trục giờ (khung GV2-03_lich_tuan). */
const HOUR_LINES = {
  backgroundImage: `repeating-linear-gradient(to bottom, var(--divider) 0 1px, transparent 1px ${HOUR_PX}px)`,
};

/** Danh sách thẻ buổi. `withStatus`: kèm nhãn Nháp / Đã chốt / Done (kiểu xem Ngày). Chỗ khác, buổi Nháp có viền đứt (xem chú giải). */
export function SessionList({
  sessions,
  emptyText,
  withStatus = false,
  metaOf = timeAndRoom,
  extra,
}: {
  sessions: MySession[];
  emptyText: string;
  withStatus?: boolean;
  /** Dòng đầu thẻ; mặc định giờ và phòng. */
  metaOf?: (s: MySession) => string;
  /** Phần thêm ở cuối thẻ (kiểu «Danh sách»: dãy tiến độ). */
  extra?: (s: MySession) => ReactNode;
}) {
  // Khung điện thoại GV2-03: ngày trống vẫn là một ô có viền.
  if (sessions.length === 0)
    return (
      <p className="rounded-control border border-border bg-surface p-3 text-body text-fg-muted">
        {emptyText}
      </p>
    );
  return (
    <ul className="flex flex-col gap-2">
      {sessions.map((s) => {
        const status = withStatus ? statusTag(s.status_code) : null;
        const labels = s.labels ?? [];
        return (
          <li key={s.session_id}>
            <Link
              to={`/gv/buoi/${s.session_id}`}
              className={cn(
                'flex min-h-11 items-start gap-2 rounded-control border border-l-4 border-border bg-surface p-3 hover:bg-surface-subtle',
                EDGE[cardEdge(s)],
              )}
            >
              <span className="flex min-w-0 flex-1 flex-col gap-1">
                <span className="text-body tabular text-fg-muted">{metaOf(s)}</span>
                <span className="font-semibold break-words">{cardTitle(s)}</span>
                {!status && s.status_code === 'NHAP' && <span className="sr-only">Nháp</span>}
                {s.my_role === 'TRO_GIANG' && (
                  <span className="text-body text-fg-muted">Trợ giảng</span>
                )}
                {(status || labels.length > 0) && (
                  <span className="flex flex-wrap gap-1">
                    {status && (
                      <Tag tone={status.tone} icon={status.icon}>
                        {status.text}
                      </Tag>
                    )}
                    {labels.map((l) => (
                      <Tag key={l.code} tone={l.tone} icon={labelIcon(l)}>
                        {l.text}
                      </Tag>
                    ))}
                  </span>
                )}
                {extra?.(s)}
              </span>
              <Icon name="chevronRight" size={16} />
            </Link>
          </li>
        );
      })}
    </ul>
  );
}

/** Lưới theo giờ của một hoặc bảy ngày (máy tính). */
export function TimeGrid(props: {
  days: string[];
  byDay: Record<string, MySession[]>;
  todayKey: string;
}) {
  const maxLanes = props.days.length === 1 ? MAX_LANES_DAY : MAX_LANES_WEEK;
  return gridFits(props.days, props.byDay, maxLanes, MIN_EVENT_MINUTES) ? (
    <HourGrid {...props} />
  ) : (
    <DayColumns {...props} />
  );
}

/** Khi quá nhiều buổi trùng giờ: mỗi ngày một cột thẻ, thẻ nào cũng đủ rộng để đọc và bấm. */
function DayColumns({
  days,
  byDay,
  todayKey,
}: {
  days: string[];
  byDay: Record<string, MySession[]>;
  todayKey: string;
}) {
  return (
    <div
      className="grid items-start gap-2"
      style={{ gridTemplateColumns: `repeat(${days.length}, minmax(0, 1fr))` }}
    >
      {days.map((d) => (
        <section
          key={d}
          aria-label={formatDayHeading(d)}
          className={cn(
            'flex min-w-0 flex-col gap-2 rounded-control border p-2',
            d === todayKey ? 'border-brand-600' : 'border-border',
          )}
        >
          <h2 className="text-caption font-semibold text-fg-label">{formatDayHeading(d)}</h2>
          <SessionList sessions={byDay[d] ?? []} emptyText="Không có buổi." />
        </section>
      ))}
    </div>
  );
}

const LEGEND: { edge: CardEdge; text: string }[] = [
  { edge: 'warning', text: 'Còn thiếu, Lệch điểm danh, Chưa xuất báo cáo lớp' },
  { edge: 'danger', text: 'Quá hạn' },
  { edge: 'info', text: 'Đang diễn ra' },
  { edge: 'success', text: 'Đúng hạn' },
  { edge: 'neutral', text: 'Không nhãn, Dạy thay' },
  { edge: 'nhap', text: 'Nháp' },
];

/**
 * Chú giải màu viền trái (khung GV2-03_lich_tuan), gập sau nút «?» (A3).
 * `inRow`: máy tính, đặt chung hàng với thanh điều khiển lịch: nút «?» ở cuối hàng, nội dung mở ra thành dòng riêng ngay dưới (cha là flex-wrap).
 */
export function ScheduleLegend({
  inRow = false,
  alwaysOpen = false,
}: {
  inRow?: boolean;
  /** Điện thoại (khung GV2-03_dt_lich_tuan): chú giải mở sẵn, không có nút «?». */
  alwaysOpen?: boolean;
}) {
  const [open, setOpen] = useState(false);
  const id = useId();
  const content = (
    <div
      id={id}
      hidden={!open && !alwaysOpen}
      className={cn(
        'flex flex-wrap items-center gap-x-4 gap-y-1 text-caption text-fg-muted [&[hidden]]:hidden',
        inRow ? 'order-last basis-full' : 'mr-auto',
      )}
    >
      <p className="font-semibold text-fg">Viền trái theo nhãn</p>
      <ul aria-label="Viền trái theo nhãn" className="contents">
        {LEGEND.map((item) => (
          <li key={item.edge} className="flex items-center gap-1">
            <span
              aria-hidden="true"
              className={cn(
                'size-3.5 rounded-tag border border-l-4 border-border-strong bg-surface',
                EDGE[item.edge],
              )}
            />
            {item.text}
          </li>
        ))}
      </ul>
    </div>
  );
  const toggle = (
    <Button
      size="sm"
      aria-label="Chú giải viền trái"
      aria-expanded={open}
      aria-controls={id}
      className={inRow ? 'ml-auto' : undefined}
      onClick={() => setOpen(!open)}
    >
      ?
    </Button>
  );
  if (alwaysOpen) return content;
  if (inRow)
    return (
      <>
        {toggle}
        {content}
      </>
    );
  return (
    <div className="flex flex-wrap items-center justify-end gap-x-4 gap-y-1 text-caption text-fg-muted">
      {content}
      {toggle}
    </div>
  );
}

function HourGrid({
  days,
  byDay,
  todayKey,
}: {
  days: string[];
  byDay: Record<string, MySession[]>;
  todayKey: string;
}) {
  const { first, last } = gridHours(days.flatMap((d) => byDay[d] ?? []));
  const hours = Array.from({ length: last - first }, (_, i) => first + i);
  const height = hours.length * HOUR_PX;
  const top = (time: string) =>
    ((minutesOf(time) - first * MINUTES_PER_HOUR) / MINUTES_PER_HOUR) * HOUR_PX;
  const clock = useMinuteClock();
  const mark = days.includes(todayKey) ? nowMark(clock, first, last) : null;
  const markTop = mark ? (mark.offset / MINUTES_PER_HOUR) * HOUR_PX : 0;
  // B7: mở lịch có hôm nay thì cuộn tới giờ hiện tại, chỉ khi vạch đang ở ngoài màn; mỗi khoảng ngày một lần, không kéo màn theo từng phút.
  const markRef = useRef<HTMLSpanElement>(null);
  const hasMark = mark !== null;
  const rangeKey = `${days[0] ?? ''}:${days.length}`;
  useEffect(() => {
    const el = markRef.current;
    if (!el) return;
    const { top: y } = el.getBoundingClientRect();
    if (y < 0 || y > window.innerHeight) el.scrollIntoView?.({ block: 'center' });
  }, [hasMark, rangeKey]);
  const columns = { gridTemplateColumns: `3.5rem repeat(${days.length}, minmax(0, 1fr))` };
  return (
    <div className="overflow-hidden rounded-control border border-border bg-surface">
      <div className="grid" style={columns}>
        <div aria-hidden="true" className="flex flex-col">
          <span className={HEAD} />
          <div className="relative" style={{ height }}>
            {hours.slice(1).map((h) => (
              <span
                key={h}
                className="absolute right-2 -translate-y-1/2 text-caption tabular text-fg-muted"
                style={{ top: (h - first) * HOUR_PX }}
              >
                {String(h).padStart(2, '0')}:00
              </span>
            ))}
            {mark && (
              <span
                className="absolute right-1 z-10 -translate-y-1/2 rounded-tag bg-focus px-1 text-caption font-semibold tabular text-surface"
                style={{ top: markTop }}
              >
                {mark.label}
              </span>
            )}
          </div>
        </div>
        {days.map((d) => {
          const chip = dayChip(d);
          return (
            <section
              key={d}
              aria-label={formatDayHeading(d)}
              className={cn(
                'min-w-0 border-l border-border',
                d === todayKey && 'bg-surface-subtle',
              )}
            >
              <h2
                className={cn(
                  HEAD,
                  'text-center text-caption font-semibold',
                  d === todayKey ? 'text-brand-800' : 'text-fg-label',
                )}
              >
                <span aria-hidden="true">
                  {chip.weekday} {chip.day}
                </span>
                <span className="sr-only">{formatDayHeading(d)}</span>
              </h2>
              <div className="relative">
                {mark && d === todayKey && (
                  <span
                    ref={markRef}
                    data-testid="vach-bay-gio"
                    aria-hidden="true"
                    className="pointer-events-none absolute inset-x-0 z-10 h-0.5 bg-focus before:absolute before:-top-1 before:-left-1 before:size-2.5 before:rounded-full before:bg-focus"
                    style={{ top: markTop }}
                  />
                )}
                <ul className="relative" style={{ height, ...HOUR_LINES }}>
                  {placeInLanes(byDay[d] ?? [], MIN_EVENT_MINUTES).map(
                    ({ session, lane, lanes }) => {
                      const labels = session.labels ?? [];
                      const second = [
                        session.room_name?.trim() || null,
                        ...labels.map((l) => shortLabel(l.text)),
                      ]
                        .filter(Boolean)
                        .join(' · ');
                      const full = [
                        timeAndRoom(session),
                        cardTitle(session),
                        ...labels.map((l) => l.text),
                      ]
                        .filter(Boolean)
                        .join('\n');
                      return (
                        <li
                          key={session.session_id}
                          className="absolute px-0.5"
                          style={{
                            top: top(session.start_time),
                            height: Math.max(
                              top(session.end_time) - top(session.start_time),
                              MIN_EVENT_PX,
                            ),
                            left: `${(lane / lanes) * 100}%`, // allow-number: đổi tỉ lệ sang phần trăm
                            width: `${100 / lanes}%`, // allow-number: đổi tỉ lệ sang phần trăm
                          }}
                        >
                          <Link
                            to={`/gv/buoi/${session.session_id}`}
                            title={full}
                            className={cn(
                              'flex h-full flex-col overflow-hidden rounded-control border border-l-4 border-border px-1 text-caption break-words hover:bg-surface-subtle',
                              // Khung: ô Nháp chỉ viền TRÁI đứt trên nền trang.
                              cardEdge(session) === 'nhap'
                                ? '[border-left-style:dashed] border-l-border-strong bg-canvas'
                                : cn('bg-surface', EDGE[cardEdge(session)]),
                            )}
                          >
                            <span className="tabular text-fg-muted">
                              {hhmm(session.start_time)}–{hhmm(session.end_time)}
                            </span>
                            <span className="font-semibold">{blockTitle(session)}</span>
                            <span className="text-fg-muted">{second}</span>
                            {/* Mã lớp không hiện trên ô (ô thấp, dòng nhãn bị cắt): còn ở chữ rê chuột và cho trình đọc màn hình. */}
                            <span className="sr-only">{session.class_code}</span>
                            {session.status_code === 'NHAP' && (
                              <span className="sr-only">Nháp</span>
                            )}
                          </Link>
                        </li>
                      );
                    },
                  )}
                </ul>
              </div>
            </section>
          );
        })}
      </div>
    </div>
  );
}
