// GV2-03 Lịch dạy: thẻ buổi (điện thoại, danh sách theo ngày) và lưới theo giờ (máy tính). Nhãn và màu do máy chủ tính (app.session_labels).
import { ClassCode } from './ClassCode';
import { isPastDeadline } from './homeTodoLogic';
import { sessionTarget } from './homeDashboardLogic';
import { useEffect, useRef, useState, type ReactNode } from 'react';
import { Link } from 'react-router';
import { cn } from '../../ui/cn';
import { Icon } from '../../ui/icons';
import {
  bestScrollStart,
  cardLines,
  cardTitle,
  columnHeadParts,
  statusIcon,
  gridHours,
  minutesOf,
  nowMark,
  overlapClusters,
  statusFill,
  statusText,
  timeAndRoom,
} from './scheduleLogic';
import { formatDayHeading, type MySession } from './todayLogic';

// Khung GV2-03_lich_tuan vẽ 44px một giờ; bảy cột thật hẹp hơn, chữ phải xuống dòng nên ô cao hơn để không cắt.
const HOUR_PX = 68; // allow-number: chiều cao một giờ trên lưới (hiển thị)
const MIN_EVENT_PX = 72; // allow-number: chiều cao tối thiểu một ô đủ bốn dòng chữ (anh Trường 08/12)
// Thẻ có mã lớp xuống dòng cao tới ~104px: hai buổi cách nhau ít hơn chừng này thì gom vào một cụm (không cắt, không đè).
const CLUSTER_PX = 104; // allow-number: chiều cao tự nhiên lớn nhất của một thẻ (đo 16/12, mã lớp xuống 2 dòng)
const CLUSTER_MINUTES = Math.ceil((CLUSTER_PX / HOUR_PX) * 60); // allow-number: đổi điểm ảnh sang phút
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

const HEAD = 'flex h-12 flex-col items-center justify-center border-b border-border';
/** Đường kẻ ngang ở từng giờ, thẳng với nhãn trục giờ (khung GV2-03_lich_tuan). */
const HOUR_LINES = {
  backgroundImage: `repeating-linear-gradient(to bottom, var(--divider) 0 1px, transparent 1px ${HOUR_PX}px)`,
};

/**
 * Danh sách thẻ buổi (điện thoại). Chat 08/12 16:08: không tag nhãn (nhãn là trường của buổi, xem ở màn Buổi dạy);
 * nền theo trạng thái như ô lưới giờ, dòng cuối ghi trạng thái.
 */
export function SessionList({
  sessions,
  emptyText,
  metaOf = timeAndRoom,
  extra,
}: {
  sessions: MySession[];
  emptyText: string;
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
      {sessions.map((s) => (
        <li key={s.session_id}>
          <Link
            to={sessionTarget(s, new Date())}
            className={cn(
              'flex min-h-11 items-start gap-2 rounded-control border border-border p-3 hover:underline',
              // Thẻ có dãy tiến độ (kiểu Danh sách, đã chia theo trạng thái) nền trắng: chữ màu của dãy không đủ tương phản trên nền cam.
              extra ? 'bg-surface' : statusFill(s.status_code, isPastDeadline(s, new Date())),
            )}
          >
            <span className="flex min-w-0 flex-1 flex-col gap-1">
              <span className="text-body tabular">{metaOf(s)}</span>
              <span className="font-semibold break-words">{cardTitle(s)}</span>
              {s.my_role === 'TRO_GIANG' && <span className="text-body">Trợ giảng</span>}
              <span className="text-body">{statusText(s)}</span>
              {extra?.(s)}
            </span>
            <Icon name="chevronRight" size={16} />
          </Link>
        </li>
      ))}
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
    // Cửa sổ nhìn thấy được (phút): cuộn tới mốc có nhiều buổi nằm trọn nhất, không chỉ buổi sớm nhất.
    const visible = (el.clientHeight / HOUR_PX) * MINUTES_PER_HOUR;
    const start = bestScrollStart(all, visible) ?? earliest;
    el.scrollTop = Math.max(top(start) - SCROLL_MARGIN_PX, 0);
    // Chỉ cuộn khi đổi khoảng ngày hoặc buổi sớm nhất, không kéo màn theo từng phút.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [rangeKey]);
  const columns = { gridTemplateColumns: `3.5rem repeat(${days.length}, minmax(0, 1fr))` };
  return (
    <div
      ref={scrollRef}
      data-testid="luoi-gio"
      // Vùng cuộn phải bấm phím tới được (axe scrollable-region-focusable): Tab vào rồi dùng mũi tên để cuộn.
      tabIndex={0}
      role="region"
      aria-label="Lưới giờ"
      // Lưới nằm trong thẻ lịch nên không có viền riêng (artifact S02a).
      className="focus-ring max-h-[70vh] overflow-y-auto bg-surface"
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
          </div>
        </div>
        {days.map((d) => {
          return (
            <section
              key={d}
              aria-label={formatDayHeading(d)}
              className={cn('min-w-0 border-l border-border', d === todayKey && 'bg-brand-50')}
            >
              <h2
                className={cn(
                  HEAD,
                  'sticky top-0 z-20 text-center text-caption font-semibold',
                  d === todayKey ? 'bg-brand-50 text-brand-700' : 'bg-surface text-fg-label',
                )}
              >
                {/* Artifact S02a: hai dòng, «Thứ 2» nhỏ xám trên, «07/12» to đậm dưới. */}
                <span aria-hidden="true" className="flex flex-col leading-tight">
                  <span
                    className={cn(
                      'text-caption font-medium',
                      d === todayKey ? 'text-brand-700' : 'text-fg-muted',
                    )}
                  >
                    {columnHeadParts(d).weekday}
                  </span>
                  <span className="text-h3 font-bold tabular">{columnHeadParts(d).date}</span>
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
                  {overlapClusters(byDay[d] ?? [], CLUSTER_MINUTES).map((cluster) => (
                    <li
                      key={cluster.sessions[0]?.session_id}
                      className="absolute inset-x-0 px-0.5"
                      style={{
                        top: top(cluster.start),
                        // Một buổi: chỉ đặt chiều cao TỐI THIỂU (thẻ tự cao theo chữ); cụm nhiều buổi giữ chiều cao cố định.
                        ...(cluster.sessions.length === 1
                          ? {}
                          : {
                              height: Math.max(
                                top(cluster.stop) - top(cluster.start),
                                MIN_EVENT_PX,
                              ),
                            }),
                      }}
                    >
                      {cluster.sessions.length === 1 && cluster.sessions[0] ? (
                        <GridCard
                          session={cluster.sessions[0]}
                          minHeight={Math.max(
                            top(minutesOf(cluster.sessions[0].end_time)) - top(cluster.start),
                            MIN_EVENT_PX,
                          )}
                        />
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

/**
 * Một ô buổi trên lưới giờ (anh Trường 08/12): bốn dòng mã lớp rút gọn · giờ và số buổi · cơ sở, phòng · trạng thái; nền theo trạng thái,
 * không tag nhãn (nhãn là trường của buổi, xem ở Danh sách). Rê chuột hiện mã lớp đầy đủ. `overlap`: buổi trong cụm trùng giờ.
 */
function GridCard({
  session,
  overlap = false,
  className,
  minHeight,
}: {
  session: MySession;
  overlap?: boolean;
  className?: string;
  /** Chiều cao theo giờ của buổi (px): thẻ giữ tối thiểu chừng này, nhưng TỰ CAO thêm khi mã lớp xuống dòng (không cắt dòng cuối). */
  minHeight?: number;
}) {
  const [code, time, place, status] = cardLines(session);
  return (
    <Link
      to={sessionTarget(session, new Date())}
      title={session.class_code}
      style={minHeight === undefined ? undefined : { minHeight }}
      className={cn(
        'flex flex-col overflow-hidden rounded-control border border-border px-1 text-caption break-words hover:underline',
        statusFill(session.status_code, isPastDeadline(session, new Date())),
        className,
      )}
    >
      {overlap && (
        <span className="self-start rounded-tag bg-danger-subtle px-1 font-semibold text-on-danger-subtle">
          Trùng giờ
        </span>
      )}
      <span className="font-semibold">
        <ClassCode code={code} />
      </span>
      <span className="tabular">{time}</span>
      <span>{place}</span>
      <span className="flex items-center gap-1">
        <Icon
          name={statusIcon(session.status_code, isPastDeadline(session, new Date()))}
          size={16}
        />
        {status}
      </span>
      {session.my_role === 'TRO_GIANG' && <span className="sr-only">Trợ giảng</span>}
    </Link>
  );
}
