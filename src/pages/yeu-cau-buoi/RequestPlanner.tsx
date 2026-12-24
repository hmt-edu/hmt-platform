// Soi UX 2 (SOI2_YC02_form, SOI2_YC02_xung_dot_gv): cột phải của biểu mẫu tạo yêu cầu buổi: «Lịch lớp tháng M/YYYY» (ngày lớp có
// buổi, ngày đang chọn) và «Gợi ý khung trống» (bấm thì điền ngày, giờ, phòng); cảnh báo trùng giờ giáo viên dưới ô giờ. Một lần gọi
// app.session_request_planner (mig 1056) cho cả ba; máy chủ quyết khung trống, phòng trống, trùng giờ. Cảnh báo chỉ báo sớm: duyệt vẫn
// chặn trùng giáo viên (R-LOP-08).
import { toIsoDate } from '../../lib/dateText';
import { errorOf } from '../../lib/db';
import { formatDateWeekday } from '../../lib/format';
import { Button } from '../../ui/Button';
import { cn } from '../../ui/cn';
import { Alert, Spinner } from '../../ui/Feedback';
import { plannerCalendar, plannerMonth, type PlannerSuggestion } from './plannerLogic';
import type { usePlanner } from './usePlanner';

const WEEKDAYS = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

/** Cảnh báo trùng giờ giáo viên ngay dưới ô giờ (không chặn lưu). */
export function TeacherClashNotice({ planner }: { planner: ReturnType<typeof usePlanner> }) {
  const lines = planner.data?.teacher_clash ?? [];
  if (lines.length === 0) return null;
  return (
    <Alert tone="warning">
      <span className="flex flex-col gap-1">
        {lines.map((l) => (
          <span key={l}>{l}</span>
        ))}
      </span>
    </Alert>
  );
}

export function RequestPlannerPanel({
  planner,
  date,
  onPickDate,
  onPick,
}: {
  planner: ReturnType<typeof usePlanner>;
  date: string;
  onPickDate: (date: string) => void;
  onPick: (s: PlannerSuggestion) => void;
}) {
  const month = plannerCalendar(plannerMonth(date, toIsoDate(new Date())));
  const busy = new Set((planner.data?.sessions ?? []).map((s) => s.date));
  // Soi UX Đào tạo dòng 170: đánh dấu hôm nay; ngày lớp có buổi có chấm cam; chú giải dưới lịch.
  const today = toIsoDate(new Date());
  return (
    <aside
      aria-label={month ? `Lịch lớp ${month.label.toLowerCase()}` : 'Lịch lớp'}
      className="flex flex-col gap-3 rounded-box border border-border bg-surface p-3"
    >
      <h2 className="text-body font-semibold">
        {month ? `Lịch lớp ${month.label.toLowerCase()}` : 'Lịch lớp'}
      </h2>
      {planner.isError && <Alert tone="danger">{errorOf(planner.error).message}</Alert>}
      {month && (
        <table className="w-full table-fixed" aria-label={month.label}>
          <thead>
            <tr>
              {WEEKDAYS.map((w) => (
                <th key={w} className="py-1 text-caption font-normal text-fg-muted">
                  {w}
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            {month.weeks.map((week, i) => (
              <tr key={i}>
                {week.map((d, j) => (
                  <td key={d ?? j} className="p-0.5 text-center">
                    {d !== null && (
                      <button
                        type="button"
                        aria-pressed={d === date}
                        onClick={() => onPickDate(d)}
                        aria-current={d === today ? 'date' : undefined}
                        className={cn(
                          'focus-ring tabular relative h-8 w-full rounded-control border text-caption hover:bg-surface-subtle',
                          d === date
                            ? 'border-border-strong bg-selected font-semibold'
                            : d === today
                              ? 'border-brand-500'
                              : 'border-transparent',
                          busy.has(d) && 'font-semibold',
                        )}
                      >
                        {Number(d.slice(-2))}
                        {busy.has(d) && (
                          <span
                            aria-hidden
                            className="absolute bottom-0.5 left-1/2 size-1.5 -translate-x-1/2 rounded-full bg-brand-600"
                          />
                        )}
                        {/* Chữ hiện là số ngày; máy đọc màn hình đọc thêm thứ, ngày đủ (nhãn chứa chữ hiện, axe label-content-name-mismatch). */}
                        <span className="sr-only">
                          {` ${formatDateWeekday(d)}${d === today ? ', hôm nay' : ''}${busy.has(d) ? ', lớp có buổi' : ''}`}
                        </span>
                      </button>
                    )}
                  </td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
      )}
      {month && (
        <ul
          aria-label="Chú giải lịch"
          className="flex flex-wrap gap-x-3 gap-y-1 text-caption text-fg-muted"
        >
          <li className="flex items-center gap-1">
            <span aria-hidden className="size-1.5 rounded-full bg-brand-600" />
            Lớp có buổi
          </li>
          <li className="flex items-center gap-1">
            <span aria-hidden className="size-3 rounded-tag border border-brand-500" />
            Hôm nay
          </li>
          <li>Bấm một ngày để chọn ngày buổi</li>
        </ul>
      )}
      <h3 className="text-caption font-semibold text-fg-label">
        Gợi ý khung trống (bấm để điền ngày, giờ, phòng)
      </h3>
      {planner.isPending ? (
        <Spinner label="Đang tìm khung trống…" />
      ) : (planner.data?.suggestions.length ?? 0) === 0 ? (
        <p className="text-caption text-fg-muted">Tháng này không còn khung trống hợp với lớp.</p>
      ) : (
        <ul className="flex flex-col gap-1.5">
          {planner.data?.suggestions.map((s) => (
            <li key={`${s.date}-${s.start_time}`}>
              <div className="flex items-center justify-between gap-2 rounded-control border border-border p-2">
                <span className="flex flex-col">
                  <b className="font-semibold">{formatDateWeekday(s.date)}</b>
                  <span className="text-caption text-fg-muted">
                    {s.start_time}–{s.end_time} · {s.room_name} trống
                  </span>
                </span>
                <Button
                  variant="text"
                  aria-label={`Chọn ${formatDateWeekday(s.date)} ${s.start_time}–${s.end_time}, ${s.room_name}`}
                  onClick={() => onPick(s)}
                >
                  Chọn
                </Button>
              </div>
            </li>
          ))}
        </ul>
      )}
    </aside>
  );
}
