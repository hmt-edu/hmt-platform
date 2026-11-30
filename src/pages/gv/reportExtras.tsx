// GV2-07 Báo cáo: các ô bổ sung của khung. Gọi riêng: máy chủ chưa có hàm hoặc hàm lỗi thì các ô này ẩn,
// phần còn lại của Báo cáo giữ nguyên.
import type { ReactNode } from 'react';
import { Tag } from '../../ui/Data';
import { trendTag } from './classStudentsLogic';
import { hoursText } from './hoursLogic';
import { pctText, scoreText } from './reportLogic';
import type { ReportExtras } from './reportExtrasLogic';

const weekText = (key: string) => `Tuần ${key.slice(8, 10)}/${key.slice(5, 7)}`; // allow-number: cắt chuỗi yyyy-mm-dd

/** Biểu đồ cột ngang «Giờ dạy theo tuần»; mỗi dòng ghi rõ số giờ nên không phụ thuộc màu. */
export function WeeklyHours({ weeks }: { weeks: ReportExtras['hours_by_week'] }) {
  if (weeks.length === 0) return null;
  const max = Math.max(...weeks.map((w) => w.hours));
  return (
    <section aria-label="Giờ dạy theo tuần" className="flex flex-col gap-1">
      <h2 className="text-h4">Giờ dạy theo tuần</h2>
      <p className="text-caption text-fg-muted">Chỉ tính buổi Done</p>
      <ul className="flex flex-col gap-2 rounded-control border border-border bg-surface p-3">
        {weeks.map((w) => (
          <li key={w.week_start} className="grid grid-cols-[6rem_1fr_3rem] items-center gap-2">
            <span className="text-body">{weekText(w.week_start)}</span>
            <span aria-hidden="true" className="block h-3">
              <span
                className="block h-3 rounded-control bg-brand-600"
                style={{ width: `${max > 0 ? (w.hours / max) * 100 : 0}%` }} // allow-number: phần trăm độ dài thanh
              />
            </span>
            <span className="tabular text-right font-semibold">{hoursText(w.hours)}</span>
          </li>
        ))}
      </ul>
    </section>
  );
}

function OverviewTile({ label, value, note }: { label: string; value: string; note?: ReactNode }) {
  return (
    <div className="rounded-control border border-border bg-surface p-3">
      <p className="text-caption text-fg-muted">{label}</p>
      <p className="text-h3 tabular font-semibold">{value}</p>
      {note && <p className="text-caption text-fg-muted">{note}</p>}
    </div>
  );
}

export function ClassesOverview({ overview }: { overview: ReportExtras['classes_overview'] }) {
  return (
    <section aria-label="Tóm tắt lớp học" className="grid grid-cols-2 gap-2 md:grid-cols-3">
      <OverviewTile
        label="Chuyên cần trung bình"
        value={pctText(overview.attendance_rate)}
        note={`${overview.classes} lớp có dữ liệu`}
      />
      <OverviewTile label="Làm BTVN trung bình" value={pctText(overview.homework_rate)} />
      <OverviewTile
        label="Điểm nhận xét TB"
        value={scoreText(overview.review_avg)}
        note="Mức 1 đến 5"
      />
    </section>
  );
}

export function TopImprovers({ rows }: { rows: ReportExtras['top_improvers'] }) {
  if (rows.length === 0) return null;
  return (
    <section aria-label="Tiến bộ nhiều nhất" className="flex flex-col gap-1">
      <h2 className="text-h4">Tiến bộ nhiều nhất</h2>
      <ul className="flex flex-col divide-y divide-border rounded-control border border-border bg-surface">
        {rows.map((s) => (
          <li
            key={`${s.student_id}-${s.class_id}`}
            className="flex flex-wrap items-center justify-between gap-2 p-3"
          >
            <span>
              <span className="block font-medium">{s.full_name}</span>
              <span className="block text-caption text-fg-muted">{s.class_code}</span>
            </span>
            <span className="flex items-center gap-3">
              <span className="tabular">Điểm nhận xét TB {scoreText(s.review_avg)}</span>
              <Tag tone="success">{trendTag('TANG', s.diff)?.label}</Tag>
            </span>
          </li>
        ))}
      </ul>
    </section>
  );
}
