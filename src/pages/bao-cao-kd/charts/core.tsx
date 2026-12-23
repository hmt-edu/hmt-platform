// Lõi bộ biểu đồ Báo cáo Kinh doanh: đo cỡ ô vẽ, khung SVG, tooltip, hiệu ứng vào khung, chấm trạng thái.
// Chép cách làm của bản mẫu (design/hmt-canvas-baocao/Dashboard-HMT-ban-mau.html) sang React: SVG dựng bằng JSX,
// chữ đi qua React nên không cần thoát ký tự như bản mẫu.
import {
  useCallback,
  useEffect,
  useLayoutEffect,
  useMemo,
  useRef,
  useState,
  type CSSProperties,
  type ReactNode,
} from 'react';
import { BRANCH_SLOTS, STATUS_LABEL, type Status } from './format';
import { TipContext, useSize, type Tip } from './hooks';

/** Ô vẽ chiếm phần còn lại của thẻ (lớp `plot` hoặc `pp`), con nhận cỡ đã đo. */
export function Plot({
  className = 'plot',
  style,
  children,
}: {
  className?: string | undefined;
  style?: CSSProperties | undefined;
  children: (size: { W: number; H: number }) => ReactNode;
}) {
  const [ref, size] = useSize<HTMLDivElement>();
  return (
    <div ref={ref} className={className} style={style}>
      {size.W > 0 && children(size)}
    </div>
  );
}

/** Khung SVG đúng cỡ ô vẽ. */
export function Svg({ W, H, children }: { W: number; H: number; children: ReactNode }) {
  return (
    <svg width={W} height={H} viewBox={`0 0 ${W} ${H}`} role="img">
      {children}
    </svg>
  );
}

// ---------------------------------------------------------------------------------------------------------------
// Tooltip (một hộp cho cả trang, như #tip của bản mẫu)

/** Thời gian chờ trước khi ẩn tooltip (đỡ nháy khi rê qua khe giữa hai cột), như bản mẫu. */
const TIP_HIDE_MS = 120; // allow-number: hiệu ứng (ms) chép từ bản mẫu
/** Khoảng cách tooltip với con trỏ và với mép cửa sổ. */
const TIP_GAP = 12;
const TIP_EDGE = 8;

/** Hộp tooltip và nơi cung cấp nó; đặt một lần ở khung báo cáo. */
export function TipProvider({ children }: { children: ReactNode }) {
  const [state, setState] = useState<{ tip: Tip; x: number; y: number } | null>(null);
  const [on, setOn] = useState(false);
  const hideT = useRef<number | undefined>(undefined);
  const box = useRef<HTMLDivElement | null>(null);
  const [pos, setPos] = useState({ left: 0, top: 0 });

  const show = useCallback((tip: Tip, x: number, y: number) => {
    window.clearTimeout(hideT.current);
    setState({ tip, x, y });
    setOn(true);
  }, []);
  const hide = useCallback(() => {
    window.clearTimeout(hideT.current);
    hideT.current = window.setTimeout(() => setOn(false), TIP_HIDE_MS);
  }, []);
  useEffect(() => () => window.clearTimeout(hideT.current), []);

  // Đặt hộp cạnh con trỏ, lật sang trái/lên trên khi chạm mép cửa sổ.
  useLayoutEffect(() => {
    const el = box.current;
    if (!el || !state) return;
    const w = el.offsetWidth;
    const h = el.offsetHeight;
    let left = state.x + TIP_GAP;
    let top = state.y + TIP_GAP;
    if (left + w > window.innerWidth - TIP_EDGE) left = state.x - TIP_GAP - w;
    if (top + h > window.innerHeight - TIP_EDGE) top = state.y - TIP_GAP - h;
    setPos({ left, top });
  }, [state]);

  const api = useMemo(() => ({ show, hide }), [show, hide]);
  const tip = state?.tip;
  return (
    <TipContext.Provider value={api}>
      {children}
      <div
        ref={box}
        className={`tip${on ? ' on' : ''}`}
        style={{ left: pos.left, top: pos.top }}
        role="tooltip"
        aria-hidden={!on}
      >
        {tip?.title && <div className="t1">{tip.title}</div>}
        {(tip?.rows ?? []).map((r, i) => (
          <div key={i} className="r">
            <i style={{ background: r.c ?? 'var(--tip2)', opacity: r.c ? undefined : 0 }} />
            <span className="n">{r.n}</span>
            <b>{r.v}</b>
          </div>
        ))}
        {tip?.foot && <div className={`ft ${tip.fc ?? ''}`}>{tip.foot}</div>}
      </div>
    </TipContext.Provider>
  );
}

// ---------------------------------------------------------------------------------------------------------------
// Chấm trạng thái: tròn đặc (tốt), nửa đặc (chú ý), vòng rỗng (xấu); đọc được cả khi không phân biệt màu.

export function Dot({ s }: { s: Status }) {
  return <i className={`dot ${s}`} title={STATUS_LABEL[s]} />;
}

/** Chấm trạng thái trong SVG, như `sdot` của bản mẫu. */
export function SDot({ x, y, s, r = 4 }: { x: number; y: number; s: Status; r?: number }) {
  if (s === 'g') return <circle cx={x} cy={y} r={r} style={{ fill: 'var(--good)' }} />;
  if (s === 'w') {
    const q = r - 0.75;
    return (
      <>
        <circle
          cx={x}
          cy={y}
          r={q}
          style={{ fill: 'none', stroke: 'var(--warn)', strokeWidth: 1.5 }}
        />
        <path d={`M${x},${y - q}a${q},${q} 0 0 0 0,${2 * q}z`} style={{ fill: 'var(--warn)' }} />
      </>
    );
  }
  return (
    <circle
      cx={x}
      cy={y}
      r={r - 1}
      style={{ fill: 'none', stroke: 'var(--bad)', strokeWidth: 2 }}
    />
  );
}

/** Gradient tô thanh theo màu cơ sở (pg1..pg8, pga theo màu nhấn) và vân chéo (hatch), như `grads` của bản mẫu. */
export function Grads({ id }: { id: string }) {
  const slots = Array.from({ length: BRANCH_SLOTS }, (_, i) => i + 1);
  return (
    <defs>
      {slots.map((c) => (
        <linearGradient key={c} id={`${id}pg${c}`} x1="0" x2="1">
          <stop offset="0" style={{ stopColor: `var(--cs${c})`, stopOpacity: 0.82 }} />
          <stop offset="1" style={{ stopColor: `var(--cs${c})` }} />
        </linearGradient>
      ))}
      <linearGradient id={`${id}pga`} x1="0" x2="1">
        <stop offset="0" style={{ stopColor: 'var(--acc)', stopOpacity: 0.82 }} />
        <stop offset="1" style={{ stopColor: 'var(--acc)' }} />
      </linearGradient>
      <pattern
        id={`${id}hatch`}
        width="6"
        height="6"
        patternUnits="userSpaceOnUse"
        patternTransform="rotate(45)"
      >
        <rect width="6" height="6" style={{ fill: 'var(--acc,var(--brand))', fillOpacity: 0.06 }} />
        <line
          x1="0"
          y1="0"
          x2="0"
          y2="6"
          style={{ stroke: 'var(--acc,var(--brand))', strokeOpacity: 0.35, strokeWidth: 1.5 }}
        />
      </pattern>
      {slots.map((c) => (
        <pattern
          key={c}
          id={`${id}hatch${c}`}
          width="5"
          height="5"
          patternUnits="userSpaceOnUse"
          patternTransform="rotate(45)"
        >
          <line
            x1="0"
            y1="0"
            x2="0"
            y2="5"
            style={{ stroke: `var(--cs${c})`, strokeOpacity: 0.45, strokeWidth: 1.4 }}
          />
        </pattern>
      ))}
    </defs>
  );
}
