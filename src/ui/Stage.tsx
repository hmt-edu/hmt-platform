// Thanh Stage của bản ghi (.hmt-stage của gói): các bước hình mũi tên; bước đang ở nền cam, chữ đậm.
// Bấm vào một Stage để đổi giai đoạn (không có nút "chuyển giai đoạn"). Bước đã qua mờ, không bấm được
// khi luật chỉ cho đi tới (R-CRM-02); luật chặn nào thì hàm cơ sở dữ liệu trả lý do, hộp thoại chặn hiện ra.
import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { cn } from './cn';
import { Icon } from './icons';
import { nextStageNeed } from './stageCompact';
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
  fit = false,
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
  /** Co vừa khung, không cuộn ngang: nhãn dài cắt «…» (đủ chữ ở chú giải khi rê chuột), bước hiện tại rộng gấp đôi. */
  fit?: boolean | undefined;
  /**
   * Rút gọn thanh dài (L1–L8 phiếu tái tục, Soi UX CSKH dòng 23, khung SOI2_TT02_chi_tiet): chỉ bước hiện tại và bước kế
   * ghi đủ «mã + tên»; bước khác chỉ ghi mã, rê chuột hiện đủ tên. Không cắt chữ giữa chừng như `fit`.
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
  // Co vừa khung: nhãn bị cắt thì rút gọn (bước hiện tại và bước kế ghi tên, bước khác chỉ mã), khung rộng ra thì đầy đủ lại.
  // Đổi bước hay đổi danh sách bước thì đo lại từ đầy đủ (khoá `stageKey`).
  const stageKey = `${current}|${steps.map((s) => s.code).join(',')}`;
  const [compactAt, setCompactAt] = useState<{ key: string; need: number } | null>(null);
  const need = compactAt?.key === stageKey ? compactAt.need : null;
  const compact = fit && !abbreviate && need !== null;
  useLayoutEffect(() => {
    const nav = navRef.current;
    if (!fit || abbreviate || !nav) return;
    const measure = () => {
      // Nhãn đang ẩn (sr-only, định vị tuyệt đối: điện thoại đã chỉ ghi mã) không tính là bị cắt; tính vào thì trên điện
      // thoại bật rút gọn, bước ghi tên bị ép về 0 và bước sau đè lên (e2e co-hoi iPhone, CI #1980).
      const deficits = [...nav.querySelectorAll<HTMLElement>('[data-stage-label]')]
        .filter((el) => getComputedStyle(el).position !== 'absolute')
        .map((el) => el.scrollWidth - el.clientWidth);
      const next = nextStageNeed({ need, viewWidth: nav.clientWidth, deficits });
      if (next !== need) setCompactAt(next === null ? null : { key: stageKey, need: next });
    };
    measure();
    if (typeof ResizeObserver === 'undefined') return;
    const observer = new ResizeObserver(measure);
    observer.observe(nav);
    return () => observer.disconnect();
  }, [fit, abbreviate, need, stageKey]);
  // `relative`: chữ sr-only (định vị tuyệt đối) nằm trong vùng cuộn, không làm cả trang tràn ngang trên điện thoại.
  return (
    <nav
      ref={navRef}
      aria-label={label}
      className={cn(
        'relative',
        fit ? 'overflow-hidden' : 'overflow-x-auto',
        disabled && 'opacity-50',
      )}
    >
      <ol className="flex w-full flex-nowrap">
        {steps.map((step, i) => {
          const isCurrent = i === index;
          const isPast = i < index;
          const blocked = isPast && forwardOnly;
          const locked = step.lockedReason !== undefined && !isCurrent;
          // Rút gọn: chỉ bước hiện tại và bước kế hiện tên; tên vẫn nằm trong nhãn đọc (sr-only) và chú giải khi rê.
          // Bản ghi ở nhánh đóng ngoài dải (index < 0, ví dụ phiếu Không tái tục) thì chỉ bước đầu hiện tên, dải không tràn ngang.
          const showLabel = !(abbreviate || compact) || i === index || i === index + 1;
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
                'flex flex-1',
                fit ? (isCurrent ? 'min-w-0 flex-[2]' : 'min-w-0') : 'min-w-max',
                // Rút gọn: bước chỉ ghi mã co theo chữ, nhường chỗ cho bước ghi tên.
                compact && !showLabel && 'flex-none',
                // Bước ghi tên không co dưới bề rộng của mã (không bị bước sau đè lên khi khung hẹp).
                compact && showLabel && 'min-w-16',
              )}
            >
              <button
                type="button"
                aria-current={isCurrent ? 'step' : undefined}
                aria-disabled={blocked || isCurrent || locked || disabled || readOnly || undefined}
                title={
                  step.lockedReason ??
                  (abbreviate || compact
                    ? fullName
                    : fit
                      ? (step.fullLabel ?? step.label)
                      : undefined)
                }
                onClick={() => {
                  if (disabled || isCurrent || readOnly) return;
                  if (locked) onLockedClick?.(step, step.lockedReason ?? '');
                  else if (!blocked) onSelect?.(step);
                }}
                className={cn(
                  'focus-ring inline-flex h-stage w-full shrink-0 items-center gap-1.5 pr-4.5 text-body whitespace-nowrap',
                  shape,
                  fit && 'min-w-0 overflow-hidden',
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
                {/* Soát 390 (Chat 21:00 24/12): thanh co vừa khung có mã, trên điện thoại bước chưa chọn chỉ ghi mã («C1»), không cắt tên
                    thành «C1 D.», «C2 (»; tên đủ ở chú giải khi rê và trong nhãn đọc. */}
                <span
                  data-stage-label=""
                  className={cn(
                    fit && 'min-w-0 truncate',
                    fit && showCode && !isCurrent && 'max-sm:sr-only',
                    !showLabel && 'sr-only',
                  )}
                >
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
