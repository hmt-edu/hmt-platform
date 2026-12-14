// Thanh bước của Chi tiết yêu cầu (artifact GV14c): vòng tròn nối gạch trong một thẻ; bước đã qua có dấu ✓, bước hiện tại có chấm, bước sau để trống.
// Chỉ để xem: đổi trạng thái do người xử lý ở CRM. Luôn kèm chữ, không chỉ dùng màu.
import { Icon } from '../../ui/icons';

export function TicketSteps({
  steps,
  current,
}: {
  steps: { code: string; label: string }[];
  current: string;
}) {
  const at = steps.findIndex((s) => s.code === current);
  return (
    <ol
      aria-label="Trạng thái yêu cầu"
      className="flex items-center gap-2 overflow-x-auto rounded-lg border border-border bg-surface px-4 py-3"
    >
      {steps.map((s, i) => {
        const done = i < at;
        const here = i === at;
        return (
          <li
            key={s.code}
            aria-current={here ? 'step' : undefined}
            className="flex min-w-0 flex-1 items-center gap-2 last:flex-none"
          >
            <span
              aria-hidden="true"
              className={`flex size-6 shrink-0 items-center justify-center rounded-full border-2 ${
                done
                  ? 'border-brand-600 bg-brand-600 text-neutral-0'
                  : here
                    ? 'border-brand-600 bg-surface text-brand-600'
                    : 'border-border-strong bg-surface'
              }`}
            >
              {done ? (
                <Icon name="check" />
              ) : here ? (
                <span className="size-2 rounded-full bg-brand-600" />
              ) : null}
            </span>
            <span
              className={`whitespace-nowrap ${here ? 'font-semibold text-brand-700' : done ? '' : 'text-fg-muted'}`}
            >
              {s.label}
            </span>
            {i < steps.length - 1 && (
              <span
                aria-hidden="true"
                className={`h-0.5 min-w-4 flex-1 ${done ? 'bg-brand-600' : 'bg-border'}`}
              />
            )}
          </li>
        );
      })}
    </ol>
  );
}
