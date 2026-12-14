// Vòng phần trăm và đường xu hướng nhỏ của khối «Tổng quan» ở Trang chủ (canvas S01). Chỉ vẽ số máy chủ đã tính.

const RING = 40; // allow-number: kích thước vòng (px)
const STROKE = 6; // allow-number: độ dày vòng (px)

/** Vòng tròn tô theo phần trăm 0–100 (null thì vòng trống). Trang trí: số đã có ở chữ bên cạnh. */
export function PercentRing({ value, color }: { value: number | null; color: string }) {
  const r = (RING - STROKE) / 2;
  const c = 2 * Math.PI * r;
  const pct = value === null ? 0 : Math.min(Math.max(value, 0), 100); // allow-number: phần trăm
  return (
    <svg
      aria-hidden="true"
      width={RING}
      height={RING}
      viewBox={`0 0 ${RING} ${RING}`}
      className="shrink-0 -rotate-90 short:size-7"
    >
      <circle
        cx={RING / 2}
        cy={RING / 2}
        r={r}
        fill="none"
        // Vòng nền là màu của vòng nhạt đi (artifact S01: phần còn lại của 82% là cam nhạt), 0% vẫn thấy vòng.
        stroke={`color-mix(in srgb, ${color} 20%, transparent)`}
        strokeWidth={STROKE}
      />
      {pct > 0 && (
        <circle
          cx={RING / 2}
          cy={RING / 2}
          r={r}
          fill="none"
          stroke={color}
          strokeWidth={STROKE}
          strokeLinecap="round"
          strokeDasharray={`${(pct / 100) * c} ${c}`} // allow-number: phần trăm
        />
      )}
    </svg>
  );
}

const SPARK_W = 72; // allow-number: bề rộng đường xu hướng (px)
const SPARK_H = 24; // allow-number: chiều cao đường xu hướng (px)
const DOT = 4; // allow-number: đường kính chấm cuối đường xu hướng (px)

/** Đường xu hướng nhỏ theo các điểm có số (bỏ điểm null); dưới 2 điểm thì không vẽ. Trang trí. */
export function Sparkline({ values }: { values: (number | null)[] }) {
  const pts = values.filter((v): v is number => v !== null);
  if (pts.length < 2) return null; // allow-number: cần ít nhất 2 điểm để vẽ đường
  const lo = Math.min(...pts);
  const hi = Math.max(...pts);
  const span = hi - lo || 1;
  const xy = pts.map((v, i) => ({
    x: (i * (SPARK_W - DOT)) / (pts.length - 1),
    y: SPARK_H - DOT - ((v - lo) / span) * (SPARK_H - 2 * DOT),
  }));
  const path = xy.map((p) => `${p.x},${p.y}`).join(' ');
  const last = xy[xy.length - 1]!;
  // Vùng tô nhạt dưới đường (artifact S01), khép xuống đáy khung.
  const area = `0,${SPARK_H} ${path} ${last.x},${SPARK_H}`;
  return (
    <svg
      aria-hidden="true"
      width={SPARK_W}
      height={SPARK_H}
      viewBox={`0 0 ${SPARK_W} ${SPARK_H}`}
      className="shrink-0"
    >
      <polygon points={area} fill="var(--brand-500)" fillOpacity={0.12} />
      <polyline points={path} fill="none" stroke="var(--brand-500)" strokeWidth="2" />
      <circle cx={last.x} cy={last.y} r={DOT / 2} fill="var(--brand-500)" />
    </svg>
  );
}
