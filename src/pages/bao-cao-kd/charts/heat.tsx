// Bản đồ nhiệt cohort của Báo cáo Kinh doanh, chép từ drawHeat và chú giải cohortCard của bản mẫu
// (design/hmt-canvas-baocao/Dashboard-HMT-ban-mau.html): mỗi hàng một nhóm theo ngày/tuần/tháng tạo cơ hội,
// mỗi cột số kỳ đã qua, ô là tỉ lệ luỹ kế; ô chưa đủ kỳ có vân chéo; nhóm nhỏ thì mờ.
import { useTipProps } from './hooks';
import { fN, fP, mix } from './format';

export type HeatRow = {
  label: string;
  /** Cỡ nhóm (số cơ hội). */
  n: number;
  /** Tỉ lệ luỹ kế theo kỳ; null là chưa đủ kỳ. */
  vals: (number | null)[];
  /** Hàng chưa có dữ liệu (ví dụ trước khi có lịch sử giai đoạn): in một dòng ghi chú thay các ô. */
  pre?: string;
};

/** Độ đậm màu nhấn thấp nhất và cao nhất của ô (phần trăm pha), như bản mẫu. */
const SHADE_MIN = 6;
const SHADE_SPAN = 94;
/** Ô từ độ đậm này trở lên in chữ màu nền. */
const SHADE_HI = 66;
/** Bề rộng cột nhãn hàng (theo ngày hẹp hơn) và cột cỡ nhóm. */
const LABEL_COL = 110; // allow-number: hình học (px) chép từ bản mẫu
const LABEL_COL_DAILY = 64;
const N_COL = 64;
/** Ramp chú giải. */
const LEGEND_RAMP = [6, 20, 34, 48, 62, 76, 90, 100]; // allow-number: độ đậm (%) chép từ bản mẫu

export function HeatGrid({
  rows,
  cols,
  colPrefix,
  daily = false,
  smallBelow,
  valueLabel,
}: {
  rows: HeatRow[];
  cols: number;
  /** Tiền tố nhãn cột (N, T, Th…). */
  colPrefix: string;
  /** Theo ngày: ô thấp, không in số trong ô, nhãn cột thưa. */
  daily?: boolean;
  /** Nhóm dưới cỡ này thì mờ và ghi «nhóm nhỏ» (từ tham số bc_min_sample hoặc cấu hình của màn). */
  smallBelow: number;
  /** Tên tỉ lệ trong tooltip (ví dụ «Đã chốt luỹ kế»). */
  valueLabel: string;
}) {
  const tipProps = useTipProps();
  const mx = Math.max(0.0001, ...rows.flatMap((r) => r.vals.filter((v): v is number => v != null)));
  const ch = daily ? 14 : 30;
  /** Nhãn cột theo ngày chỉ in mỗi 5 kỳ. */
  const dailyEvery = 5;
  return (
    <div
      className="hm"
      style={{
        gridTemplateColumns: `${daily ? LABEL_COL_DAILY : LABEL_COL}px repeat(${cols},minmax(0,1fr)) ${N_COL}px`,
      }}
    >
      <div />
      {Array.from({ length: cols }, (_, i) => (
        <div key={i} className="hd">
          {daily && i % dailyEvery ? '' : `${colPrefix}${i}`}
        </div>
      ))}
      <div className="hd" style={{ textAlign: 'right' }}>
        n
      </div>
      {rows.map((r) => {
        const small = r.n < smallBelow;
        return (
          <HeatRowCells
            key={r.label}
            r={r}
            small={small}
            ch={ch}
            daily={daily}
            mx={mx}
            colPrefix={colPrefix}
            valueLabel={valueLabel}
            tipProps={tipProps}
          />
        );
      })}
    </div>
  );
}

function HeatRowCells({
  r,
  small,
  ch,
  daily,
  mx,
  colPrefix,
  valueLabel,
  tipProps,
}: {
  r: HeatRow;
  small: boolean;
  ch: number;
  daily: boolean;
  mx: number;
  colPrefix: string;
  valueLabel: string;
  tipProps: ReturnType<typeof useTipProps>;
}) {
  return (
    <>
      <div
        className={`rl${small ? ' small' : ''}`}
        style={{ height: ch, fontSize: daily ? 11 : undefined }}
      >
        {r.label}
      </div>
      {r.pre ? (
        <div className="pre" style={{ height: ch }}>
          {r.pre}
        </div>
      ) : (
        r.vals.map((v, ci) => {
          if (v == null) return <div key={ci} className="c na" style={{ height: ch }} />;
          const p = Math.round(SHADE_MIN + (SHADE_SPAN * v) / mx);
          return (
            <div
              key={ci}
              className={`c${p >= SHADE_HI ? ' hi' : ''}${small ? ' small' : ''}`}
              style={{ height: ch, background: mix('var(--acc)', p) }}
              {...tipProps({
                title: `${r.label} · ${colPrefix}${ci}`,
                rows: [
                  { c: 'var(--acc)', n: valueLabel, v: fP(v) },
                  { n: 'Cỡ nhóm', v: `${fN(r.n)} cơ hội` },
                ],
                foot: small ? 'Nhóm nhỏ: đọc thận trọng' : '',
                fc: 'w',
              })}
            >
              {daily ? '' : fP(v)}
            </div>
          );
        })
      )}
      <div className={`nn${small ? ' small' : ''}`} style={{ height: ch }}>
        {small && !daily && <span className="sm">nhóm nhỏ</span>}
        <span>{fN(r.n)}</span>
      </div>
    </>
  );
}

/** Chú giải bản đồ nhiệt: dải màu Thấp → Cao, ô chưa đủ kỳ, cỡ nhóm. */
export function HeatLegend({ smallBelow }: { smallBelow: number }) {
  return (
    <span className="hm-leg">
      Thấp
      <span className="ramp">
        {LEGEND_RAMP.map((p) => (
          <i key={p} style={{ background: mix('var(--acc)', p) }} />
        ))}
      </span>
      Cao <span style={{ width: 12 }} />
      <i className="na" /> chưa đủ kỳ <span style={{ width: 12 }} />n = cỡ nhóm, mờ khi dưới{' '}
      {smallBelow}
    </span>
  );
}
