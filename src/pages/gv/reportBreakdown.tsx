// GV16 Giờ dạy: ba khối theo artifact GV16-BaoCao: «Thống kê giờ dạy theo loại buổi» (vòng), «theo lớp» (hai thanh Lớp chung,
// Lớp riêng). Số giờ do máy chủ tính (migration 876); ghi rõ chữ nên không phụ thuộc màu.
import { hoursText } from './hoursLogic';
import { sharePct, type HoursBreakdown } from './reportBreakdownLogic';

const RING = 42; // allow-number: bán kính vòng trong khung 100x100
const CIRC = 2 * Math.PI * RING; // allow-number: chu vi vòng
const GROUP_STYLE: Record<string, { stroke: string; dot: string }> = {
  THUONG: { stroke: 'stroke-brand-600', dot: 'bg-brand-600' },
  BO_SUNG: { stroke: 'stroke-brand-200', dot: 'bg-brand-200' },
  KHAC: { stroke: 'stroke-neutral-300', dot: 'bg-neutral-300' },
};
const FALLBACK_STYLE = { stroke: 'stroke-neutral-300', dot: 'bg-neutral-300' };
const KIND_BAR: Record<string, string> = { CHUNG: 'bg-brand-600', RIENG: 'bg-focus' };

function Box({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <section
      aria-label={title}
      className="flex flex-col gap-3 rounded-control border border-border bg-surface p-4"
    >
      <h2 className="text-h4">{title}</h2>
      {children}
    </section>
  );
}

export function HoursByGroup({ data }: { data: HoursBreakdown }) {
  let offset = 0;
  return (
    <Box title="Thống kê giờ dạy theo loại buổi">
      <div className="flex items-center gap-6">
        <div className="relative size-32 shrink-0">
          <svg viewBox="0 0 100 100" aria-hidden="true" className="size-full -rotate-90">
            <circle
              cx="50"
              cy="50"
              r={RING}
              fill="none"
              strokeWidth="14"
              className="stroke-surface-subtle"
            />
            {data.total_hours > 0 &&
              data.by_session_group.map((g) => {
                const len = (g.hours / data.total_hours) * CIRC;
                const el = (
                  <circle
                    key={g.group_code}
                    cx="50"
                    cy="50"
                    r={RING}
                    fill="none"
                    strokeWidth="14"
                    strokeDasharray={`${len} ${CIRC - len}`}
                    strokeDashoffset={-offset}
                    className={(GROUP_STYLE[g.group_code] ?? FALLBACK_STYLE).stroke}
                  />
                );
                offset += len;
                return el;
              })}
          </svg>
          <div className="absolute inset-0 flex flex-col items-center justify-center">
            <b className="text-h3 tabular">{hoursText(data.total_hours)}</b>
            <span className="text-caption text-fg-muted">giờ</span>
          </div>
        </div>
        <ul className="grid flex-1 grid-cols-[auto_1fr_auto_auto] items-center gap-x-3 gap-y-2">
          {data.by_session_group.map((g) => {
            const pct = sharePct(g.hours, data.total_hours);
            return (
              <li key={g.group_code} className="contents">
                <span
                  aria-hidden="true"
                  className={`size-2 rounded-full ${(GROUP_STYLE[g.group_code] ?? FALLBACK_STYLE).dot}`}
                />
                <span>{g.group_name}</span>
                <b className="tabular text-right">{hoursText(g.hours)} giờ</b>
                <span className="tabular text-right text-fg-muted">
                  {pct === null ? '—' : `${pct}%`}
                </span>
              </li>
            );
          })}
        </ul>
      </div>
    </Box>
  );
}

export function HoursByKind({ data }: { data: HoursBreakdown }) {
  return (
    <Box title="Thống kê giờ dạy theo lớp">
      <ul className="flex flex-col gap-3">
        {data.by_class_kind.map((k) => {
          const pct = sharePct(k.hours, data.total_hours);
          return (
            <li key={k.kind_code} className="flex flex-col gap-1">
              <div className="flex items-center justify-between">
                <span className="flex items-center gap-2">
                  <span
                    aria-hidden="true"
                    className={`size-2 rounded-full ${KIND_BAR[k.kind_code] ?? 'bg-neutral-300'}`}
                  />
                  {k.kind_name}
                </span>
                <span className="tabular">
                  <b>{hoursText(k.hours)} giờ</b>{' '}
                  <span className="ml-2 text-fg-muted">{pct === null ? '—' : `${pct}%`}</span>
                </span>
              </div>
              <span
                aria-hidden="true"
                className="block h-2 overflow-hidden rounded-full bg-surface-subtle"
              >
                <span
                  className={`block h-full rounded-full ${KIND_BAR[k.kind_code] ?? 'bg-neutral-300'}`}
                  style={{ width: `${pct ?? 0}%` }}
                />
              </span>
            </li>
          );
        })}
      </ul>
      <p className="flex items-center justify-between border-t border-border pt-3 text-fg-muted">
        Tổng giờ dạy trong tháng{' '}
        <b className="tabular text-fg">{hoursText(data.total_hours)} giờ</b>
      </p>
    </Box>
  );
}
