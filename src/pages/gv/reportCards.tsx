// GV2-07 Báo cáo của tôi, bố cục ĐIỆN THOẠI 390px (ảnh Design GV2-07_dt_*, bản duyệt 30/11): mỗi bảng thành danh sách thẻ,
// tỉ lệ và điểm vẽ thành thanh ngang (ProgressBar dùng chung). Số giữ nguyên như bảng máy tính.
import type { ReactNode } from 'react';
import { Link } from 'react-router';
import { ButtonLink } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { ProgressBar } from '../../ui/Lms';
import { hoursText } from './hoursLogic';
import { askCskhUrl } from './ticketLogic';
import {
  STAGES,
  dayText,
  exportStatusText,
  lateAmountText,
  lateStageCell,
  pctText,
  scoreText,
  sessionText,
  studentProfilePath,
  slipsText,
  stageRatio,
  type ReportClass,
  type ReportSession,
  type ReportStudent,
  type ReportSummary,
} from './reportLogic';
import {
  cancelledOf,
  classTrendText,
  lateAvgText,
  sendDueText,
  type ReportExtras,
} from './reportExtrasLogic';

/** Điểm nhận xét 1–5 đổi ra phần trăm độ dài thanh. */
const SCORE_MAX = 5; // allow-number: thang điểm nhận xét 1–5 (R-V2-19), chỉ để vẽ độ dài thanh

function CardList({
  title,
  note,
  children,
}: {
  title: string;
  note?: string;
  children: ReactNode;
}) {
  return (
    <section aria-label={title} className="flex flex-col gap-1">
      <h2 className="text-h4">{title}</h2>
      {note && <p className="text-caption text-fg-muted">{note}</p>}
      <ul className="flex flex-col divide-y divide-border rounded-control border border-border bg-surface">
        {children}
      </ul>
    </section>
  );
}

function Field({ label, value }: { label: string; value: string }) {
  return (
    <div>
      <p className="text-caption text-fg-muted">{label}</p>
      <p className="tabular font-semibold">{value}</p>
    </div>
  );
}

const openSession = (id: string) => `/gv/buoi/${id}`;

export function HoursCards({
  classes,
  total,
  extras,
}: {
  classes: ReportClass[];
  total: ReportSummary['hours'];
  extras?: ReportExtras | undefined;
}) {
  return (
    <CardList title="Giờ dạy theo lớp (buổi Hoàn thành)">
      {classes.map((c) => (
        <li key={c.class_id} className="flex items-center justify-between gap-2 p-3">
          <span className="font-semibold">{c.class_code}</span>
          <span className="tabular text-body">
            {c.sessions} buổi · {hoursText(c.hours)} giờ
            {c.substitute ? ` · ${c.substitute} dạy thay` : ''}
            {extras && cancelledOf(extras, c.class_id) !== '—'
              ? ` · Huỷ ${cancelledOf(extras, c.class_id)}`
              : ''}
          </span>
        </li>
      ))}
      <li className="flex items-center justify-between gap-2 p-3 font-semibold">
        <span>Tổng</span>
        <span className="tabular">
          {total.sessions} buổi · {hoursText(total.hours)} giờ
          {total.substitute ? ` · Dạy thay ${total.substitute}` : ''}
          {total.cancelled ? ` · Huỷ ${total.cancelled}` : ''}
        </span>
      </li>
    </CardList>
  );
}

export function StageCards({
  stages,
  note,
  extras,
}: {
  stages: ReportSummary['on_time']['stages'];
  note: string;
  extras?: ReportExtras | undefined;
}) {
  return (
    <CardList title="Đúng hạn theo từng khâu" note={note}>
      {STAGES.map((st) => {
        const r = stageRatio(stages[st.key]);
        return (
          <li key={st.key} className="flex flex-col gap-1 p-3">
            <p className="flex justify-between gap-2">
              <span className="font-semibold">{st.label}</span>
              <span className="tabular font-semibold">
                {r.total === 0 ? '—' : `${r.done}/${r.total} · ${pctText(r.rate)}`}
              </span>
            </p>
            <ProgressBar value={r.rate ?? 0} label={`${st.label} đúng hạn`} className="h-2" />
            <p className="text-caption text-fg-muted">
              {st.due}
              {extras ? ` · Trễ TB (giờ): ${lateAvgText(extras.stage_late_avg_hours[st.key])}` : ''}
            </p>
          </li>
        );
      })}
    </CardList>
  );
}

export function LateCards({ rows }: { rows: ReportSession[] }) {
  return (
    <CardList title="Buổi trễ hạn trong tháng">
      {rows.map((s) => (
        <li key={s.session_id} className="flex flex-col gap-1 p-3">
          <p className="font-semibold">{sessionText(s)}</p>
          <p className="text-caption text-fg-muted">
            {dayText(s.session_date)} · {lateStageCell(s)}
          </p>
          <span>
            <Tag tone="danger" icon="warning">
              {lateAmountText(s.late_hours)}
            </Tag>
          </span>
          {/* Bảng khác biệt 30/11: chữ theo laptop, nút «Mở buổi». */}
          <Link
            to={openSession(s.session_id)}
            className="focus-ring inline-flex min-h-11 items-center text-link underline"
          >
            Mở buổi
          </Link>
        </li>
      ))}
    </CardList>
  );
}

export function ClassCards({
  classes,
  note,
  extras,
}: {
  classes: ReportClass[];
  note: string;
  extras?: ReportExtras | undefined;
}) {
  return (
    <CardList title="Kết quả theo lớp" note={note}>
      {classes.map((c) => (
        <li key={c.class_id} className="flex flex-col gap-2 p-3">
          <p className="font-semibold">{c.class_code}</p>
          <div className="grid grid-cols-2 gap-2">
            <Field label="Chuyên cần" value={pctText(c.attendance.rate)} />
            <Field label="Làm BTVN" value={pctText(c.homework.rate)} />
            <Field label="Điểm BTVN TB" value={scoreText(c.homework.avg_score)} />
            {extras && (
              <Field label="Xu hướng nhận xét" value={classTrendText(extras, c.class_id)} />
            )}
          </div>
          {(
            [
              ['Thái độ', c.review_avg.THAI_DO],
              ['Kiến thức', c.review_avg.TIEP_THU],
              ['Kỹ năng', c.review_avg.VAN_DUNG],
            ] as const
          ).map(([label, v]) => (
            <div key={label} className="grid grid-cols-[5rem_1fr_2.5rem] items-center gap-2">
              <span className="text-body">{label}</span>
              <ProgressBar
                value={v === null ? 0 : (v / SCORE_MAX) * 100} // allow-number: phần trăm độ dài thanh
                label={`${c.class_code} ${label}`}
                className="h-2"
              />
              <span className="tabular text-right font-semibold">{scoreText(v)}</span>
            </div>
          ))}
        </li>
      ))}
    </CardList>
  );
}

export function StudentCards({ students, total }: { students: ReportStudent[]; total: number }) {
  return (
    <CardList title={`Cần chú ý (${total})`}>
      {students.map((s) => (
        <li key={`${s.student_id}-${s.class_id}`} className="flex flex-col gap-1 p-3">
          {/* UX BC-2 (ảnh GV2-07_dt_hoc_sinh): tên mở Hồ sơ học sinh; nút «Nhờ CSKH liên hệ» rộng hết thẻ. */}
          <Link
            to={studentProfilePath(s)}
            className="font-semibold text-link underline-offset-2 hover:underline"
          >
            {s.full_name}
          </Link>
          <p className="text-caption text-fg-muted">{s.class_code}</p>
          <span className="flex flex-wrap gap-1">
            {s.attention.map((a) => (
              <Tag key={a.code} tone="warning" icon="warning">
                {a.text}
              </Tag>
            ))}
          </span>
          <ButtonLink
            to={askCskhUrl(s.class_id, s.student_id, 'bao-cao')}
            icon="headset"
            fullWidth
            className="mt-1 min-h-11"
          >
            Nhờ CSKH liên hệ
          </ButtonLink>
        </li>
      ))}
    </CardList>
  );
}

export function ExportClassCards({ classes }: { classes: ReportClass[] }) {
  return (
    <CardList title="Xuất báo cáo lớp và phiếu theo lớp">
      {classes.map((c) => (
        <li key={c.class_id} className="flex flex-col gap-2 p-3">
          <p className="font-semibold">{c.class_code}</p>
          <div className="grid grid-cols-2 gap-2">
            <Field
              label="Báo cáo lớp đã xuất"
              value={`${c.class_report.exported}/${c.class_report.sessions}`}
            />
            <Field label="Phiếu từng em đã xuất" value={slipsText(c.class_report)} />
          </div>
          <p className="flex items-center gap-2">
            <span className="text-caption text-fg-muted">Tình trạng</span>
            <ExportStatus report={c.class_report} />
          </p>
        </li>
      ))}
    </CardList>
  );
}

/** «Đủ» (xanh, dấu tích) hoặc «n buổi chưa xuất» (vàng), như khung GV2-07 Xuất báo cáo. */
export function ExportStatus({ report }: { report: ReportClass['class_report'] }) {
  const full = report.exported >= report.sessions;
  return (
    <Tag tone={full ? 'success' : 'warning'} icon={full ? 'checkMark' : 'warning'}>
      {exportStatusText(report)}
    </Tag>
  );
}

export function PendingExportCards({
  rows,
  extras,
}: {
  rows: ReportSession[];
  extras?: ReportExtras | undefined;
}) {
  return (
    <CardList title="Buổi chưa xuất báo cáo lớp">
      {rows.map((s) => (
        <li key={s.session_id} className="flex flex-col gap-1 p-3">
          <p className="font-semibold">{sessionText(s)}</p>
          <p className="text-caption text-fg-muted">
            {dayText(s.session_date)}
            {extras ? ` · Hạn xuất ${sendDueText(extras, s.session_id)}` : ''}
          </p>
          <span>
            <Tag tone="warning" icon="warning">
              Chưa xuất báo cáo lớp
            </Tag>
          </span>
          <ButtonLink to={openSession(s.session_id)} icon="download" fullWidth>
            Mở và xuất
          </ButtonLink>
        </li>
      ))}
    </CardList>
  );
}
