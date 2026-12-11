// Thanh bước của buổi dạy (canvas «Cổng Giáo viên» S03, S05): Buổi dạy, Điểm danh, Nội dung buổi, Nhận xét HS, Chấm BTVN cũ.
// Bước hiện tại tô đậm, bước đã xong có dấu ✓. Có mã buổi thì mỗi bước là đường dẫn sang màn của bước đó.
import { Link } from 'react-router';
import { cn } from '../../ui/cn';
import { Icon } from '../../ui/icons';

const STEPS = [
  { title: 'Buổi dạy', path: '', icon: 'calendar' },
  { title: 'Điểm danh', path: '/diem-danh', icon: 'customers' },
  { title: 'Nội dung buổi', path: '/noi-dung', icon: 'edit' },
  { title: 'Nhận xét HS', path: '/cham-nhan-xet', icon: 'chat' },
  { title: 'Chấm BTVN cũ', path: '/cham-btvn', icon: 'homework' },
] as const;

/** 0 = Buổi dạy (tổng quan), 1 đến 4 = bốn việc của buổi. */
export type SessionStepNo = 0 | 1 | 2 | 3 | 4;

export function SessionStepBar({
  current,
  done = [],
  sessionId,
  exam = false,
}: {
  sessionId?: string | undefined;
  /** Buổi Kiểm tra: bước 3 là «Chấm điểm» (canvas S08). */
  exam?: boolean;
  /** Bước đang mở. */
  current: SessionStepNo;
  /** Các bước đã xong (số bước), hiện dấu ✓. */
  done?: SessionStepNo[];
}) {
  return (
    // Canvas S03, S05: một thẻ, mỗi bước một biểu tượng tròn, nối gạch, gạch chân cam ở bước đang mở, dấu tích ở bước xong.
    <ol
      aria-label="Các bước của buổi"
      className="flex items-stretch gap-1 rounded-card border border-border bg-surface px-3 text-caption lg:text-body"
    >
      {STEPS.map(({ title: usual, path, icon }, no) => {
        const title = exam && no === 3 ? 'Chấm điểm' : usual;
        const isCurrent = no === current;
        // «Buổi dạy» coi như xong khi đã sang bước sau; bước đang mở luôn hiện biểu tượng của nó (RS-511 L12).
        const isDone = done.includes(no as SessionStepNo) || (no === 0 && current > 0);
        const body = (
          <>
            <span
              aria-hidden="true"
              className={cn(
                'relative flex size-8 shrink-0 items-center justify-center rounded-full',
                isCurrent
                  ? 'bg-action text-neutral-0'
                  : isDone
                    ? 'bg-success-subtle text-on-success-subtle'
                    : 'bg-surface-subtle text-fg-muted',
              )}
            >
              <Icon name={isDone && !isCurrent ? 'check' : icon} size={16} />
            </span>
            <span className="truncate max-sm:sr-only">
              {title}
              {isDone && <span className="sr-only"> (xong)</span>}
            </span>
          </>
        );
        const box = 'flex min-w-0 items-center gap-2 py-2';
        return (
          <li
            key={title}
            aria-current={isCurrent ? 'step' : undefined}
            className={cn(
              'flex min-w-0 flex-1 items-center justify-center gap-2 border-b-2',
              isCurrent ? 'border-action font-bold text-fg' : 'border-transparent text-fg-muted',
            )}
          >
            {no > 0 && (
              <span aria-hidden="true" className="h-px w-4 grow bg-border max-lg:hidden" />
            )}
            {sessionId && !isCurrent ? (
              <Link
                to={`/gv/buoi/${sessionId}${path}`}
                className={cn(box, 'focus-ring tap rounded-control hover:bg-hover')}
              >
                {body}
              </Link>
            ) : (
              <span className={box}>{body}</span>
            )}
          </li>
        );
      })}
    </ol>
  );
}
