// GV-03 Lịch dạy (cổng giáo viên). Chỉ buổi của mình (giáo viên hoặc trợ giảng được phân công): máy chủ quyết qua app.teacher_my_sessions (R-GV-08).
// Khung GV2-03 + bản điện thoại: kiểu xem Ngày | Tuần (máy tính thêm Tháng; điện thoại KHÔNG có Tháng). Điện thoại mặc định Ngày
// (dải 7 ngày + thẻ của ngày chọn), Tuần là danh sách bảy ngày. Máy tính mặc định Tuần: lưới theo giờ. Bấm buổi → màn Buổi dạy.
// Máy tính (anh Trường 08/12, KHO 2.3): không còn ‹ ›, «Hôm nay», «Tháng trước/này/sau»; thời gian chọn bằng ô «Ngày học» của thanh K03
// (mặc định Tuần này). Lịch, Danh sách, Kanban dùng MỘT lần tải theo góc nhìn và ô «Ngày học» (F1). Điện thoại giữ như cũ.
// Lịch tháng giữ khuôn K5 Calendar: lưới tháng, bấm số ngày sang tuần của ngày đó.
import { ClassCode } from './ClassCode';
import { PANEL } from './panelClass';
import { isPastDeadline } from './homeTodoLogic';
import { sessionTarget } from './homeDashboardLogic';
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { useEffect, useState } from 'react';
import { Link, useSearchParams } from 'react-router';
import { errorOf, rpc, useDb } from '../../lib/db';
import { useCrumbTail } from '../../layout/CrumbTail';
import { CLASS_FILTER, DEBT_PATH } from '../../nav/teacherNav';
import { vnDayBounds } from '../../lib/vnDay';
import { datePresetDateKeys } from '../../lib/dateRange';
import { Button, ButtonLink, IconButton } from '../../ui/Button';
import { cn } from '../../ui/cn';
import { Select } from '../../ui/Overlays';
import { Icon } from '../../ui/icons';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';
import {
  DAYS_IN_WEEK,
  PHONE_WEEK_PRESETS,
  phoneWeekMonday,
  phoneWeekPreset,
  shiftRange,
  monthChipFill,
  debtText,
  dayChip,
  dayTitle,
  defaultDay,
  groupByDay,
  mondayOf,
  monthStartOf,
  rangeDays,
  rangeLabel,
  rangeWeeks,
  weekDays,
  weekLabel,
} from './scheduleLogic';
import { addDays, formatDayHeading, type MySession, type MySessionsResult } from './todayLogic';
import { ScheduleKanban } from './ScheduleKanban';
import { CHON_NHOM } from './chonNhom';
import { monthTitle } from './hoursLogic';
import { ScheduleList } from './ScheduleList';
import { readRemembered, writeRemembered } from './scheduleViewMemory';
import { nextSessionOf } from './homeLogic';
import { useStudentSearch } from './useStudentSearch';
import { clearFilters } from '../../list/state';
import {
  effectivePreset,
  presetIsMonth,
  stateForCalendarView,
  stateForListView,
  initialScheduleState,
  matchesSearch,
  listScopeOf,
  presetForCalendar,
  scheduleCallParams,
  scopeOfState,
} from './scheduleListLogic';
import { SessionList, TimeGrid, type GridFrame } from './ScheduleViews';
import type { RowFilter } from './ScheduleList';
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
  // Điện thoại: tuần đang xem, chọn bằng ô «Ngày học» (Tuần này, Tuần sau, Tuần trước; anh Trường 08/12 15:35 bỏ ‹ › và «Hôm nay»).
  const [monday, setMonday] = useState(() => {
    const kept = remembered && sameDay ? remembered.monday : null;
    return kept && phoneWeekPreset(kept, todayKey) ? kept : mondayOf(todayKey);
  });
  const [picked, setPicked] = useState<string | null>(null);
  // Trang chủ «Việc cần làm» mở thẳng kiểu Danh sách đã lọc: ?kieu=ds&goc=… (chỉ đọc lúc mở màn).
  const [params, setParams] = useSearchParams();
  // Mở từ chi tiết lớp (?lop=<id>, G2): mọi kiểu xem chỉ buổi của lớp đó (máy chủ lọc), mở sẵn Danh sách; chip «Lớp: …» bỏ lọc.
  const asked = params.get(CLASS_FILTER);
  const classId = asked && UUID.test(asked) ? asked : null;
  const [chosenMode, setMode] = useState<Mode>(() =>
    params.get('kieu') === 'ds' || classId ? 'ds' : (remembered?.mode ?? 'lich'),
  );
  const narrow = useMedia(NARROW_TABLE);
  // Trạng thái danh sách buổi do trang giữ để «Lưu góc nhìn» lưu cùng bộ lọc; góc nhìn nằm trong state.quick (bộ lọc yêu thích GV-203).
  // Ô «Ngày học» (datePreset) quyết khoảng ngày của máy tính; điện thoại giữ ô chung như trước nên mặc định «Tất cả thời gian».
  const [listState, setListState] = useState(() => {
    if (remembered?.list) return remembered.list;
    const start = initialScheduleState(listScopeOf(params.get('goc')));
    return narrow ? { ...start, datePreset: '' } : start;
  });
  const scope = scopeOfState(listState);
  const [chosen, setCalendar] = useState<CalendarView | null>(remembered?.calendar ?? null);
  useEffect(() => {
    writeRemembered({
      mode: chosenMode,
      calendar: chosen,
      monday,
      month: monthStartOf(todayKey),
      list: listState,
      savedOn: todayKey,
    });
  }, [chosenMode, chosen, monday, listState, todayKey]);
  const modes: Mode[] = narrow ? ['lich', 'ds'] : ['lich', 'ds', 'kanban'];
  const mode: Mode = modes.includes(chosenMode) ? chosenMode : 'ds'; // Kanban thu hẹp còn Danh sách
  const calendars: CalendarView[] = narrow ? ['ngay', 'tuan'] : ['ngay', 'tuan', 'thang'];
  const calendar = chosen && calendars.includes(chosen) ? chosen : narrow ? 'ngay' : 'tuan';
  const view: View = mode === 'lich' ? calendar : mode;
  // Máy tính: kiểu Lịch và góc nhìn theo ngày luôn có khoảng ngày (không có «Tất cả thời gian»), mặc định «Tuần này».
  const shownState = narrow
    ? listState
    : {
        ...listState,
        datePreset: effectivePreset(listState.datePreset, mode === 'lich' || scope === 'tuan'),
      };
  const presetRange = datePresetDateKeys(shownState.datePreset, new Date());
  const weekEnd = addDays(monday, DAYS_IN_WEEK - 1);
  const range = narrow || !presetRange ? { from: monday, to: weekEnd } : presetRange;
  // Điện thoại: tải tuần đang xem. Máy tính: tải theo góc nhìn và ô «Ngày học», dùng chung cho Lịch, Danh sách, Kanban (F1).
  const callParams = narrow
    ? { p_mode: 'NGAY', p_from: monday, p_to: weekEnd }
    : scheduleCallParams(scope, range, todayKey);
  const query = useQuery({
    queryKey: ['gv-schedule', callParams, classId],
    queryFn: () =>
      rpc<MySessionsResult>(supabase, 'teacher_my_sessions', {
        ...callParams,
        p_limit: WEEK_LIMIT,
        ...(classId ? { p_class_id: classId } : {}),
      }),
    // Đổi khoảng ngày, góc nhìn thì giữ dữ liệu cũ tới khi có dữ liệu mới: thanh công cụ không nháy.
    placeholderData: keepPreviousData,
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
  const desktopTitle = (
    <div className="flex flex-col gap-0.5 pr-80">
      <h1 className="text-h1">Lịch dạy</h1>
      <p className="text-body text-fg-muted">
        Theo dõi lịch dạy và hoàn thành đầy đủ các công việc sau mỗi buổi học
      </p>
      {classChip && <div className="flex flex-wrap gap-1 pt-1">{classChip}</div>}
    </div>
  );
  // Khung điện thoại (giữ như trước).
  const header = (
    <div className="flex flex-col gap-2">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h1 className="text-h2">Lịch dạy</h1>
      </div>
      {classChip && <div className="flex flex-wrap gap-1">{classChip}</div>}
      <div className="flex flex-wrap items-center gap-2">
        {/* Khung GV2-03_dt_lich_ngay: một dải ba nút bằng nhau «Ngày | Tuần | Danh sách». */}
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
        {/* Thời gian chọn bằng ô «Ngày học» như máy tính (anh Trường 08/12 15:35); điện thoại xem theo tuần nên chỉ có mốc tuần. */}
        {view !== 'ds' && (
          <div className="flex w-full items-center gap-2 *:min-h-target">
            <Select
              label="Khoảng thời gian"
              icon="calendar"
              className="flex-1"
              value={phoneWeekPreset(monday, todayKey) ?? 'week'}
              onChange={(preset) => go(phoneWeekMonday(preset, todayKey))}
              options={PHONE_WEEK_PRESETS.map((p) => ({ value: p.key, label: p.label }))}
            />
            <p className="text-body font-semibold tabular" aria-live="polite">
              {weekLabel(monday)}/{weekEnd.slice(0, 4)}
            </p>
          </div>
        )}
      </div>
    </div>
  );

  if (query.isPending)
    return (
      <div className="flex w-full flex-col gap-3">
        {narrow ? header : desktopTitle}
        <Spinner />
      </div>
    );
  if (query.isError)
    return (
      <div className="flex w-full flex-col gap-3">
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
  const frame: GridFrame = { first: data.grid_first_hour, last: data.grid_last_hour };

  // ĐIỆN THOẠI: giữ như trước (Ngày | Tuần | Danh sách).
  if (narrow) {
    if (view === 'ds')
      return (
        <div className="flex flex-col gap-4">
          {header}
          <ScheduleList
            week={data}
            weekStart={monday}
            todayKey={todayKey}
            narrow
            scope={scope}
            state={listState}
            onStateChange={setListState}
            classId={classId}
          />
        </div>
      );
    return (
      <div className="flex flex-col gap-4">
        {header}
        <PhoneWeek
          data={data}
          monday={monday}
          todayKey={todayKey}
          view={view === 'ngay' ? 'ngay' : 'tuan'}
          search={listState.search}
          onSearch={(search) => setListState({ ...listState, search })}
          picked={picked}
          onPick={setPicked}
          onToday={() => go(mondayOf(todayKey))}
        />
      </div>
    );
  }

  // MÁY TÍNH: MỘT khung chung cho Lịch, Danh sách, Kanban (cùng thanh công cụ K03 như CRM, cùng khung chứa, nút kiểu xem ở cuối hàng công cụ).
  const changeCalendar = (v: CalendarView) => {
    setCalendar(v);
    setPicked(null);
    const preset = presetForCalendar(shownState.datePreset, v);
    if (preset !== listState.datePreset) setListState({ ...listState, datePreset: preset });
  };
  const openWeekOf = (d: string) => {
    const start = mondayOf(d);
    setPicked(d);
    setCalendar('tuan');
    setListState({
      ...listState,
      datePreset:
        start === mondayOf(todayKey)
          ? 'week'
          : `range:${start}:${addDays(start, DAYS_IN_WEEK - 1)}`,
    });
  };
  // ‹ › dời một ngày, một tuần hoặc một tháng theo kiểu đang xem; 0 là «Hôm nay».
  const step = (delta: -1 | 0 | 1) => {
    const next = shiftRange(
      calendar,
      picked && calendar === 'ngay' ? picked : range.from,
      delta,
      todayKey,
    );
    setPicked(next.picked);
    setListState({ ...listState, datePreset: next.preset });
  };
  const calendarSlot = (filterRows: RowFilter) => {
    const rows = filterRows(data.rows);
    const days = rangeDays(range.from, range.to);
    const byDay = groupByDay(rows, days);
    const truncated = data.total > data.rows.length;
    return (
      // Artifact S02: thanh điều hướng nằm TRONG khung lịch (cùng một thẻ viền bo góc với lưới).
      <div className={cn('flex flex-col gap-3 bg-surface p-3', PANEL)}>
        <div className="flex flex-wrap items-center gap-2">
          {/* Canvas S02: ‹ ›, «Hôm nay» bên trái, khoảng đang xem ở giữa, [Ngày|Tuần|Tháng] bên phải. */}
          <IconButton bordered icon="chevronLeft" label="Khoảng trước" onClick={() => step(-1)} />
          <IconButton bordered icon="chevronRight" label="Khoảng sau" onClick={() => step(1)} />
          <Button onClick={() => step(0)}>Hôm nay</Button>
          <p
            className="flex min-w-0 flex-1 items-center justify-center gap-2 text-h2 tabular"
            aria-live="polite"
          >
            <Icon name="calendar" size={16} />
            {calendar === 'ngay'
              ? dayTitle(picked && days.includes(picked) ? picked : defaultDay(days, todayKey))
              : calendar === 'thang' && presetIsMonth(shownState.datePreset)
                ? monthTitle(range.from)
                : rangeLabel(range.from, range.to)}
            <Icon name="chevronDown" size={16} />
          </p>
          {/* Artifact S02/S02a: ba nút rời, nền xám nhạt không viền; nút đang chọn nền cam đặc. */}
          <div role="group" aria-label="Khoảng lịch" className="inline-flex gap-2">
            {calendars.map((v) => (
              <Button
                key={v}
                variant={calendar === v ? 'primary' : 'subtle'}
                aria-pressed={calendar === v}
                onClick={() => changeCalendar(v)}
              >
                {CALENDAR_NAMES[v]}
              </Button>
            ))}
          </div>
        </div>
        {truncated && (
          <Alert tone="warning">
            Chỉ hiện {data.rows.length}/{data.total} buổi; chọn khoảng ngày ngắn hơn để thấy đủ.
          </Alert>
        )}
        {/* UX-I01 (soát trạng thái trống 25/12): lọc không ra thì có nút Xoá bộ lọc (giữ khoảng ngày đang xem);
            khoảng ngày không có buổi thì chỉ cách đổi khoảng. */}
        {rows.length === 0 && (
          <StateView
            kind="empty"
            title={
              data.rows.length > 0
                ? 'Không có buổi nào khớp bộ lọc'
                : 'Không có buổi dạy trong khoảng ngày đã chọn'
            }
            headingLevel={2}
            actions={
              data.rows.length > 0 ? (
                <Button
                  onClick={() =>
                    setListState({ ...clearFilters(listState), datePreset: listState.datePreset })
                  }
                >
                  Xoá bộ lọc
                </Button>
              ) : undefined
            }
          >
            {data.rows.length > 0
              ? 'Khoảng này có buổi nhưng không buổi nào khớp điều kiện đang lọc.'
              : 'Chỉ hiện buổi của lớp bạn được phân công. Bấm ‹ › hoặc đổi ô «Ngày học» để xem khoảng khác.'}
          </StateView>
        )}
        {calendar === 'thang' ? (
          <MonthGrid
            weeks={rangeWeeks(range.from, range.to)}
            range={range}
            byDay={groupByDay(rows, rangeWeeks(range.from, range.to).flat())}
            todayKey={todayKey}
            onOpenWeek={openWeekOf}
          />
        ) : calendar === 'ngay' ? (
          <DayView
            days={days}
            byDay={byDay}
            todayKey={todayKey}
            picked={picked}
            onPick={setPicked}
            frame={frame}
          />
        ) : (
          rangeWeeks(range.from, range.to).map((week, _i, all) => (
            <section key={week[0]} aria-label={`Tuần ${weekLabel(week[0] ?? range.from)}`}>
              {all.length > 1 && (
                <h2 className="mb-1 text-body font-semibold">
                  Tuần {weekLabel(week[0] ?? range.from)}
                </h2>
              )}
              <TimeGrid
                days={week}
                byDay={groupByDay(rows, week)}
                todayKey={todayKey}
                frame={frame}
              />
            </section>
          ))
        )}
      </div>
    );
  };
  return (
    <div className="flex w-full flex-col gap-3">
      {desktopTitle}
      {/* Ô tìm của thanh công cụ không kéo sát cụm Lịch | Danh sách | Kanban (artifact S02a); chỉ chặn bề rộng ở trang này. */}
      <div className="md:[&_.order-last]:max-w-[40rem]">
        <ScheduleList
          week={data}
          weekStart={range.from}
          todayKey={todayKey}
          narrow={false}
          scope={scope}
          state={shownState}
          onStateChange={setListState}
          frame={{
            view: mode === 'lich' ? 'calendar' : mode === 'ds' ? 'list' : 'kanban',
            onViewChange: (v) => {
              // Artifact S02b: Danh sách mở ở «Tháng này», nhóm Ngày; về Lịch thì trả lại «Tuần này». Điện thoại giữ như cũ.
              if (!narrow && scope === 'tuan') {
                if (v === 'list') setListState((st) => stateForListView(st));
                else if (v === 'calendar') setListState((st) => stateForCalendarView(st));
              }
              setMode(v === 'calendar' ? 'lich' : v === 'list' ? 'ds' : 'kanban');
            },
            calendar: calendarSlot,
            kanban: (filterRows) => <ScheduleKanban result={data} filterRows={filterRows} />,
          }}
          classId={classId}
        />
      </div>
    </div>
  );
}

/** Lịch tháng (máy tính): lưới các tuần phủ kín khoảng ngày; ngày ngoài khoảng làm mờ; bấm số ngày sang tuần của ngày đó. */
/** «Thứ 2» … «Thứ 7», «CN» cho hàng đầu lưới tháng (artifact S02). */
function weekdayFull(dateKey: string): string {
  const w = dayChip(dateKey).weekday; // «T2» … «T7», «CN»
  return w.startsWith('T') ? `Thứ ${w.slice(1)}` : w;
}

function MonthGrid({
  weeks,
  range,
  byDay,
  todayKey,
  onOpenWeek,
}: {
  weeks: string[][];
  range: { from: string; to: string };
  byDay: Record<string, MySession[]>;
  todayKey: string;
  onOpenWeek: (day: string) => void;
}) {
  return (
    // Artifact S02: lưới liền (kẻ ô), hàng thứ ghi «Thứ 2 … CN», số ngày không có số 0 đứng đầu.
    <div
      role="grid"
      aria-label={rangeLabel(range.from, range.to)}
      className="flex flex-col overflow-hidden rounded-control border border-border"
    >
      {/* Artifact S02 Tháng: hàng «Thứ» không tô nền xám. */}
      <div role="row" className="grid grid-cols-7 border-b border-border">
        {(weeks[0] ?? []).map((d) => (
          <div role="columnheader" key={d} className="py-2 text-center text-caption font-semibold">
            {weekdayFull(d)}
          </div>
        ))}
      </div>
      {weeks.map((week) => (
        <div
          role="row"
          key={week[0]}
          className="grid grid-cols-7 border-b border-border last:border-b-0"
        >
          {week.map((d) => {
            const list = byDay[d] ?? [];
            const dim = d < range.from || d > range.to;
            return (
              <div
                role="gridcell"
                key={d}
                aria-label={`${formatDayHeading(d)}, ${list.length} buổi`}
                className={cn(
                  'flex min-h-24 min-w-0 flex-col gap-1 border-r border-border p-1 text-caption text-fg last:border-r-0',
                  // Artifact S02 Tháng: hôm nay là VIỀN cam đậm quanh ô (không tô nền cả ô).
                  d === todayKey && 'ring-2 ring-brand-500 ring-inset',
                  dim && 'bg-surface-subtle text-fg-muted',
                )}
              >
                <button
                  type="button"
                  className={cn(
                    'self-start font-semibold hover:underline',
                    d === todayKey
                      ? 'flex size-6 items-center justify-center rounded-full bg-brand-600 text-neutral-0'
                      : // Số ngày màu đen (không cam); ngày ngoài khoảng mờ theo ô.
                        'text-inherit',
                  )}
                  aria-label={`Xem tuần của ngày ${d.slice(8, 10)}`}
                  onClick={() => onOpenWeek(d)}
                >
                  {Number(d.slice(8, 10))}
                </button>
                {list.slice(0, MONTH_CELL_MAX).map((s) => (
                  <Link
                    key={s.session_id}
                    to={sessionTarget(s, new Date())}
                    title={`${s.start_time.slice(0, 5)} ${s.class_code}`}
                    // Artifact S02 (anh chốt 11:00 14/12 theo artifact): nền theo trạng thái, mã lớp ĐẦY ĐỦ, XUỐNG DÒNG ở dấu «-» khi hẹp (anh chốt 15/12 23:26, không cắt «…»), giờ ở tooltip.
                    className={cn(
                      // Artifact S02 Tháng: ô buổi không có vạch trái, không viền.
                      'rounded-control px-1 break-words hover:underline',
                      monthChipFill(s.status_code, isPastDeadline(s, new Date())),
                    )}
                  >
                    <ClassCode code={s.class_code} />
                  </Link>
                ))}
                {list.length > MONTH_CELL_MAX && (
                  <button
                    type="button"
                    className="tap self-start text-link hover:underline"
                    onClick={() => onOpenWeek(d)}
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
  );
}

/** Kiểu Ngày (máy tính): dải các ngày trong khoảng đã chọn, lưới giờ của ngày đang chọn. */
function DayView({
  days,
  byDay,
  todayKey,
  picked,
  onPick,
  frame,
}: {
  days: string[];
  byDay: Record<string, MySession[]>;
  todayKey: string;
  picked: string | null;
  onPick: (day: string) => void;
  frame: GridFrame;
}) {
  const selected = picked && days.includes(picked) ? picked : defaultDay(days, todayKey);
  return (
    <>
      <DayStrip days={days} byDay={byDay} selected={selected} onPick={onPick} />
      <TimeGrid days={[selected]} byDay={byDay} todayKey={todayKey} frame={frame} />
    </>
  );
}

/** Dải nút chọn ngày (mỗi hàng bảy ngày), có chấm khi ngày có buổi. */
function DayStrip({
  days,
  byDay,
  selected,
  onPick,
}: {
  days: string[];
  byDay: Record<string, MySession[]>;
  selected: string;
  onPick: (day: string) => void;
}) {
  return (
    <div role="group" aria-label="Chọn ngày" className="grid grid-cols-7 gap-1">
      {days.map((d) => {
        const chip = dayChip(d);
        const n = byDay[d]?.length ?? 0;
        return (
          <button
            key={d}
            type="button"
            aria-pressed={d === selected}
            onClick={() => onPick(d)}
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
              className={cn('size-1.5 rounded-full', n > 0 ? 'bg-current' : 'bg-transparent')}
            />
          </button>
        );
      })}
    </div>
  );
}

/** Điện thoại: kiểu Ngày (dải 7 ngày + thẻ của ngày chọn) và Tuần (danh sách bảy ngày), ô tìm, «Xem nhanh buổi tiếp theo». */
function PhoneWeek({
  data,
  monday,
  todayKey,
  view,
  search,
  onSearch,
  picked,
  onPick,
  onToday,
}: {
  data: MySessionsResult;
  monday: string;
  todayKey: string;
  view: 'ngay' | 'tuan';
  search: string;
  onSearch: (search: string) => void;
  picked: string | null;
  onPick: (day: string) => void;
  onToday: () => void;
}) {
  const days = weekDays(monday);
  const searchText = useStudentSearch(data.rows, search);
  const shownRows = data.rows.filter((s) => matchesSearch(searchText(s), search));
  const byDay = groupByDay(shownRows, days);
  const selected = picked && days.includes(picked) ? picked : defaultDay(days, todayKey);
  const next = nextSessionOf(data.rows, new Date());
  const dayHeading = (d: string) =>
    d === todayKey ? `${formatDayHeading(d)} · Hôm nay` : formatDayHeading(d);
  return (
    <>
      {/* Khung GV2-03_dt_lich_tuan: ô tìm trên Ngày và Tuần (Danh sách có ô tìm của khuôn K03), cùng chữ tìm; tìm cả tên học sinh (mig 1133). */}
      <div className="relative">
        <Icon
          name="search"
          size={16}
          className="pointer-events-none absolute top-1/2 left-3 -translate-y-1/2 text-fg-muted"
        />
        <input
          type="search"
          aria-label="Tìm lớp, mã lớp, học sinh…"
          placeholder="Tìm lớp, mã lớp, học sinh…"
          value={search}
          onChange={(e) => onSearch(e.target.value)}
          className="focus-ring h-control-lg min-h-target w-full rounded-control border border-border-strong bg-surface pr-3 pl-9 text-body placeholder:text-fg-muted focus-visible:border-focus"
        />
      </div>
      {view === 'tuan' && next && (
        <ButtonLink to={`/gv/buoi/${next.session_id}`} variant="secondary" icon="clock">
          Xem nhanh buổi tiếp theo
        </ButtonLink>
      )}
      {shownRows.length === 0 && (
        <StateView
          kind="empty"
          title={
            data.rows.length > 0 ? 'Không có buổi nào khớp ô tìm' : 'Tuần này bạn chưa có buổi dạy'
          }
          headingLevel={2}
          actions={
            // UX-I01: ô tìm không ra thì cho xoá ô tìm ngay tại chỗ (soát trạng thái trống 25/12).
            data.rows.length > 0 ? (
              <Button variant="secondary" onClick={() => onSearch('')}>
                Xoá ô tìm
              </Button>
            ) : monday !== mondayOf(todayKey) ? (
              <Button variant="secondary" onClick={onToday}>
                Về tuần này
              </Button>
            ) : undefined
          }
        >
          {data.rows.length > 0
            ? `Tuần đang xem có ${data.rows.length} buổi nhưng không buổi nào khớp «${search.trim()}».`
            : 'Chỉ hiện buổi của lớp bạn được phân công.'}
        </StateView>
      )}
      {view === 'ngay' && (
        <>
          <DayStrip days={days} byDay={byDay} selected={selected} onPick={onPick} />
          <section aria-label={formatDayHeading(selected)} className="flex flex-col gap-2">
            <h2 className="text-body font-semibold text-fg-label">{dayHeading(selected)}</h2>
            <SessionList sessions={byDay[selected] ?? []} emptyText="Ngày này không có buổi dạy." />
          </section>
          <DebtBanner />
        </>
      )}
      {view === 'tuan' && (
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
      )}
    </>
  );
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
