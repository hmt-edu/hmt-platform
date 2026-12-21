// Hook và hàm phụ của bộ biểu đồ Báo cáo Kinh doanh (tách khỏi core.tsx để file component chỉ xuất component).
import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useLayoutEffect,
  useRef,
  useState,
  type CSSProperties,
  type PointerEvent as ReactPointerEvent,
  type RefObject,
} from 'react';
import type { Status } from './format';

/** Cỡ tối thiểu của ô vẽ, như `dims` của bản mẫu. */
const MIN_SIDE = 40;

/** Đo cỡ một phần tử và đo lại khi đổi cỡ (thu gọn sidebar, đổi cỡ cửa sổ). */
export function useSize<T extends HTMLElement>(): [RefObject<T | null>, { W: number; H: number }] {
  const ref = useRef<T | null>(null);
  const [size, setSize] = useState({ W: 0, H: 0 });
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el) return;
    const read = () =>
      setSize({ W: Math.max(MIN_SIDE, el.clientWidth), H: Math.max(MIN_SIDE, el.clientHeight) });
    read();
    if (typeof ResizeObserver === 'undefined') return;
    const ro = new ResizeObserver(read);
    ro.observe(el);
    return () => ro.disconnect();
  }, []);
  return [ref, size];
}

export type TipRow = { c?: string | undefined; n: string; v: string };
export type Tip = {
  title?: string | undefined;
  rows?: TipRow[] | undefined;
  foot?: string | undefined;
  fc?: Status | '' | undefined;
};

export type TipApi = { show: (tip: Tip, x: number, y: number) => void; hide: () => void };
export const TipContext = createContext<TipApi>({ show: () => undefined, hide: () => undefined });

export const useTip = (): TipApi => useContext(TipContext);

/** Thuộc tính gắn tooltip vào một phần tử (rê chuột hiện, rời ẩn). */
export function useTipProps() {
  const tip = useTip();
  return useCallback(
    (o: Tip) => ({
      'data-tip': '',
      onPointerMove: (e: ReactPointerEvent) => tip.show(o, e.clientX, e.clientY),
      onPointerLeave: tip.hide,
    }),
    [tip],
  );
}

// ---------------------------------------------------------------------------------------------------------------
// Hiệu ứng vào khung: thẻ có lớp `anim` thêm lớp `in` khi cuộn tới (một lần).

/** Phần thẻ phải lộ ra trước khi chạy hiệu ứng, như bản mẫu. */
const IN_VIEW_THRESHOLD = 0.15;

export function useInView<T extends HTMLElement>(): [RefObject<T | null>, boolean] {
  const ref = useRef<T | null>(null);
  // Trình duyệt không có IntersectionObserver (môi trường kiểm thử cũ): coi như đã vào khung.
  const [inView, setInView] = useState(() => typeof IntersectionObserver === 'undefined');
  useEffect(() => {
    const el = ref.current;
    if (!el || inView) return;
    const io = new IntersectionObserver(
      (entries) => {
        if (entries.some((e) => e.isIntersecting)) {
          setInView(true);
          io.disconnect();
        }
      },
      { threshold: IN_VIEW_THRESHOLD },
    );
    io.observe(el);
    return () => io.disconnect();
  }, [inView]);
  return [ref, inView];
}

/** Người dùng chọn giảm chuyển động. */
export function prefersReducedMotion(): boolean {
  return typeof window !== 'undefined' && typeof window.matchMedia === 'function'
    ? window.matchMedia('(prefers-reduced-motion: reduce)').matches
    : false;
}

/** Kiểu inline có biến CSS `--d` (độ trễ hiệu ứng) mà React không khai báo sẵn. */
export const delay = (ms: number, extra?: CSSProperties): CSSProperties =>
  ({ '--d': `${ms}ms`, ...extra }) as CSSProperties;

/** Mã định danh ổn định cho gradient trong một SVG. */
export function useSvgId(prefix: string): string {
  const [id] = useState(() => `${prefix}${Math.random().toString(36).slice(2, 8)}`);
  return id;
}
