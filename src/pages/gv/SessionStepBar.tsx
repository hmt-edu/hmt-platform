// Thanh bước của buổi dạy (canvas «Cổng Giáo viên» S03, S05): Buổi dạy, Điểm danh, Nội dung buổi, Nhận xét HS, Chấm BTVN cũ, Gửi phụ huynh
// (bước 6, artifact S07-thanh-buoc-6 và PH00 anh Trường duyệt 15/12).
// Bước hiện tại tô đậm, bước đã xong có dấu ✓. Có mã buổi thì mỗi bước là đường dẫn sang màn của bước đó.
import { useState } from 'react';
import { Link } from 'react-router';
import { cn } from '../../ui/cn';
import { Icon } from '../../ui/icons';
import { PANEL } from './panelClass';
import { stepGate, stepPathOf, type MissingItem } from './sessionCompletion';
import type { SessionOverview } from './sessionContent';
import { buildSteps, doneStepNumbers, STEP_NO, type SessionStepNo } from './sessionSteps';
import { StepGateDialog } from './StepGateDialog';
import { useSessionOverview } from './useSessionContent';

const STEPS = [
  { title: 'Buổi dạy', path: '', icon: 'calendar' },
  { title: 'Điểm danh', path: '/diem-danh', icon: 'customers' },
  { title: 'Nội dung buổi', path: '/noi-dung', icon: 'edit' },
  { title: 'Nhận xét HS', path: '/cham-nhan-xet', icon: 'chat' },
  { title: 'Chấm BTVN cũ', path: '/cham-btvn', icon: 'homework' },
  { title: 'Gửi phụ huynh', path: '/gui-phu-huynh', icon: 'send' },
] as const;

type StepBarProps = {
  sessionId?: string | undefined;
  /** Buổi Kiểm tra: bước 3 là «Chấm điểm» (canvas S08). */
  exam?: boolean;
  /** Bước đang mở. */
  current: SessionStepNo;
  /** Các bước đã xong (số bước), hiện dấu ✓. */
  done?: SessionStepNo[];
  /** Khoá các bước từ `from` trở đi (artifact S05: chưa điểm danh đủ thì chưa sang bước sau), rê chuột hiện `reason`. Không làm mờ bước (Chat 04:33 15/12: chỉ nút «Tiếp theo» mờ). */
  lock?: { from: SessionStepNo; reason: string } | undefined;
  /** Chi tiết buổi (máy chủ): tính bước bị chặn và chấm đỏ đếm việc thiếu. */
  overview?: SessionOverview | undefined;
};

/**
 * V3 (Ra soát 13/12): có mã buổi thì mọi màn cùng đọc tiến độ từ chi tiết buổi (dùng chung bộ nhớ đệm với màn Buổi dạy), không mỗi màn
 * một kiểu. `done` truyền vào (việc vừa làm, chưa kịp tải lại) chỉ được cộng thêm.
 */
export function SessionStepBar(props: StepBarProps) {
  return props.sessionId ? <SharedStepBar {...props} /> : <StepBarView {...props} />;
}

function SharedStepBar(props: StepBarProps) {
  const overview = useSessionOverview(props.sessionId);
  const shared = overview.data ? doneStepNumbers(buildSteps(overview.data)) : [];
  return (
    <StepBarView {...props} overview={overview.data} done={[...shared, ...(props.done ?? [])]} />
  );
}

function StepBarView({
  current,
  done = [],
  sessionId,
  exam = false,
  lock,
  overview,
}: StepBarProps) {
  const doneSteps = new Set<SessionStepNo>(done);
  const [gate, setGate] = useState<{ target: string; items: MissingItem[] } | null>(null);
  /**
   * Việc chặn mở bước `no` (anh Trường 00:17 16/12): bước đứng TRƯỚC bước đích còn thiếu; Chấm BTVN cũ mở tự do.
   * Mọi bước khác bước đang mở đều xét như nhau, không coi «số nhỏ hơn bước hiện tại» là quay lại: đi vòng từ Chấm BTVN cũ
   * vào Nhận xét HS khi thiếu Nội dung vẫn bị chặn (Chat 20:21 17/12, Ra soát 16:56).
   * `lock` của màn (bản nháp điểm danh chưa lưu) cộng thêm vào lý do máy chủ.
   */
  function blockersOf(no: SessionStepNo): MissingItem[] {
    if (no === current || no === STEP_NO.homework || !sessionId) return [];
    const items = overview ? stepGate(overview, no) : [];
    if (lock && no >= lock.from && !items.some((item) => item.key === 'attendance'))
      items.unshift({
        key: 'attendance',
        title: 'Điểm danh',
        summary: lock.reason,
        names: [],
        more: 0,
        path: stepPathOf(sessionId, 'attendance'),
      });
    return items;
  }
  return (
    <>
      {/* Canvas S03, S05: một thẻ, mỗi bước một biểu tượng tròn, nối gạch, gạch chân cam ở bước đang mở, dấu tích ở bước xong. */}
      <ol
        aria-label="Các bước của buổi"
        // Artifact S03..S07: các bước có lề 60px hai bên, bước đầu sát lề trái, bước cuối sát lề phải, gạch nối giãn ở giữa (Ra soát 04:25).
        className={cn(
          PANEL,
          'flex items-stretch gap-1 bg-surface px-3 text-caption lg:px-[60px] lg:text-body',
        )}
      >
        {STEPS.map(({ title: usual, path, icon }, no) => {
          const title = exam && no === 3 ? 'Chấm điểm' : usual;
          const isCurrent = no === current;
          // «Buổi dạy» coi như xong khi đã sang bước sau; bước đang mở luôn hiện biểu tượng của nó (RS-511 L12).
          const isDone = doneSteps.has(no as SessionStepNo) || (no === 0 && current > 0);
          const blockers = blockersOf(no as SessionStepNo);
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
                <Icon name={icon} size={16} />
                {/* Artifact 18ef (Chat 10:10 18/12): không chấm đỏ đếm việc thiếu trên thanh bước; việc thiếu báo ở hộp khi bấm đi tiếp. */}
                {isDone && !isCurrent && (
                  <span className="absolute -right-0.5 -bottom-0.5 flex size-3.5 items-center justify-center rounded-full bg-success-solid text-neutral-0">
                    <span className="text-[10px] leading-none font-bold">✓</span>
                  </span>
                )}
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
                'flex min-w-0 flex-1 items-stretch justify-center gap-2',
                no === 0 && 'lg:flex-none',
                isCurrent ? 'font-bold text-action' : 'text-fg-muted',
              )}
            >
              {no > 0 && (
                <span
                  aria-hidden="true"
                  className="h-px w-4 grow self-center bg-border max-lg:hidden"
                />
              )}
              {sessionId && !isCurrent && blockers.length > 0 ? (
                // Không gắn aria-disabled: bấm được để mở hộp báo thiếu gì (anh Trường 00:17 16/12).
                <button
                  type="button"
                  title={`Còn thiếu: ${blockers.map((b) => `${b.title} (${b.summary})`).join('; ')}`}
                  className={cn(box, 'focus-ring cursor-not-allowed rounded-control')}
                  onClick={() => setGate({ target: title, items: blockers })}
                >
                  {body}
                </button>
              ) : sessionId && !isCurrent ? (
                <Link
                  to={`/gv/buoi/${sessionId}${path}`}
                  className={cn(box, 'focus-ring tap rounded-control hover:bg-hover')}
                >
                  {body}
                </Link>
              ) : (
                <span className={cn(box, 'relative')}>
                  {body}
                  {/* Gạch cam nằm dưới biểu tượng và chữ của đúng bước này, không tính đường nối trước bước (artifact 18ef). */}
                  {isCurrent && (
                    <span
                      aria-hidden="true"
                      data-step-underline
                      className="absolute -inset-x-2 bottom-0 h-0.5 rounded-full bg-action lg:-inset-x-4"
                    />
                  )}
                </span>
              )}
            </li>
          );
        })}
      </ol>
      {sessionId && gate && (
        <StepGateDialog
          sessionId={sessionId}
          target={gate.target}
          items={gate.items}
          open
          onOpenChange={(open) => !open && setGate(null)}
        />
      )}
    </>
  );
}
