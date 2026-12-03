// GV-03 Lịch dạy (cổng giáo viên). Chỉ buổi của mình (giáo viên hoặc trợ giảng được phân công): máy chủ quyết qua app.teacher_my_sessions (R-GV-08).
// Khung GV2-03 + bản điện thoại: kiểu xem Ngày | Tuần (máy tính thêm Tháng; điện thoại KHÔNG có Tháng). Điện thoại mặc định Ngày
// (dải 7 ngày + thẻ của ngày chọn), Tuần là danh sách bảy ngày. Máy tính mặc định Tuần: lưới theo giờ. Bấm buổi → màn Buổi dạy.
// Lịch tháng giữ khuôn K5 Calendar: lưới tháng, bấm số ngày sang tuần của ngày đó.
import { useQuery } from '@tanstack/react-query';
import { useEffect, useState } from 'react';
import { Link, useSearchParams } from 'react-router';
import { errorOf, rpc, useDb } from '../../lib/db';
import { useCrumbTail } from '../../layout/CrumbTail';
import { CLASS_FILTER, DEBT_PATH } from '../../nav/teacherNav';
import { vnDayBounds } from '../../lib/vnDay';
import { Button, ButtonLink } from '../../ui/Button';
import { cn } from '../../ui/cn';
import { Tag } from '../../ui/Data';
import { Icon } from '../../ui/icons';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';
import {
  DAYS_IN_WEEK,
  addMonths,
  cardEdge,
  debtText,
  dayChip,
  defaultDay,
  groupByDay,
  inMonth,
  mondayOf,
  monthLabel,
  monthStartOf,
  monthWeeks,
  weekDays,
  weekLabel,
} from './scheduleLogic';
import { addDays, formatDayHeading, sessionTitle, type MySessionsResult } from './todayLogic';
import { ScheduleKanban } from './ScheduleKanban';
import { CHON_NHOM } from './chonNhom';
import { ScheduleList } from './ScheduleList';
import { readRemembered, writeRemembered } from './scheduleViewMemory';
import { SaveFilterForm } from '../../list/Favorites';
import { Dialog } from '../../ui/Overlays';
import { nextSessionOf } from './homeLogic';
import { SCHEDULE_SCREEN_CODE, scheduleSearchText } from './scheduleListFilters';
import {
  initialScheduleState,
  LIST_SCOPES,
  matchesSearch,
  listScopeOf,
  scopeOfState,
  withScope,
} from './scheduleListLogic';
import { ScheduleLegend, SessionList, TimeGrid } from './ScheduleViews';
import type { RowFilter } from './ScheduleList';
import { EDGE } from './scheduleEdge';
import { useScrollMemory } from './useScrollMemory';
import { GvForbidden } from './GvForbidden';
import type { ClassOverview } from './classOverviewLogic';
import { classTitle } from './classesLogic';
import { isForbidden } from './forbidden';

const WEEK_LIMIT = 100; // allow-number: trần số dòng một lần gọi của máy chủ (tối đa 100); một tuần dạy không tới mức này
const MONTH_CELL_MAX = 3; // allow-number: số buổi hiện tối đa trong một ô ngày của lịch tháng (hiển thị), còn lại ghi "+n buổi"

/** Ba kiểu xem của khung GV2-03; trong «Lịch» chọn khoảng Ngày, Tuần, Tháng. Kanban chỉ có trên máy tính. */
type Mode = 'lich' | 'ds' | 'kanban';
type CalendarView = 'ngay' | 'tuan' | 'thang';
type View = CalendarView | Exclude<Mode, 'lich'>;

const MODE_NAMES: Record<Mode, string> = { lich: 'Lịch', ds: 'Danh sách', kanban: 'Kanban' };
const CALENDAR_NAMES: Record<CalendarView, string> = { ngay: 'Ngày', tuan: 'Tuần', thang: 'Tháng' };
const PHONE_VIEWS = ['ngay', 'tuan', 'ds'] as const;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function TeacherSchedulePage() {
  const supabase = useDb();
  const todayKey = vnDayBounds().dateKey;
  // Quay lại từ Buổi dạy: giữ kiểu xem, tuần, bộ lọc. Đường dẫn có chủ đích (?kieu, ?goc, ?lop) thì không dùng bản nhớ.
  const [remembered] = useState(() => {
    const url = new URLSearchParams(window.location.search);
    return url.has('kieu') || url.has('goc') || url.has(CLASS_FILTER) ? null : readRemembered();
  });
  const sameDay = remembered?.savedOn === todayKey;
  const [monday, setMonday] = useState(() =>
    remembered && sameDay ? remembered.monday : mondayOf(todayKey),
  );
  const [picked, setPicked] = useState<string | null>(null);
  // Trang chủ «Việc cần làm» mở thẳng kiểu Danh sách đã lọc: ?kieu=ds&goc=… (chỉ đọc lúc mở màn).
  const [params, setParams] = useSearchParams();
  // Mở từ chi tiết lớp (?lop=<id>, G2): mọi kiểu xem chỉ buổi của lớp đó (máy chủ lọc), mở sẵn Danh sách; chip «Lớp: …» bỏ lọc.
  const asked = params.get(CLASS_FILTER);
  const classId = asked && UUID.test(asked) ? asked : null;
  const [chosenMode, setMode] = useState<Mode>(() =>
    params.get('kieu') === 'ds' || classId ? 'ds' : (remembered?.mode ?? 'lich'),
  );
  // Trạng thái danh sách buổi do trang giữ để «Lưu góc nhìn» lưu cùng bộ lọc; góc nhìn nằm trong state.quick (bộ lọc yêu thích GV-203).
  const [listState, setListState] = useState(
    () => remembered?.list ?? initialScheduleState(listScopeOf(params.get('goc'))),
  );
  const scope = scopeOfState(listState);
  const [saving, setSaving] = useState(false);
  const [chosen, setCalendar] = useState<CalendarView | null>(remembered?.calendar ?? null);
  const [month, setMonth] = useState(() =>
    remembered && sameDay ? remembered.month : monthStartOf(todayKey),
  );
  useEffect(() => {
    writeRemembered({
      mode: chosenMode,
      calendar: chosen,
      monday,
      month,
      list: listState,
      savedOn: todayKey,
    });
  }, [chosenMode, chosen, monday, month, listState, todayKey]);
  const narrow = useMedia(NARROW_TABLE);
  const modes: Mode[] = narrow ? ['lich', 'ds'] : ['lich', 'ds', 'kanban'];
  const mode: Mode = modes.includes(chosenMode) ? chosenMode : 'ds'; // Kanban thu hẹp còn Danh sách
  const calendars: CalendarView[] = narrow ? ['ngay', 'tuan'] : ['ngay', 'tuan', 'thang'];
  const calendar = chosen && calendars.includes(chosen) ? chosen : narrow ? 'ngay' : 'tuan';
  const view: View = mode === 'lich' ? calendar : mode;
  const days = weekDays(monday);
  const weeks = monthWeeks(month);
  // Khoảng ngày cần tải: một tuần, hoặc cả lưới tháng (từ Thứ Hai đầu tới Chủ Nhật cuối).
  // Kiểu xem Ngày cũng tải cả tuần: dải ngày cần biết ngày nào có buổi.
  const monthly = view === 'thang';
  const from = monthly ? (weeks[0]?.[0] ?? monday) : monday;
  const to = monthly ? (weeks.at(-1)?.at(-1) ?? monday) : addDays(monday, DAYS_IN_WEEK - 1);
  const query = useQuery({
    queryKey: ['gv-schedule', from, to, classId],
    queryFn: () =>
      rpc<MySessionsResult>(supabase, 'teacher_my_sessions', {
        p_mode: 'NGAY',
        p_from: from,
        p_to: to,
        p_limit: WEEK_LIMIT,
        ...(classId ? { p_class_id: classId } : {}),
      }),
    refetchOnWindowFocus: true,
  });
  // Điện thoại: quay lại từ Buổi dạy giữ vị trí cuộn (cùng nơi nhớ kiểu xem, bộ lọc); chỉ khi mở lại bằng bản nhớ.
  useScrollMemory(query.data !== undefined, narrow && remembered !== null);
  // Tên lớp cho chip và đường dẫn trên thanh trên; cùng khoá với Chi tiết lớp nên thường đã có sẵn.
  const classQuery = useQuery({
    queryKey: ['gv-class', classId],
    enabled: classId !== null,
    queryFn: () => rpc<ClassOverview>(supabase, 'teacher_class_overview', { p_class_id: classId }),
  });
  const className = classQuery.data
    ? classTitle(classQuery.data.class) || classQuery.data.class.code
    : null;
  useCrumbTail(classId ? className : null);
  const clearClass = () =>
    setParams(
      (prev) => {
        const next = new URLSearchParams(prev);
        next.delete(CLASS_FILTER);
        return next;
      },
      { replace: true },
    );
  const classChip = classId && (
    <span className="inline-flex h-control-sm items-center gap-1 rounded-full border border-brand-200 bg-brand-50 pr-1 pl-2.5 text-caption font-medium text-brand-800">
      Lớp: {className ?? '…'}
      <button
        type="button"
        aria-label="Bỏ lọc lớp"
        onClick={clearClass}
        className="focus-ring inline-flex size-5 items-center justify-center rounded-full hover:bg-selected"
      >
        <Icon name="close" size={16} />
      </button>
    </span>
  );
  const go = (key: string) => {
    setMonday(key);
    setPicked(null);
  };
  const previousWeek = (
    <Button
      variant="secondary"
      aria-label="Tuần trước"
      onClick={() => go(addDays(monday, -DAYS_IN_WEEK))}
    >
      <Icon name="chevronLeft" size={16} />
    </Button>
  );
  const nextWeek = (
    <Button
      variant="secondary"
      aria-label="Tuần sau"
      onClick={() => go(addDays(monday, DAYS_IN_WEEK))}
    >
      <Icon name="chevronRight" size={16} />
    </Button>
  );
  const todayButton = (
    <Button variant="secondary" onClick={() => go(mondayOf(todayKey))}>
      Hôm nay
    </Button>
  );
  const saveDialog = (
    <Dialog open={saving} onOpenChange={setSaving} title="Lưu góc nhìn">
      <SaveFilterForm
        screenCode={SCHEDULE_SCREEN_CODE}
        state={listState}
        summary={`Góc nhìn «${LIST_SCOPES.find((x) => x.value === scope)?.label ?? ''}»${listState.search.trim() ? ` · tìm «${listState.search.trim()}»` : ''}`}
        onDone={() => setSaving(false)}
      />
    </Dialog>
  );
  const desktopTitle = (
    <div className="flex flex-wrap items-center gap-2">
      <h1 className="text-h2">Lịch dạy</h1>
      <Tag>Chỉ buổi của tôi</Tag>
      {classChip}
    </div>
  );
  const header = (
    <div className="flex flex-col gap-2">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h1 className="text-h2">Lịch dạy</h1>
      </div>
      {classChip && <div className="flex flex-wrap gap-1">{classChip}</div>}
      <div className="flex flex-wrap items-center gap-2">
        {narrow ? (
          // Khung điện thoại (GV2-03_dt_lich_ngay): một dải ba nút bằng nhau «Ngày | Tuần | Danh sách».
          <div
            role="group"
            aria-label="Kiểu xem"
            className="grid w-full grid-cols-3 gap-1 *:min-h-target"
          >
            {PHONE_VIEWS.map((v) => (
              <Button
                key={v}
                className={CHON_NHOM}
                aria-pressed={view === v}
                onClick={() => {
                  if (v === 'ds') setMode('ds');
                  else {
                    setMode('lich');
                    setCalendar(v);
                  }
                }}
              >
                {v === 'ds' ? MODE_NAMES.ds : CALENDAR_NAMES[v]}
              </Button>
            ))}
          </div>
        ) : (
          <>
            <Tag>Chỉ buổi của tôi</Tag>
            <div role="group" aria-label="Kiểu xem" className="flex gap-1">
              {modes.map((m) => (
                <Button
                  key={m}
                  className={CHON_NHOM}
                  aria-pressed={mode === m}
                  onClick={() => setMode(m)}
                >
                  {MODE_NAMES[m]}
                </Button>
              ))}
            </div>
            {mode === 'lich' && (
              <div role="group" aria-label="Khoảng lịch" className="flex gap-1">
                {calendars.map((v) => (
                  <Button
                    key={v}
                    className={CHON_NHOM}
                    aria-pressed={calendar === v}
                    onClick={() => setCalendar(v)}
                  >
                    {CALENDAR_NAMES[v]}
                  </Button>
                ))}
              </div>
            )}
          </>
        )}
        {/* Góc nhìn (GV2-03): chọn góc nhìn nào ngoài «Tuần này» thì chuyển sang Danh sách. */}
        <div role="group" aria-label="Góc nhìn" className="flex flex-wrap items-center gap-1">
          <span className="text-caption font-semibold text-fg-muted">Góc nhìn:</span>
          {LIST_SCOPES.map((item) => (
            <Button
              key={item.value}
              className={CHON_NHOM}
              aria-pressed={mode === 'ds' && scope === item.value}
              onClick={() => {
                setListState(withScope(listState, item.value));
                setMode('ds');
              }}
            >
              {item.label}
            </Button>
          ))}
          <Button icon="star" onClick={() => setSaving(true)}>
            Lưu góc nhìn
          </Button>
        </div>
        {saveDialog}
        {!monthly && narrow ? (
          // Khung GV2-03_dt_lich_tuan: một hàng «Hôm nay», khoảng ngày ở giữa, hai mũi tên.
          <div className="flex w-full items-center gap-2 *:min-h-target">
            {todayButton}
            <p
              className="flex flex-1 items-center justify-center text-center font-semibold tabular"
              aria-live="polite"
            >
              {weekLabel(monday)}/{addDays(monday, DAYS_IN_WEEK - 1).slice(0, 4)}
            </p>
            {previousWeek}
            {nextWeek}
          </div>
        ) : !monthly ? (
          <>
            {previousWeek}
            {nextWeek}
            {todayButton}
            <p className="text-body text-fg-muted" aria-live="polite">
              Tuần {weekLabel(monday)}
            </p>
          </>
        ) : (
          <>
            <Button variant="secondary" onClick={() => setMonth(addMonths(month, -1))}>
              Tháng trước
            </Button>
            <Button variant="secondary" onClick={() => setMonth(monthStartOf(todayKey))}>
              Tháng này
            </Button>
            <Button variant="secondary" onClick={() => setMonth(addMonths(month, 1))}>
              Tháng sau
            </Button>
            <p className="text-body text-fg-muted" aria-live="polite">
              {monthLabel(month)}
            </p>
          </>
        )}
      </div>
    </div>
  );

  if (query.isPending)
    return (
      <div className={cn('flex flex-col gap-3', narrow ? 'mx-auto max-w-5xl' : 'w-full')}>
        {narrow ? header : desktopTitle}
        <Spinner />
      </div>
    );
  if (query.isError)
    return (
      <div className={cn('flex flex-col gap-3', narrow ? 'mx-auto max-w-5xl' : 'w-full')}>
        {narrow ? header : desktopTitle}
        {isForbidden(query.error) ? (
          <GvForbidden kind="schedule" />
        ) : (
          <Alert tone="danger">{errorOf(query.error).message}</Alert>
        )}
        <div>
          <Button onClick={() => void query.refetch()}>Thử lại</Button>
        </div>
      </div>
    );

  const data = query.data;
  const renderMonth = (filterRows?: RowFilter) => {
    const allDays = weeks.flat();
    const monthRows = filterRows ? filterRows(data.rows) : data.rows;
    const byMonthDay = groupByDay(monthRows, allDays);
    const truncated = data.total > data.rows.length;
    return (
      <>
        {truncated && (
          <Alert tone="warning">
            Chỉ hiện {data.rows.length}/{data.total} buổi của tháng này; xem theo tuần để thấy đủ.
          </Alert>
        )}
        {monthRows.length === 0 && (
          <StateView kind="empty" title="Tháng này bạn không có buổi dạy" headingLevel={2}>
            Chọn tháng khác để xem lịch.
          </StateView>
        )}
        <div role="grid" aria-label={monthLabel(month)} className="flex flex-col gap-1">
          {weeks.map((week) => (
            <div role="row" key={week[0]} className="grid grid-cols-7 gap-1">
              {week.map((d) => {
                const list = byMonthDay[d] ?? [];
                const dim = !inMonth(d, month);
                const openWeek = () => {
                  setMonday(mondayOf(d));
                  setPicked(d);
                  setCalendar('tuan');
                };
                return (
                  <div
                    role="gridcell"
                    key={d}
                    aria-label={`${formatDayHeading(d)}, ${list.length} buổi`}
                    className={cn(
                      'flex min-h-24 min-w-0 flex-col gap-1 rounded-control border p-1 text-caption',
                      d === todayKey ? 'border-brand-600' : 'border-border',
                      dim && 'bg-surface-subtle text-fg-muted',
                    )}
                  >
                    <button
                      type="button"
                      className="self-start font-semibold text-link hover:underline"
                      aria-label={`Xem tuần của ngày ${d.slice(8, 10)}`}
                      onClick={openWeek}
                    >
                      {d.slice(8, 10)}
                    </button>
                    {list.slice(0, MONTH_CELL_MAX).map((s) => (
                      <Link
                        key={s.session_id}
                        to={`/gv/buoi/${s.session_id}`}
                        className={cn(
                          'truncate rounded-control border border-l-4 border-border bg-surface px-1 hover:underline',
                          EDGE[cardEdge(s)],
                        )}
                      >
                        {`${s.start_time.slice(0, 5)} ${sessionTitle(s)}`}
                      </Link>
                    ))}
                    {list.length > MONTH_CELL_MAX && (
                      <button
                        type="button"
                        className="tap self-start text-link hover:underline"
                        onClick={openWeek}
                      >
                        +{list.length - MONTH_CELL_MAX} buổi
                      </button>
                    )}
                  </div>
                );
              })}
            </div>
          ))}
        </div>
      </>
    );
  };

  // Điện thoại: ô tìm trên Ngày/Tuần lọc các buổi đã tải (khung GV2-03_dt_*); Danh sách có ô tìm riêng của khuôn K03, cùng chữ tìm.
  const narrowRows = narrow
    ? data.rows.filter((s) => matchesSearch(scheduleSearchText(s), listState.search))
    : data.rows;
  const selected = picked && days.includes(picked) ? picked : defaultDay(days, todayKey);
  const next = narrow ? nextSessionOf(data.rows, new Date()) : null;
  const renderWeek = (filterRows?: RowFilter) => {
    // Máy tính: lọc theo thanh K03 do khung truyền xuống; điện thoại: ô tìm của trang.
    const shownRows = filterRows ? filterRows(narrowRows) : narrowRows;
    const byDay = groupByDay(shownRows, days);
    const empty = shownRows.length === 0;
    return (
      <>
        {narrow && (
          <>
            {/* Khung GV2-03_dt_lich_tuan: ô tìm «Tìm lớp, mã lớp…» trên Ngày và Tuần (Danh sách có ô tìm của khuôn K03), cùng chữ tìm. */}
            <div className="relative">
              <Icon
                name="search"
                size={16}
                className="pointer-events-none absolute top-1/2 left-3 -translate-y-1/2 text-fg-muted"
              />
              <input
                type="search"
                aria-label="Tìm lớp, mã lớp…"
                placeholder="Tìm lớp, mã lớp…"
                value={listState.search}
                onChange={(e) => setListState({ ...listState, search: e.target.value })}
                className="focus-ring h-control-lg min-h-target w-full rounded-control border border-border-strong bg-surface pr-3 pl-9 text-body placeholder:text-fg-muted focus-visible:border-focus"
              />
            </div>
            {view === 'tuan' && next && (
              <ButtonLink to={`/gv/buoi/${next.session_id}`} variant="secondary" icon="clock">
                Xem nhanh buổi tiếp theo
              </ButtonLink>
            )}
          </>
        )}
        {empty && (
          <StateView
            kind="empty"
            title={
              data.rows.length > 0
                ? 'Không có buổi nào khớp ô tìm'
                : 'Tuần này bạn chưa có buổi dạy'
            }
            headingLevel={2}
            actions={
              monday !== mondayOf(todayKey) ? (
                <Button variant="secondary" onClick={() => go(mondayOf(todayKey))}>
                  Về tuần này
                </Button>
              ) : undefined
            }
          >
            Chỉ hiện buổi của lớp bạn được phân công.
          </StateView>
        )}
        {view === 'ngay' && (
          <>
            <div role="group" aria-label="Chọn ngày" className="grid grid-cols-7 gap-1">
              {days.map((d) => {
                const chip = dayChip(d);
                const n = byDay[d]?.length ?? 0;
                return (
                  <button
                    key={d}
                    type="button"
                    aria-pressed={d === selected}
                    onClick={() => setPicked(d)}
                    className={cn(
                      'flex min-h-11 flex-col items-center rounded-control border px-1 py-1 text-caption',
                      d === selected
                        ? 'border-brand-600 bg-brand-100 text-brand-800'
                        : 'border-border bg-surface',
                    )}
                  >
                    <span>{chip.weekday}</span>
                    <span className="font-semibold">{chip.day}</span>
                    {/* Tên đọc lấy từ chữ trong nút rồi thêm ngày đầy đủ, số buổi (luật axe label-content-name-mismatch). */}
                    <span className="sr-only">{`${formatDayHeading(d)}, ${n} buổi`}</span>
                    <span
                      aria-hidden="true"
                      className={cn(
                        'size-1.5 rounded-full',
                        n > 0 ? 'bg-current' : 'bg-transparent',
                      )}
                    />
                  </button>
                );
              })}
            </div>
            {narrow ? (
              <section aria-label={formatDayHeading(selected)} className="flex flex-col gap-2">
                <h2 className="text-body font-semibold text-fg-label">{dayHeading(selected)}</h2>
                <SessionList
                  sessions={byDay[selected] ?? []}
                  emptyText="Ngày này không có buổi dạy."
                  withStatus
                />
              </section>
            ) : (
              <TimeGrid days={[selected]} byDay={byDay} todayKey={todayKey} />
            )}
            <DebtBanner />
          </>
        )}
        {view === 'tuan' && <ScheduleLegend alwaysOpen={narrow} />}
        {view === 'tuan' &&
          (narrow ? (
            <div className="flex flex-col gap-3">
              {days.map((d) => (
                <section key={d} aria-label={formatDayHeading(d)} className="flex flex-col gap-2">
                  <div className="flex items-baseline justify-between gap-2">
                    <h2
                      className={cn(
                        'text-body font-semibold',
                        d === todayKey ? 'text-brand-800' : 'text-fg-label',
                      )}
                    >
                      {dayHeading(d)}
                    </h2>
                    <span className="text-body text-fg-muted">{byDay[d]?.length ?? 0} buổi</span>
                  </div>
                  <SessionList sessions={byDay[d] ?? []} emptyText="Không có buổi dạy." />
                </section>
              ))}
            </div>
          ) : (
            <TimeGrid days={days} byDay={byDay} todayKey={todayKey} />
          ))}
      </>
    );
  };

  // MÁY TÍNH: MỘT khung chung cho Lịch, Danh sách, Kanban (cùng thanh công cụ K03 như CRM, cùng khung chứa, nút kiểu xem ở cuối hàng công cụ).
  if (!narrow) {
    const calendarSlot = (filterRows: RowFilter) => (
      <div className="flex flex-col gap-3">
        <div className="flex flex-wrap items-center gap-2">
          <div role="group" aria-label="Khoảng lịch" className="flex gap-1">
            {calendars.map((v) => (
              <Button
                key={v}
                className={CHON_NHOM}
                aria-pressed={calendar === v}
                onClick={() => setCalendar(v)}
              >
                {CALENDAR_NAMES[v]}
              </Button>
            ))}
          </div>
          {monthly ? (
            <>
              <Button variant="secondary" onClick={() => setMonth(addMonths(month, -1))}>
                Tháng trước
              </Button>
              <Button variant="secondary" onClick={() => setMonth(monthStartOf(todayKey))}>
                Tháng này
              </Button>
              <Button variant="secondary" onClick={() => setMonth(addMonths(month, 1))}>
                Tháng sau
              </Button>
              <p className="text-body text-fg-muted" aria-live="polite">
                {monthLabel(month)}
              </p>
            </>
          ) : (
            <>
              {previousWeek}
              {nextWeek}
              {todayButton}
              <p className="text-body text-fg-muted" aria-live="polite">
                Tuần {weekLabel(monday)}
              </p>
            </>
          )}
          {(view === 'tuan' || monthly) && <ScheduleLegend inRow />}
        </div>
        {monthly ? renderMonth(filterRows) : renderWeek(filterRows)}
      </div>
    );
    return (
      <div className="flex w-full flex-col gap-3">
        {desktopTitle}
        <ScheduleList
          week={data}
          weekStart={monday}
          todayKey={todayKey}
          narrow={false}
          scope={scope}
          state={listState}
          onStateChange={setListState}
          onScopeChange={(next) => {
            setListState(withScope(listState, next));
            setMode('ds');
          }}
          onSaveView={() => setSaving(true)}
          frame={{
            view: mode === 'lich' ? 'calendar' : mode === 'ds' ? 'list' : 'kanban',
            onViewChange: (v) =>
              setMode(v === 'calendar' ? 'lich' : v === 'list' ? 'ds' : 'kanban'),
            calendar: calendarSlot,
            kanban: (filterRows) => (
              <ScheduleKanban
                scope={scope}
                weekStart={monday}
                todayKey={todayKey}
                classId={classId}
                filterRows={filterRows}
              />
            ),
          }}
          classId={classId}
        />
        {saveDialog}
      </div>
    );
  }

  // ĐIỆN THOẠI: giữ như trước (Ngày | Tuần | Danh sách).
  if (view === 'ds') {
    return (
      <div className="mx-auto flex max-w-6xl flex-col gap-4">
        {header}
        <ScheduleList
          week={data}
          weekStart={monday}
          todayKey={todayKey}
          narrow={narrow}
          scope={scope}
          state={listState}
          onStateChange={setListState}
          classId={classId}
        />
      </div>
    );
  }

  return (
    <div className="mx-auto flex max-w-5xl flex-col gap-4">
      {header}
      {renderWeek()}
    </div>
  );

  function dayHeading(d: string): string {
    return d === todayKey ? `${formatDayHeading(d)} · Hôm nay` : formatDayHeading(d);
  }
}

/** «5 buổi còn nợ việc · 1 quá hạn» (khung GV2-03_dt_lich_ngay): dẫn sang bộ lọc «Việc còn nợ». Lỗi hoặc không còn nợ thì ẩn. */
function DebtBanner() {
  const supabase = useDb();
  const debt = useQuery({
    queryKey: ['gv-schedule-debt'],
    queryFn: () =>
      rpc<MySessionsResult>(supabase, 'teacher_my_sessions', {
        p_mode: 'CAN_LAM',
        p_limit: WEEK_LIMIT,
      }),
    retry: false,
    refetchOnWindowFocus: true,
  });
  const text = debt.data ? debtText(debt.data) : null;
  if (!text) return null;
  return (
    <Link
      to={DEBT_PATH}
      className="flex min-h-11 items-center gap-2 rounded-control bg-warning-subtle px-3 py-2 font-semibold text-on-warning-subtle"
    >
      <Icon name="warning" size={16} />
      <span className="flex-1">{text}</span>
      <Icon name="chevronRight" size={16} />
    </Link>
  );
}
