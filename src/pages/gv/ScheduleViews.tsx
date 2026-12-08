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
  gridHours,
  labelIcon,
  minutesOf,
  nowMark,
  overlapClusters,
  shortLabel,
  statusTag,
  timeAndRoom,
  type CardEdge,
} from './scheduleLogic';
import { EDGE } from './scheduleEdge';
import { formatDayHeading, hhmm, type MySession } from './todayLogic';

// Khung GV2-03_lich_tuan vẽ 44px một giờ; bảy cột thật hẹp hơn, chữ phải xuống dòng nên ô cao hơn để không cắt.
const HOUR_PX = 68; // allow-number: chiều cao một giờ trên lưới (hiển thị)
const MIN_EVENT_PX = 64; // allow-number: chiều cao tối thiểu một ô đủ ba dòng chữ (khung GV2-03_lich_tuan)
const MIN_EVENT_MINUTES = Math.ceil((MIN_EVENT_PX / HOUR_PX) * 60); // allow-number: đổi điểm ảnh sang phút
const MINUTES_PER_HOUR = 60; // allow-number: đổi đơn vị
/** Khoảng trống phía trên buổi sớm nhất khi lưới tự cuộn tới (hiển thị). */
const SCROLL_MARGIN_PX = 12; // allow-number: khoảng đệm hiển thị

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

/** Khung giờ lưới do máy chủ trả (tham số Cài đặt, migration 809); vắng thì dùng khung dự phòng. */
export type GridFrame = { first?: number | undefined; last?: number | undefined };

/** Lưới theo giờ của một hoặc bảy ngày (máy tính): đủ khung giờ, có thanh cuộn, tự cuộn tới buổi sớm nhất. */
export function TimeGrid(props: {
  days: string[];
  byDay: Record<string, MySession[]>;
  todayKey: string;
  frame?: GridFrame;
}) {
  return <HourGrid {...props} />;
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
  frame = {},
}: {
  days: string[];
  byDay: Record<string, MySession[]>;
  todayKey: string;
  frame?: GridFrame;
}) {
  const all = days.flatMap((d) => byDay[d] ?? []);
  const { first, last } = gridHours(all, frame);
  const hours = Array.from({ length: last - first }, (_, i) => first + i);
  const height = hours.length * HOUR_PX;
  const top = (minutes: number) =>
    ((minutes - first * MINUTES_PER_HOUR) / MINUTES_PER_HOUR) * HOUR_PX;
  const clock = useMinuteClock();
  const mark = days.includes(todayKey) ? nowMark(clock, first, last) : null;
  const markTop = mark ? (mark.offset / MINUTES_PER_HOUR) * HOUR_PX : 0;
  // Anh Trường 08/12: lưới đủ khung giờ, có thanh cuộn; mở lịch (mỗi khoảng ngày một lần) thì tự cuộn tới buổi sớm nhất.
  const scrollRef = useRef<HTMLDivElement>(null);
  const earliest = all.length > 0 ? Math.min(...all.map((s) => minutesOf(s.start_time))) : null;
  const rangeKey = `${days[0] ?? ''}:${days.length}:${earliest ?? ''}`;
  useEffect(() => {
    const el = scrollRef.current;
    if (!el || earliest === null) return;
    el.scrollTop = Math.max(top(earliest) - SCROLL_MARGIN_PX, 0);
    // Chỉ cuộn khi đổi khoảng ngày hoặc buổi sớm nhất, không kéo màn theo từng phút.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [rangeKey]);
  const columns = { gridTemplateColumns: `3.5rem repeat(${days.length}, minmax(0, 1fr))` };
  return (
    <div
      ref={scrollRef}
      data-testid="luoi-gio"
      className="max-h-[70vh] overflow-y-auto rounded-control border border-border bg-surface"
    >
      <div className="grid" style={columns}>
        <div aria-hidden="true" className="flex flex-col">
          <span className={cn(HEAD, 'sticky top-0 z-20 bg-surface')} />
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
                  'sticky top-0 z-20 bg-surface text-center text-caption font-semibold',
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
                    data-testid="vach-bay-gio"
                    aria-hidden="true"
                    className="pointer-events-none absolute inset-x-0 z-10 h-0.5 bg-focus before:absolute before:-top-1 before:-left-1 before:size-2.5 before:rounded-full before:bg-focus"
                    style={{ top: markTop }}
                  />
                )}
                <ul className="relative" style={{ height, ...HOUR_LINES }}>
                  {overlapClusters(byDay[d] ?? [], MIN_EVENT_MINUTES).map((cluster) => (
                    <li
                      key={cluster.sessions[0]?.session_id}
                      className="absolute inset-x-0 px-0.5"
                      style={{
                        top: top(cluster.start),
                        height: Math.max(top(cluster.end) - top(cluster.start), MIN_EVENT_PX),
                      }}
                    >
                      {cluster.sessions.length === 1 && cluster.sessions[0] ? (
                        <GridCard session={cluster.sessions[0]} className="h-full" />
                      ) : (
                        // Dữ liệu cũ còn buổi chồng nhau: xếp dọc trong cùng khoảng giờ, cuộn trong ô nếu không đủ chỗ.
                        <ul
                          aria-label={cluster.overlap ? 'Các buổi trùng giờ' : 'Các buổi liền nhau'}
                          className={cn(
                            'flex h-full flex-col gap-0.5 overflow-y-auto rounded-control',
                            cluster.overlap && 'border-2 border-danger-solid',
                          )}
                        >
                          {cluster.sessions.map((session) => (
                            <li key={session.session_id} className="shrink-0">
                              <GridCard session={session} overlap={cluster.overlap} />
                            </li>
                          ))}
                        </ul>
                      )}
                    </li>
                  ))}
                </ul>
              </div>
            </section>
          );
        })}
      </div>
    </div>
  );
}

/** Một ô buổi trên lưới giờ. `overlap`: buổi nằm trong cụm trùng giờ (dấu đỏ «Trùng giờ»). */
function GridCard({
  session,
  overlap = false,
  className,
}: {
  session: MySession;
  overlap?: boolean;
  className?: string;
}) {
  const labels = session.labels ?? [];
  const second = [session.room_name?.trim() || null, ...labels.map((l) => shortLabel(l.text))]
    .filter(Boolean)
    .join(' · ');
  const full = [timeAndRoom(session), cardTitle(session), ...labels.map((l) => l.text)]
    .filter(Boolean)
    .join('\n');
  return (
    <Link
      to={`/gv/buoi/${session.session_id}`}
      title={full}
      className={cn(
        'flex flex-col overflow-hidden rounded-control border border-l-4 border-border px-1 text-caption break-words hover:bg-surface-subtle',
        // Khung: ô Nháp chỉ viền TRÁI đứt trên nền trang.
        cardEdge(session) === 'nhap'
          ? '[border-left-style:dashed] border-l-border-strong bg-canvas'
          : cn('bg-surface', EDGE[cardEdge(session)]),
        className,
      )}
    >
      {overlap && <span className="font-semibold text-on-danger-subtle">Trùng giờ</span>}
      <span className="tabular text-fg-muted">
        {hhmm(session.start_time)}–{hhmm(session.end_time)}
      </span>
      <span className="font-semibold">{blockTitle(session)}</span>
      <span className="text-fg-muted">{second}</span>
      {/* Mã lớp không hiện trên ô (ô thấp, dòng nhãn bị cắt): còn ở chữ rê chuột và cho trình đọc màn hình. */}
      <span className="sr-only">{session.class_code}</span>
      {session.status_code === 'NHAP' && <span className="sr-only">Nháp</span>}
    </Link>
  );
}
