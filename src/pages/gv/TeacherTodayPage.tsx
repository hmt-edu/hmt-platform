// GV2-04 Trang chủ (cổng giáo viên), phần 1: đầu trang, khung «Buổi tiếp theo», danh sách «Hôm nay».
// Khối «Việc sắp trễ hạn» (R-V2-37) giữ tới khi dựng «Việc cần làm» ở phần sau. Máy chủ quyết buổi nào hiện, nhãn và số tiến độ.
import { useQuery } from '@tanstack/react-query';
import { useEffect, useState } from 'react';
import { Link } from 'react-router';
import { errorOf, rpc, useDb } from '../../lib/db';
import { useAuth } from '../../lib/auth/authContext';
import { vnDayBounds } from '../../lib/vnDay';
import { Button, ButtonLink } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { Alert, StateView } from '../../ui/Feedback';
import {
  addDays,
  formatDayHeading,
  formatDeadline,
  hhmm,
  hoursLeftText,
  sessionTitle,
  urgentSessions,
  type MySession,
  type MySessionsResult,
} from './todayLogic';
import {
  HOME_WINDOW_DAYS,
  countdown,
  nextSessionOf,
  progressLine,
  progressTiles,
  timeRange,
} from './homeLogic';
import { cardTitle, labelIcon, statusTag } from './scheduleLogic';
import { GvForbidden } from './GvForbidden';
import { HomeMyTickets } from './HomeMyTickets';
import { HomeWeek } from './HomeWeek';
import { isForbidden } from './forbidden';

const ROW_LIMIT = 100; // allow-number: trần số dòng một lần gọi của máy chủ; một tuần dạy không tới mức này
const TICK_MS = 60_000; // allow-number: làm mới đếm ngược mỗi phút (hiển thị)

/** Giờ hiện tại, cập nhật mỗi phút để đếm ngược không đứng yên. */
function useNow(): Date {
  const [now, setNow] = useState(() => new Date());
  useEffect(() => {
    const id = window.setInterval(() => setNow(new Date()), TICK_MS);
    return () => window.clearInterval(id);
  }, []);
  return now;
}

export function TeacherTodayPage() {
  const supabase = useDb();
  const { claims } = useAuth();
  const now = useNow();
  const todayKey = vnDayBounds().dateKey;
  // Một lần gọi cho cả hôm nay và 7 ngày tới.
  const query = useQuery({
    queryKey: ['gv-home', todayKey],
    queryFn: () =>
      rpc<MySessionsResult>(supabase, 'teacher_my_sessions', {
        p_mode: 'NGAY',
        p_from: todayKey,
        p_to: addDays(todayKey, HOME_WINDOW_DAYS),
        p_limit: ROW_LIMIT,
      }),
    refetchOnWindowFocus: true,
  });

  const header = (
    <div className="flex flex-wrap items-start justify-between gap-2">
      <div>
        <h1 className="text-h2">Trang chủ</h1>
        <p className="text-body text-fg-muted">
          {claims ? `Chào ${claims.name} · ` : ''}
          {formatDayHeading(todayKey)}
        </p>
      </div>
      <div className="flex gap-2">
        <ButtonLink to="/gv/lich">Mở Lịch dạy</ButtonLink>
        <ButtonLink to="/gv/ho-tro/tao">Tạo yêu cầu</ButtonLink>
      </div>
    </div>
  );

  if (query.isPending) {
    return (
      <div className="mx-auto flex max-w-3xl flex-col gap-3">
        {header}
        <div role="status" aria-label="Đang tải" className="flex flex-col gap-2">
          {[0, 1, 2].map((i) => (
            <div key={i} className="h-16 animate-pulse rounded-control bg-surface-subtle" />
          ))}
        </div>
      </div>
    );
  }
  if (query.isError) {
    return (
      <div className="mx-auto flex max-w-3xl flex-col gap-3">
        {header}
        {isForbidden(query.error) ? (
          <GvForbidden kind="today" />
        ) : (
          <Alert tone="danger">{errorOf(query.error).message}</Alert>
        )}
        <div>
          <Button onClick={() => void query.refetch()}>Thử lại</Button>
        </div>
      </div>
    );
  }

  const rows = query.data.rows.filter((s) => s.session_date === todayKey);
  const next = nextSessionOf(query.data.rows, now);
  const urgent = urgentSessions(rows, now);
  return (
    <div className="mx-auto flex max-w-3xl flex-col gap-4">
      {header}

      {next && <NextSession session={next} now={now} todayKey={todayKey} />}

      {urgent.length > 0 && (
        <section aria-labelledby="gv-urgent" className="flex flex-col gap-2">
          <h2 id="gv-urgent" className="text-h3">
            Việc sắp trễ hạn
          </h2>
          <ul className="flex flex-col gap-2">
            {urgent.map((s) => (
              <li key={s.session_id}>
                <Link
                  to={`/gv/buoi/${s.session_id}`}
                  className="tap block rounded-control border border-border bg-warning-subtle p-3 text-on-warning-subtle hover:underline"
                >
                  <p className="font-semibold">{sessionTitle(s)}</p>
                  <p className="text-caption">
                    Kết thúc {hhmm(s.end_time)} · {formatDeadline(s.deadline_at, todayKey)}
                  </p>
                  <p className="text-caption font-medium">{hoursLeftText(s.deadline_at, now)}</p>
                </Link>
              </li>
            ))}
          </ul>
        </section>
      )}

      <section aria-labelledby="gv-sessions" className="flex flex-col gap-2">
        <h2 id="gv-sessions" className="text-h3">
          Hôm nay
        </h2>
        {rows.length === 0 ? (
          <StateView
            kind="empty"
            title="Hôm nay không có buổi dạy."
            headingLevel={2}
            actions={<ButtonLink to="/gv/lich">Xem lịch dạy</ButtonLink>}
          >
            {next
              ? 'Buổi gần nhất trong 7 ngày tới hiện ở khung phía trên.'
              : 'Trong 7 ngày tới chưa có buổi dạy nào.'}
          </StateView>
        ) : (
          <ul className="flex flex-col gap-2">
            {rows.map((s) => (
              <SessionItem key={s.session_id} session={s} now={now} />
            ))}
          </ul>
        )}
      </section>

      <HomeWeek todayKey={todayKey} />

      <HomeMyTickets />
    </div>
  );
}

function SessionTags({ session: s }: { session: MySession }) {
  const status = statusTag(s.status_code);
  return (
    <span className="flex flex-wrap gap-1">
      {status && (
        <Tag tone={status.tone} icon={status.icon}>
          {status.text}
        </Tag>
      )}
      {(s.labels ?? []).map((l) => (
        <Tag key={l.code} tone={l.tone} icon={labelIcon(l)}>
          {l.text}
        </Tag>
      ))}
    </span>
  );
}

function NextSession({
  session: s,
  now,
  todayKey,
}: {
  session: MySession;
  now: Date;
  todayKey: string;
}) {
  const left = countdown(s, now);
  const tiles = progressTiles(s, now);
  const students = s.progress?.attendance_total;
  const facts = [
    `${s.session_date === todayKey ? '' : `${formatDayHeading(s.session_date)} · `}${timeRange(s)}`,
    s.room_name ? `Phòng ${s.room_name}` : null,
    students ? `Sĩ số ${students} em` : null,
  ].filter(Boolean);
  return (
    <section
      aria-labelledby="gv-next"
      className="flex flex-col gap-3 rounded-card border border-border bg-surface p-4"
    >
      <h2 id="gv-next" className="text-caption font-semibold text-fg-label">
        {s.session_date === todayKey ? 'Buổi tiếp theo' : 'Buổi gần nhất trong 7 ngày tới'}
      </h2>
      <p className="text-h3">{cardTitle(s)}</p>
      <SessionTags session={s} />
      <p className="text-body tabular">{facts.join(' · ')}</p>
      <p className="text-caption text-fg-muted">{s.class_code}</p>
      <div className="flex flex-wrap items-center justify-between gap-2">
        <p className="text-body">
          {left.label} <strong className="tabular">{left.value}</strong>
        </p>
        <ButtonLink to={`/gv/buoi/${s.session_id}`} variant="primary">
          {s.session_date === todayKey ? 'Vào buổi' : 'Mở buổi'}
        </ButtonLink>
      </div>
      {tiles.length > 0 && (
        <dl className="grid grid-cols-2 gap-2 border-t border-border pt-3 sm:grid-cols-3 lg:grid-cols-6">
          {[
            ...tiles,
            {
              label: 'Hạn hoàn tất',
              value: formatDeadline(s.deadline_at, s.session_date).replace(/^hạn /, ''),
              note: '',
            },
          ].map((t) => (
            <div key={t.label} className="min-w-0">
              <dt className="text-caption text-fg-muted">{t.label}</dt>
              <dd className="font-semibold tabular">{t.value}</dd>
              {t.note && <dd className="text-caption text-fg-muted">{t.note}</dd>}
            </div>
          ))}
        </dl>
      )}
    </section>
  );
}

function SessionItem({ session: s, now }: { session: MySession; now: Date }) {
  // Thẻ buổi bấm được: mở màn Buổi dạy (như Lịch dạy), T2-23.
  const progress = progressLine(s, now);
  return (
    <li>
      <Link
        to={`/gv/buoi/${s.session_id}`}
        className="tap flex gap-3 rounded-control border border-border bg-surface p-3 hover:bg-surface-subtle"
      >
        <span className="w-12 shrink-0 text-body tabular">
          <span className="block font-semibold">{hhmm(s.start_time)}</span>
          <span className="block text-fg-muted">{hhmm(s.end_time)}</span>
        </span>
        <span className="flex min-w-0 flex-1 flex-col gap-1">
          <span className="font-semibold">{cardTitle(s)}</span>
          <span className="text-caption text-fg-muted">
            {[
              s.room_name ? `Phòng ${s.room_name}` : null,
              s.my_role === 'TRO_GIANG' ? 'Trợ giảng' : null,
            ]
              .filter(Boolean)
              .join(' · ')}
          </span>
          <SessionTags session={s} />
          {progress && <span className="text-caption tabular">{progress}</span>}
        </span>
      </Link>
    </li>
  );
}
