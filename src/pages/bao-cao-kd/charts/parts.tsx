// Mảnh khung dùng chung của Báo cáo Kinh doanh: thẻ biểu đồ, ô chuyển (seg), pill thay đổi, ô KPI.
// Chép từ `card`, `seg`, `dp`, `darr`, `kpiCell`, `runCounts` của bản mẫu (design/hmt-canvas-baocao/).
import {
  useEffect,
  useLayoutEffect,
  useRef,
  useState,
  type CSSProperties,
  type ReactNode,
} from 'react';
import { Dot } from './core';
import { delay, prefersReducedMotion, useInView } from './hooks';
import { deltaOf, fP, type DeltaKind, type Status } from './format';

export type Span = 's3' | 's4' | 's5' | 's6' | 's7' | 's8' | 's12' | '';
export type CardHeight = 'h170' | 'h300' | 'h320' | 'h360' | 'hauto';

/** Thẻ biểu đồ: tiêu đề nhỏ (eb), câu kết luận (title), công cụ, thân, chú thích chân. */
export function ChartCard({
  eb,
  title,
  tools,
  ctl,
  foot,
  span = 's6',
  h = 'h320',
  bad = false,
  sec,
  className = '',
  style,
  children,
}: {
  eb: ReactNode;
  title?: ReactNode;
  tools?: ReactNode;
  ctl?: ReactNode;
  foot?: ReactNode;
  span?: Span;
  h?: CardHeight;
  bad?: boolean;
  /** Phần báo cáo chứa thẻ (ketqua, tuyensinh…), để bấm cơ sở trên Tầng 1 mở đúng phần ở Tầng 2. */
  sec?: string;
  className?: string;
  style?: CSSProperties;
  children: ReactNode;
}) {
  const [ref, inView] = useInView<HTMLDivElement>();
  const cls = ['card', 'anim', span, h, bad ? 'bad' : '', inView ? 'in' : '', className]
    .filter(Boolean)
    .join(' ');
  return (
    <div ref={ref} className={cls} data-sec={sec} style={style}>
      <div className="ch-top">
        <span className="eb">{eb}</span>
        {tools != null && <span className="ch-tools">{tools}</span>}
      </div>
      {title != null && <div className="ch-t">{title}</div>}
      {ctl != null && <div className="ch-ctl">{ctl}</div>}
      {children}
      {foot != null && <div className="ch-f">{foot}</div>}
    </div>
  );
}

/** Ô chuyển nhiều lựa chọn, có nền trượt dưới lựa chọn đang chọn. */
export function Seg<K extends string>({
  label,
  options,
  value,
  onChange,
}: {
  label: string;
  options: readonly (readonly [K, string])[];
  value: K;
  onChange: (v: K) => void;
}) {
  const box = useRef<HTMLDivElement | null>(null);
  const [thumb, setThumb] = useState<CSSProperties>({ width: 0 });
  useLayoutEffect(() => {
    const on = box.current?.querySelector<HTMLButtonElement>('button.on');
    if (!on) return;
    setThumb({ width: on.offsetWidth, left: 2, transform: `translateX(${on.offsetLeft - 2}px)` });
  }, [value, options]);
  return (
    <div ref={box} className="seg" role="radiogroup" aria-label={label}>
      {options.map(([k, l]) => (
        <button
          key={k}
          type="button"
          role="radio"
          aria-checked={k === value}
          className={k === value ? 'on' : ''}
          onClick={() => onChange(k)}
        >
          {l}
        </button>
      ))}
      <i className="th" style={thumb} />
    </div>
  );
}

/** Pill thay đổi so với kỳ so sánh (▲ 12% xanh, ▼ 3 điểm đỏ…), như `dp`. Không có kỳ so sánh thì không hiện. */
export function DeltaPill({
  cur,
  prev,
  up = true,
  kind = 'rel',
}: {
  cur: number;
  prev: number | null | undefined;
  up?: boolean;
  kind?: DeltaKind;
}) {
  const d = deltaOf(cur, prev, up, kind);
  if (!d) return null;
  if (d.cls === 'n') return <span className="pill n">= 0</span>;
  return (
    <span className={`pill ${d.cls}`}>
      {d.arrow} {d.text}
    </span>
  );
}

/** Mũi tên thay đổi gọn dùng trong dải công thức, như `darr`. */
export function DeltaArrow({
  cur,
  prev,
  up = true,
  kind = 'rel',
}: {
  cur: number;
  prev: number | null | undefined;
  up?: boolean;
  kind?: DeltaKind;
}) {
  const d = deltaOf(cur, prev, up, kind);
  if (!d) return null;
  if (d.cls === 'n') return <span className="fx-arr n">=</span>;
  return (
    <span className={`fx-arr ${d.cls}`}>
      {d.arrow}
      {d.text.replace(' điểm', '')}
    </span>
  );
}

/** Các ô số đã đếm lên một lần trong phiên trang (CountUp `onceKey`). */
const COUNTED = new Set<string>();

/** Thời gian đếm số khi thẻ KPI vào khung, như bản mẫu. */
const COUNT_MS = 800; // allow-number: hiệu ứng (ms) chép từ bản mẫu

/**
 * Số đếm lên từ 0 khi `run` bật, CHỈ lần đầu; giảm chuyển động thì hiện ngay.
 * Soi UX báo cáo dòng 11 (BC-02): số đổi sau đó (đổi cơ sở, kỳ, Làm mới) hiện ngay số mới, không đếm lại từ 0
 * (đếm lại làm thẻ chạy qua nhiều số tạm, người xem nhanh đọc nhầm).
 */
export function CountUp({
  v,
  fmt,
  run,
  onceKey,
}: {
  v: number;
  fmt: (x: number) => string;
  run: boolean;
  /** Tên ô số: đã đếm một lần trong phiên trang thì lần gắn lại (sau khung xương khi đổi cơ sở) hiện ngay. */
  onceKey?: string | undefined;
}) {
  const [reduced] = useState(prefersReducedMotion);
  const [shown, setShown] = useState(0);
  const [done, setDone] = useState(() => onceKey !== undefined && COUNTED.has(onceKey));
  const animate = run && !reduced && !done;
  useEffect(() => {
    if (!animate) return;
    let raf = 0;
    const t0 = performance.now();
    const step = (t: number) => {
      const k = Math.min(1, (t - t0) / COUNT_MS);
      setShown(v * (1 - (1 - k) ** 3));
      if (k < 1) raf = requestAnimationFrame(step);
      else {
        if (onceKey !== undefined) COUNTED.add(onceKey);
        setDone(true);
      }
    };
    raf = requestAnimationFrame(step);
    return () => cancelAnimationFrame(raf);
  }, [v, animate, onceKey]);
  return <>{fmt(animate ? shown : v)}</>;
}

/** Phần trăm cho CSS (0..1 → «42%»). */
const pctCss = (x: number): string => `${x * 100}%`; // allow-number: đổi tỉ lệ ra phần trăm
/** Độ đậm của số phần trăm dưới thanh tiến độ. */
const STRONG_WEIGHT = 600; // allow-number: độ đậm chữ chép từ bản mẫu

/** Thang của thanh tiến độ: luôn chừa chỗ tới 110% mục tiêu. */
const BULLET_HEADROOM = 1.1;

export type Kpi = {
  label: string;
  icon: ReactNode;
  value: number;
  target: number | null;
  /** Nhịp hôm nay (0..1): phần tháng đã qua; 1 là cả tháng. */
  pace: number;
  status: Status | null;
  fmt: (v: number) => string;
  /** Pill thay đổi và chữ sau nó (ví dụ «so với kỳ trước»). */
  delta?: ReactNode;
  deltaLabel?: string;
  hero?: boolean;
  onClick?: () => void;
  /** Dòng «Chậm nhịp» dưới ô (Tổng quan công ty): mỗi cơ sở một mục; bỏ trống thì không có dòng. */
  lag?: PaceLagItem[];
};

/** Một cơ sở trong dòng «Chậm nhịp»: tỉ lệ đạt mục tiêu và trạng thái so nhịp (app.bckd_rate_status). */
export type PaceLagItem = {
  code: string;
  name: string;
  slot: number;
  ratio: number;
  status: Status | null;
};

/**
 * Dòng «Chậm nhịp» dưới ô KPI, chép bản mẫu (kpiCell, csrow): các cơ sở chưa đạt nhịp, chậm nhất trước, mỗi mục chấm trạng thái,
 * mã cơ sở và % đạt; mọi cơ sở đạt nhịp thì «Cả n cơ sở đạt nhịp». Cơ sở chưa đủ số để xét (trạng thái null) không tính.
 */
export function PaceLagRow({ items }: { items: PaceLagItem[] }) {
  const rated = items.filter((x): x is PaceLagItem & { status: Status } => x.status != null);
  if (rated.length === 0) return null;
  const lag = rated.filter((x) => x.status !== 'g').sort((a, b) => a.ratio - b.ratio);
  return (
    <div className="k-cs">
      {lag.length > 0 ? (
        <>
          <span className="k-cs-l">Chậm nhịp:</span>
          {lag.map((x) => (
            <span key={x.code} data-cs={x.slot} title={x.name}>
              <Dot s={x.status} />
              {x.code} <b>{fP(x.ratio)}</b>
            </span>
          ))}
        </>
      ) : (
        <span>
          <Dot s="g" />
          Cả {rated.length} cơ sở đạt nhịp
        </span>
      )}
    </div>
  );
}

/** Một ô của dải KPI: số lớn, thay đổi, thanh tiến độ với vạch mục tiêu và vạch nhịp. */
export function KpiCell({ k, i, run }: { k: Kpi; i: number; run: boolean }) {
  const r = k.target ? k.value / k.target : null;
  const scale = r == null ? BULLET_HEADROOM : Math.max(BULLET_HEADROOM, r);
  const cls = ['kpi', k.hero ? 'hero' : '', k.status === 'b' ? 'bad' : '']
    .filter(Boolean)
    .join(' ');
  const body = (
    <>
      <div className="k-top">
        {k.status && <Dot s={k.status} />}
        <span className="eb">{k.label}</span>
        <span className="k-ic">{k.icon}</span>
      </div>
      <div className="k-v">
        <span>
          <CountUp v={k.value} fmt={k.fmt} run={run} onceKey={k.label} />
        </span>
      </div>
      <div className="k-c">
        {k.delta}
        {k.deltaLabel && <span>{k.deltaLabel}</span>}
      </div>
      {r != null && k.target != null && (
        <>
          <div className="bul">
            <i className="f" style={delay(i * 40, { width: pctCss(Math.min(1, r / scale)) })} />
            <i className="tg" style={{ left: `calc(${pctCss(1 / scale)} - 1px)` }} />
            {k.pace < 1 && <i className="pc" style={{ left: pctCss(k.pace / scale) }} />}
          </div>
          <div className="k-b">
            <span>
              <b style={{ color: 'var(--text)', fontWeight: STRONG_WEIGHT }}>{fP(r)}</b> của{' '}
              {k.fmt(k.target)}
            </span>
            <span>{k.pace < 1 ? `nhịp ${fP(k.pace)}` : 'cả tháng'}</span>
          </div>
        </>
      )}
      {k.lag && <PaceLagRow items={k.lag} />}
    </>
  );
  return k.onClick ? (
    <div
      className={cls}
      role="button"
      tabIndex={0}
      onClick={k.onClick}
      onKeyDown={(e) => {
        if (e.key === 'Enter' || e.key === ' ') {
          e.preventDefault();
          k.onClick?.();
        }
      }}
    >
      {body}
    </div>
  ) : (
    <div className={cls}>{body}</div>
  );
}

/** Dải KPI 4 ô ở đầu phần Kết quả. */
export function KpiStrip({ items }: { items: Kpi[] }) {
  const [ref, inView] = useInView<HTMLDivElement>();
  return (
    <div
      ref={ref}
      className={`card anim s12 kpis${inView ? ' in' : ''}`}
      style={{ padding: 0, height: 'auto' }}
    >
      {items.map((k, i) => (
        <KpiCell key={k.label} k={k} i={i} run={inView} />
      ))}
    </div>
  );
}

/** Chú giải nhỏ (ô màu hoặc nét) ở góc thẻ. */
export function Legend({
  items,
}: {
  items: { label: string; color?: string; kind?: 'box' | 'line' | 'dash' }[];
}) {
  return (
    <span className="leg">
      {items.map((it) => (
        <span key={it.label}>
          <i
            className={it.kind === 'line' ? 'ln' : it.kind === 'dash' ? 'dsh' : undefined}
            style={it.kind === 'dash' ? undefined : { background: it.color }}
          />
          {it.label}
        </span>
      ))}
    </span>
  );
}

/** Nhãn vàng «Dữ liệu chưa đủ» kèm giải thích khi rê chuột. */
export function DataChip({ why }: { why: string }) {
  return (
    <span className="datachip" title={why}>
      Dữ liệu chưa đủ
    </span>
  );
}
