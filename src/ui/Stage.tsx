// Thanh Stage của bản ghi (.hmt-stage của gói): các bước hình mũi tên; bước đang ở nền cam, chữ đậm.
// Bấm vào một Stage để đổi giai đoạn (không có nút "chuyển giai đoạn"). Bước đã qua mờ, không bấm được
// khi luật chỉ cho đi tới (R-CRM-02); luật chặn nào thì hàm cơ sở dữ liệu trả lý do, hộp thoại chặn hiện ra.
import { useEffect, useRef, type PointerEvent as ReactPointerEvent } from 'react';
import { cn } from './cn';
import { Icon } from './icons';
import { DRAG_THRESHOLD_PX } from './stageDrag';
import { stageScrollLeft } from './stageScroll';

export type StageStep = {
  code: string;
  label: string;
  /** Tên đầy đủ cho trình đọc màn hình khi nhãn hiện đã rút gọn. */
  fullLabel?: string | undefined;
  /** Giai đoạn hệ thống tự chuyển: hiện ổ khoá, bấm không đổi được mà báo lý do (không có nút "chuyển"). */
  lockedReason?: string | undefined;
};

export function StageBar({
  steps,
  current,
  forwardOnly = true,
  onSelect,
  onLockedClick,
  label = 'Giai đoạn',
  disabled = false,
  showCode = true,
  readOnly = false,
  abbreviate = false,
}: {
  steps: StageStep[];
  /** Mã bước hiện tại. */
  current: string;
  /** Chỉ đi tới: bước đã qua không bấm được. */
  forwardOnly?: boolean | undefined;
  onSelect?: ((step: StageStep) => void) | undefined;
  /** Bấm vào giai đoạn do hệ thống tự chuyển: nơi dùng hiện lý do (thông báo hoặc hộp thoại). */
  onLockedClick?: ((step: StageStep, reason: string) => void) | undefined;
  label?: string | undefined;
  /** Bản ghi chưa lưu (đang Tạo): cả thanh mờ, chưa đổi giai đoạn được. */
  disabled?: boolean | undefined;
  /** Hiện mã bước (L1, L2…) trước nhãn; tắt khi mã chỉ là tên kỹ thuật (trạng thái phiếu). */
  showCode?: boolean | undefined;
  /** Chỉ để xem (ví dụ cổng Giáo viên): không bước nào bấm được, không vẽ ổ khoá, không làm mờ cả thanh. */
  readOnly?: boolean | undefined;
  /**
   * Rút gọn thanh dài (L1–L8 phiếu tái tục, Soi UX CSKH dòng 23, khung SOI2_TT02_chi_tiet): chỉ bước hiện tại và bước kế
   * ghi đủ «mã + tên»; bước khác chỉ ghi mã, rê chuột hiện đủ tên.
   */
  abbreviate?: boolean | undefined;
}) {
  const index = steps.findIndex((s) => s.code === current);
  // Thanh dài (L1–L8) cuộn ngang: đưa bước hiện tại vào tầm nhìn khi mở và khi đổi giai đoạn.
  // Không căn giữa (cắt chữ bước đầu bên trái, Chat chốt 22:38 24/12): cuộn để mép trái khung trùng mép một bước trọn.
  const currentRef = useRef<HTMLLIElement | null>(null);
  const navRef = useRef<HTMLElement | null>(null);
  useEffect(() => {
    const nav = navRef.current;
    const cur = currentRef.current;
    if (!nav || !cur) return;
    const prev = cur.previousElementSibling as HTMLElement | null;
    nav.scrollLeft = stageScrollLeft({
      prevLeft: prev ? prev.offsetLeft : null,
      currentLeft: cur.offsetLeft,
      currentWidth: cur.offsetWidth,
      viewWidth: nav.clientWidth,
      scrollWidth: nav.scrollWidth,
    });
  }, [current]);
  // Kéo bằng chuột (anh Trường 09:27 29/12): chuột không có bánh ngang vẫn trượt được thanh. Kéo quá ngưỡng thì cú thả
  // không tính là bấm đổi giai đoạn. Cảm ứng và bút dùng cuộn sẵn của trình duyệt.
  const drag = useRef<{ x: number; left: number; moved: boolean } | null>(null);
  const suppressClick = useRef(false);
  const onPointerDown = (e: ReactPointerEvent<HTMLElement>) => {
    const nav = navRef.current;
    if (e.pointerType !== 'mouse' || e.button !== 0 || !nav || nav.scrollWidth <= nav.clientWidth)
      return;
    drag.current = { x: e.clientX, left: nav.scrollLeft, moved: false };
  };
  const onPointerMove = (e: ReactPointerEvent<HTMLElement>) => {
    const d = drag.current;
    const nav = navRef.current;
    if (!d || !nav) return;
    const dx = e.clientX - d.x;
    if (!d.moved && Math.abs(dx) < DRAG_THRESHOLD_PX) return;
    d.moved = true;
    nav.scrollLeft = d.left - dx;
  };
  const endDrag = () => {
    if (drag.current?.moved) suppressClick.current = true;
    drag.current = null;
  };
  // `relative`: chữ sr-only (định vị tuyệt đối) nằm trong vùng cuộn, không làm cả trang tràn ngang trên điện thoại.
  return (
    <nav
      ref={navRef}
      aria-label={label}
      onPointerDown={onPointerDown}
      onPointerMove={onPointerMove}
      onPointerUp={endDrag}
      onPointerLeave={endDrag}
      onClickCapture={(e) => {
        if (!suppressClick.current) return;
        suppressClick.current = false;
        e.preventDefault();
        e.stopPropagation();
      }}
      // Thiếu chỗ thì trượt ngang TRONG thanh (trang không cuộn ngang); thanh cuộn mảnh nhưng thấy được.
      className={cn('relative overflow-x-auto [scrollbar-width:thin]', disabled && 'opacity-50')}
    >
      <ol className="flex w-full flex-nowrap">
        {steps.map((step, i) => {
          const isCurrent = i === index;
          const isPast = i < index;
          const blocked = isPast && forwardOnly;
          const locked = step.lockedReason !== undefined && !isCurrent;
          // Rút gọn: chỉ bước hiện tại và bước kế hiện tên; tên vẫn nằm trong nhãn đọc (sr-only) và chú giải khi rê.
          // Bản ghi ở nhánh đóng ngoài dải (index < 0, ví dụ phiếu Không tái tục) thì chỉ bước đầu hiện tên, dải không tràn ngang.
          const showLabel = !abbreviate || i === index || i === index + 1;
          const fullName = `${showCode ? `${step.code} ` : ''}${step.fullLabel ?? step.label}`;
          // Mũi tên: bước đầu phẳng bên trái, các bước sau lõm vào và chồng nhẹ lên bước trước.
          const shape =
            i === 0
              ? '[clip-path:polygon(0_0,calc(100%-12px)_0,100%_50%,calc(100%-12px)_100%,0_100%)] pl-3.5'
              : '[clip-path:polygon(0_0,calc(100%-12px)_0,100%_50%,calc(100%-12px)_100%,0_100%,12px_50%)] -ml-2 pl-6';
          return (
            <li
              key={step.code}
              ref={isCurrent ? currentRef : undefined}
              className={cn(
                // Đủ chỗ thì các bước chia đều, lấp hết thanh; thiếu chỗ thì mỗi bước giữ đủ «mã + tên» và thanh trượt ngang.
                'flex min-w-max flex-1',
              )}
            >
              <button
                type="button"
                aria-current={isCurrent ? 'step' : undefined}
                aria-disabled={blocked || isCurrent || locked || disabled || readOnly || undefined}
                title={step.lockedReason ?? (abbreviate ? fullName : undefined)}
                onClick={() => {
                  if (disabled || isCurrent || readOnly) return;
                  if (locked) onLockedClick?.(step, step.lockedReason ?? '');
                  else if (!blocked) onSelect?.(step);
                }}
                className={cn(
                  'focus-ring inline-flex h-stage w-full shrink-0 items-center gap-1.5 pr-4.5 text-body whitespace-nowrap',
                  shape,
                  isCurrent
                    ? 'cursor-default bg-stage-current font-bold text-fg'
                    : readOnly
                      ? 'cursor-default bg-surface-subtle font-medium text-fg'
                      : blocked || locked
                        ? 'cursor-not-allowed bg-surface-subtle font-medium text-fg-muted'
                        : 'cursor-pointer bg-surface-subtle font-medium text-fg hover:bg-selected',
                )}
              >
                {locked && <Icon name="forbidden" size={16} />}
                {showCode && <span className="tabular font-semibold">{step.code}</span>}
                <span data-stage-label="" className={cn(!showLabel && 'sr-only')}>
                  {step.label}
                </span>
                {step.fullLabel && <span className="sr-only">{step.fullLabel}</span>}
              </button>
            </li>
          );
        })}
      </ol>
    </nav>
  );
}
