// Thanh bước của buổi dạy (canvas «Cổng Giáo viên» S03, S05): Buổi dạy, Điểm danh, Nội dung buổi, Nhận xét HS, Chấm BTVN cũ.
// Bước hiện tại tô đậm, bước đã xong có dấu ✓. Có mã buổi thì mỗi bước là đường dẫn sang màn của bước đó.
import { Link } from 'react-router';
import { cn } from '../../ui/cn';

const STEPS = [
  { title: 'Buổi dạy', path: '' },
  { title: 'Điểm danh', path: '/diem-danh' },
  { title: 'Nội dung buổi', path: '/noi-dung' },
  { title: 'Nhận xét HS', path: '/cham-nhan-xet' },
  { title: 'Chấm BTVN cũ', path: '/cham-btvn' },
] as const;

/** 0 = Buổi dạy (tổng quan), 1 đến 4 = bốn việc của buổi. */
export type SessionStepNo = 0 | 1 | 2 | 3 | 4;

export function SessionStepBar({
  current,
  done = [],
  sessionId,
}: {
  sessionId?: string | undefined;
  /** Bước đang mở. */
  current: SessionStepNo;
  /** Các bước đã xong (số bước), hiện dấu ✓. */
  done?: SessionStepNo[];
}) {
  return (
    <ol aria-label="Các bước của buổi" className="flex items-center gap-1 text-caption">
      {STEPS.map(({ title, path }, no) => {
        const isDone = done.includes(no as SessionStepNo);
        const isCurrent = no === current;
        const body = (
          <>
            <span aria-hidden="true">{isDone ? '✓' : no + 1}</span>
            <span className="truncate">
              {title}
              {isDone && <span className="sr-only"> (xong)</span>}
            </span>
          </>
        );
        const box = 'flex min-w-0 flex-1 items-center justify-center gap-1 px-1 py-1';
        return (
          <li
            key={title}
            aria-current={isCurrent ? 'step' : undefined}
            className={cn(
              'flex min-w-0 flex-1 rounded-control border',
              isCurrent
                ? 'border-action bg-selected font-semibold text-fg'
                : 'border-border text-fg-muted',
            )}
          >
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
