// Ngày vào lớp của lớp đã có buổi: lịch theo tháng, chỉ ngày CÓ BUỔI THẬT bấm được (R-GD-06).
import { cn } from '../../ui/cn';
import { upcomingLabel } from './enrollLogic';
import { sessionMonths } from './sessionMonths';
import type { MatchingClass } from './enrollTypes';

const WEEKDAYS = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

export function SessionCalendar({
  sessions,
  value,
  onChange,
}: {
  sessions: MatchingClass['upcoming'];
  value: string;
  onChange: (date: string) => void;
}) {
  const numberOf = new Map<string, number | null>();
  for (const s of sessions) if (!numberOf.has(s.date)) numberOf.set(s.date, s.session_no);
  const chosen = numberOf.has(value) ? upcomingLabel(value, numberOf.get(value) ?? null) : null;
  return (
    <div role="group" aria-label="Ngày vào lớp" className="flex flex-col gap-1">
      <span className="text-caption font-semibold text-fg-label">Ngày vào lớp</span>
      <p role="status" className="text-body">
        {chosen ?? 'Bấm một ngày có buổi học.'}
      </p>
      <div className="flex max-h-[320px] flex-col gap-3 overflow-auto">
        {sessionMonths([...numberOf.keys()]).map((m) => (
          <table key={m.key} aria-label={m.label} className="w-full max-w-sm table-fixed">
            <caption className="text-left text-caption text-fg-muted">{m.label}</caption>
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
              {m.weeks.map((week, i) => (
                <tr key={i}>
                  {week.map((date, j) => (
                    <td key={date ?? j} className="p-0.5 text-center">
                      {date !== null &&
                        (numberOf.has(date) ? (
                          <button
                            type="button"
                            aria-label={upcomingLabel(date, numberOf.get(date) ?? null)}
                            aria-pressed={date === value}
                            onClick={() => onChange(date)}
                            className={cn(
                              'focus-ring tabular h-11 w-full rounded-control border font-semibold',
                              date === value
                                ? 'border-border-strong bg-selected'
                                : 'border-border hover:bg-surface-subtle',
                            )}
                          >
                            {Number(date.slice(-2))}
                          </button>
                        ) : (
                          <span className="tabular text-caption text-fg-muted">
                            {Number(date.slice(-2))}
                          </span>
                        ))}
                    </td>
                  ))}
                </tr>
              ))}
            </tbody>
          </table>
        ))}
      </div>
    </div>
  );
}
