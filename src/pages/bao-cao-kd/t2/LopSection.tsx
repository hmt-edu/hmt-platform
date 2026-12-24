// Phần «Lớp» của Chi tiết cơ sở (14.3), dựng theo renderT2 và scaleCard của bản mẫu; số từ app.report_business (T2, LOP)
// và app.report_class_table (mig 918, lớp yếu nhất lên đầu, phân trang ở DB).
import { useState } from 'react';
import { Dot } from '../charts/core';
import { fN, fP, statusOf, type Status } from '../charts/format';
import { ChartCard, Seg } from '../charts/parts';
import { StripChart } from '../charts/shapes';
import { gradeLabel, pct01, pctCss, ratio } from './t2Logic';
import {
  useAttendWindowDays,
  useClassTable,
  useFillThresholds,
  type Lop,
  type Section,
} from './useT2Data';

const DIMS = [
  ['grade', 'Khối'],
  ['subject', 'Môn'],
  ['ctype', 'Loại lớp'],
  ['level', 'Trình độ'],
  ['mode', 'Hình thức'],
] as const;
type Dim = (typeof DIMS)[number][0];

/** Lọc Bảng lớp theo loại lớp (Q-118, mig 936). */
const KINDS = [
  ['ALL', 'Tất cả'],
  ['NHOM', 'Lớp chung'],
  ['RIENG', 'Kèm riêng'],
] as const;
type KindKey = (typeof KINDS)[number][0];

/** Số dòng bảng lớp hiện lúc đầu, như bản mẫu; «Xem cả» lấy tới mức tối đa một trang của DB. */
const TABLE_FIRST = 10; // allow-number: số dòng đầu chép từ bản mẫu
const TABLE_MAX = 100; // allow-number: tối đa một trang (luật hiệu năng)

/** Thanh ngắn nhất vẫn thấy được (2% bề rộng), độ đậm tên lớp: chép từ bản mẫu. */
const MIN_BAR = 0.02; // allow-number: hình học chép từ bản mẫu
const BOLD = 600; // allow-number: độ đậm chữ chép từ bản mẫu

const f1 = (v: number | null) => (v == null ? '—' : v.toFixed(1).replace('.', ','));

export function LopCards({ lop }: { lop: Section<Lop> }) {
  const sc = lop.metrics.QUY_MO_LOP;
  const m16 = lop.metrics.M16_LAP_DAY;
  const [dim, setDim] = useState<Dim>('grade');
  const rows = sc.by_dim[dim] ?? [];
  const mx = Math.max(1, ...rows.map((r) => r.students));
  const bigRow = rows.slice().sort((a, b) => b.students - a.students)[0];
  const lowRow = rows
    .filter((r) => r.fill_pct != null)
    .sort((a, b) => (a.fill_pct ?? 0) - (b.fill_pct ?? 0))[0];
  const th = useFillThresholds();
  const low = ratio(th.data?.low ?? null);
  const high = ratio(th.data?.high ?? null);
  const classes = (m16.by_dim?.class ?? []).filter((c) => c.max > 0 && c.value != null);
  const nLow = m16.buckets.VANG ?? 0;
  const nHigh = m16.buckets.DAY ?? 0;
  const nMid = m16.buckets.VUA ?? 0;
  /** Lớp chung đã đặt sĩ số tối đa, đếm theo nhóm lớp (mig 960); lớp chưa đặt sĩ số (CHUA_DAT) không có chấm. */
  return (
    <>
      <ChartCard
        span="s12"
        h="hauto"
        sec="lop"
        eb="Quy mô lớp · xem theo chiều"
        title={
          bigRow
            ? `${bigRow.label} đông học sinh nhất (${fN(bigRow.students)} lượt)${lowRow?.fill_pct != null ? `; ${lowRow.label} lấp đầy thấp nhất (${fP(pct01(lowRow.fill_pct))})` : ''}`
            : 'Cơ sở chưa có lớp đang chạy'
        }
        tools={<Seg label="Xem theo" options={DIMS} value={dim} onChange={setDim} />}
        foot="Sĩ số TB và % lấp đầy chỉ tính lớp chung; kèm riêng hiện «—»"
      >
        <div className="sck">
          <div>
            {/* Q-118 (mig 936): số lớn chỉ đếm lớp chung. Chat 15:06 22/12: vẫn hiện số lớp kèm riêng (bỏ khỏi tổng, không bỏ khỏi màn). */}
            <span>Lớp đang chạy</span>
            <b>{fN(sc.value)}</b>
            <small>
              {fN(sc.group_classes)} lớp chung · {fN(sc.private_classes)} kèm riêng
            </small>
            <small>Kèm riêng: {fN(sc.private_students ?? 0)} học sinh đang học kèm</small>
          </div>
          <div>
            <span>Học sinh trong lớp</span>
            <b>{fN(sc.students)}</b>
            <small>một em học 2 lớp tính 2 lượt</small>
          </div>
          <div>
            <span>Sĩ số TB lớp chung</span>
            <b>{f1(sc.avg_size)}</b>
            <small>học sinh / lớp</small>
          </div>
          <div>
            <span>% lấp đầy lớp chung</span>
            <b>{sc.fill_pct == null ? '—' : fP(pct01(sc.fill_pct))}</b>
            <small>sĩ số ÷ sĩ số tối đa</small>
          </div>
        </div>
        <div className="sc-wrap">
          <table className="sctbl">
            <thead>
              <tr>
                <th>{DIMS.find((d) => d[0] === dim)?.[1]}</th>
                <th className="num">Số lớp</th>
                <th>Số học sinh</th>
                <th className="num">Sĩ số TB</th>
                <th className="num">% lấp đầy</th>
              </tr>
            </thead>
            <tbody>
              {rows.map((r) => (
                <tr key={r.key}>
                  <td>{r.label}</td>
                  {/* Q-118: Số lớp chỉ đếm lớp chung; hàng chỉ có kèm riêng hiện 0 (có số liệu, không phải «—», UX-I05). */}
                  <td className="num">{fN(r.classes)}</td>
                  <td>
                    <div className="scb">
                      <i style={{ width: pctCss(Math.max(MIN_BAR, r.students / mx)) }} />
                      <span>{fN(r.students)}</span>
                    </div>
                  </td>
                  <td className="num">{f1(r.avg_size)}</td>
                  <td className="num">{r.fill_pct == null ? '—' : fP(pct01(r.fill_pct))}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </ChartCard>
      <ChartCard
        span="s12"
        sec="lop"
        eb="% lấp đầy lớp chung · mỗi chấm một lớp"
        title={`${fN(nLow)} lớp vắng nên xem gộp; ${fN(nHigh)} lớp đông có thể mở thêm`}
        // Mig 1046 (anh chốt 14:03 23/12): máy chủ đếm từng lớp, số ở ba vùng bằng số chấm; bỏ chú thích «N lớp, M chấm».
        foot="Ngưỡng vắng, đông lấy ở Cài đặt › Báo cáo"
      >
        {low != null && high != null && (
          <StripChart
            low={low}
            high={high}
            // Soi UX BC vòng hai (dòng 1): số trên ba vùng là số máy chủ đếm (từng lớp, mig 1046), cộng lại bằng thẻ «Lớp đang chạy».
            counts={[nLow, nMid, nHigh]}
            classes={classes.map((c) => ({
              name: c.key,
              fill: pct01(c.value ?? 0),
              size: `${fN(c.students)} / ${fN(c.max)}`,
              attendance: null,
            }))}
          />
        )}
      </ChartCard>
      <ClassTable />
    </>
  );
}

const lvl = (bad: number): Status => (bad >= 2 ? 'b' : bad === 1 ? 'w' : 'g'); // allow-number: số chỉ số xấu, như bản mẫu

function ClassTable() {
  const [all, setAll] = useState(false);
  const [kind, setKind] = useState<KindKey>('ALL');
  const q = useClassTable(all ? TABLE_MAX : TABLE_FIRST, kind === 'ALL' ? null : kind);
  const win = useAttendWindowDays().data;
  // Mig 960 (Q-130): total đếm lớp theo nhóm (Đại + Hình là một lớp); row_total là số dòng của bảng, dùng cho nút Xem thêm và chữ «Xem cả N» (Chat 16:55).
  const total = q.data?.total ?? 0;
  const rowTotal = q.data?.row_total ?? total;
  const cell = (v: number | null, st: string | null) => {
    const s = statusOf(st);
    return (
      <span className="cl">
        {s && s !== 'g' && <Dot s={s} />}
        {v == null ? '—' : fP(pct01(v))}
      </span>
    );
  };
  return (
    <div className="card anim in s12 hauto" data-sec="lop">
      <div className="ch-top">
        {/* Chat chốt 16.6: bảng lấy lớp đang chạy HÔM NAY, không theo kỳ đã chọn; tiêu đề ghi rõ để khỏi hiểu nhầm. */}
        <span className="eb">
          Bảng lớp · Lớp đang chạy hôm nay
          {win != null ? ` · chuyên cần ${fN(win)} ngày gần nhất` : ''}
        </span>
        <span className="ch-tools">
          <Seg label="Loại lớp" options={KINDS} value={kind} onChange={setKind} />
          <span className="leg">
            <span>
              <Dot s="b" /> dưới ngưỡng
            </span>
            <span>
              <Dot s="w" /> sát ngưỡng
            </span>
          </span>
        </span>
      </div>
      <div className="ch-t">Lớp yếu nhất lên đầu: vắng, chuyên cần thấp, tái tục thấp</div>
      {/* Soi UX chat-soi (24/12): bảng rộng tối thiểu 980px phải nằm trong khung cuộn .tw, không đẩy cả trang cuộn ngang ở 1280. */}
      <div className="tw">
        <table className="tb">
          <thead>
            <tr>
              <th>Lớp</th>
              <th className="r">Khối</th>
              <th>Giáo viên</th>
              <th className="r">Sĩ số</th>
              <th>% lấp đầy</th>
              <th className="r">Chuyên cần</th>
              <th className="r">% BTVN</th>
              <th className="r">Tái tục 3 tháng</th>
              <th className="r">Mức</th>
            </tr>
          </thead>
          <tbody>
            {(q.data?.rows ?? []).map((c) => {
              const fill = c.fill_pct == null ? null : pct01(c.fill_pct);
              return (
                <tr key={c.id}>
                  <td>
                    <b style={{ fontWeight: BOLD }}>{c.code}</b>
                  </td>
                  <td className="r">{gradeLabel(c.grade_code)}</td>
                  {/* Cột Giáo viên theo bản mẫu (lệch soi staging 22/12: bảng thiếu cột này). Lớp chưa có giáo viên ở khung giờ đang dùng
                      ghi «Chưa phân công», không để gạch (Soi UX BC vòng hai dòng 8, Chat 11:01). */}
                  <td className="mut">{c.teacher_name ?? 'Chưa phân công'}</td>
                  <td className="r">
                    {fN(c.students)}
                    {c.max_students ? `/${fN(c.max_students)}` : ''}
                  </td>
                  <td>
                    {fill == null ? (
                      <span className="mut">—</span>
                    ) : (
                      <>
                        <span className="mb">
                          <i
                            style={{
                              width: pctCss(Math.min(1, fill)),
                              ...(c.bucket === 'VANG' ? { background: 'var(--warn)' } : {}),
                            }}
                          />
                        </span>
                        {fP(fill)} {c.bucket === 'VANG' && <Dot s="w" />}
                      </>
                    )}
                  </td>
                  <td className="r">{cell(c.attend_pct, c.attend_status)}</td>
                  <td className="r">{cell(c.homework_pct, null)}</td>
                  <td className="r">{cell(c.renew_pct, c.renew_status)}</td>
                  <td className="r">
                    {/* Lớp chưa có số nào để xét (chưa học buổi nào, chưa có phiếu) thì không chấm mức. */}
                    {c.fill_pct == null &&
                    c.attend_pct == null &&
                    c.homework_pct == null &&
                    c.renew_pct == null ? (
                      <span className="mut">—</span>
                    ) : (
                      <Dot s={lvl(c.bad_count)} />
                    )}
                  </td>
                </tr>
              );
            })}
          </tbody>
        </table>
        {rowTotal > TABLE_FIRST && (
          <button type="button" className="tb-more" onClick={() => setAll((x) => !x)}>
            {all
              ? 'Thu gọn'
              : `Xem ${rowTotal > TABLE_MAX ? `${fN(TABLE_MAX)} / ${fN(rowTotal)}` : `cả ${fN(rowTotal)}`} lớp`}{' '}
            →
          </button>
        )}
      </div>
    </div>
  );
}
