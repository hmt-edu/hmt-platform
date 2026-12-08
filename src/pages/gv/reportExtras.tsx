// GV2-07 Báo cáo: các ô bổ sung của khung. Gọi riêng: máy chủ chưa có hàm hoặc hàm lỗi thì các ô này ẩn,
// phần còn lại của Báo cáo giữ nguyên.
import type { ReactNode } from 'react';
import { Button } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { trendTag } from './classStudentsLogic';
import { hoursText } from './hoursLogic';
import { pctText, scoreText } from './reportLogic';
import type { ReportExtras } from './reportExtrasLogic';
import {
  attentionReasonText,
  attentionRuleText,
  type ClassAttention,
} from './reportAttentionLogic';

const weekText = (key: string) => `Tuần ${key.slice(8, 10)}/${key.slice(5, 7)}`; // allow-number: cắt chuỗi yyyy-mm-dd

/** Biểu đồ cột ngang «Giờ dạy theo tuần»; mỗi dòng ghi rõ số giờ nên không phụ thuộc màu. */
export function WeeklyHours({ weeks }: { weeks: ReportExtras['hours_by_week'] }) {
  if (weeks.length === 0) return null;
  const max = Math.max(...weeks.map((w) => w.hours));
  return (
    <section aria-label="Giờ dạy theo tuần" className="flex flex-col gap-1">
      <h2 className="text-h4">Giờ dạy theo tuần</h2>
      <p className="text-caption text-fg-muted">Chỉ tính buổi Hoàn thành</p>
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

export function ClassesOverview({
  overview,
  children,
}: {
  overview: ReportExtras['classes_overview'];
  children?: ReactNode;
}) {
  return (
    <section aria-label="Tóm tắt lớp học" className="grid grid-cols-2 gap-2 md:grid-cols-3">
      <OverviewTile
        label="Chuyên cần trung bình"
        value={pctText(overview.attendance_rate)}
        note={`${overview.classes} lớp có dữ liệu`}
      />
      <OverviewTile label="Làm BTVN trung bình" value={pctText(overview.homework_rate)} />
      <OverviewTile
        label="Điểm TB nhận xét"
        value={scoreText(overview.review_avg)}
        note="Mức 1 đến 5"
      />
      {children}
    </section>
  );
}

export type AttentionState =
  | { status: 'loading' }
  | { status: 'error'; onRetry: () => void }
  | { status: 'ok'; data: ClassAttention };

/**
 * Ô «Lớp cần chú ý» (canvas GV2-07_lop_hoc): số lớp, từng lớp kèm lý do, câu ngưỡng. Máy chủ chọn lớp theo tham số QT-09.
 * Chỉ mã lớp và tỉ lệ của lớp, không có học sinh, tiền, SĐT, phụ huynh (R-GV-13). Laptop và điện thoại cùng chữ.
 */
export function AttentionClassesTile({ state }: { state: AttentionState }) {
  return (
    <section
      aria-label="Lớp cần chú ý"
      className="col-span-2 flex flex-col gap-1 rounded-control border border-border bg-surface p-3 md:col-span-1"
    >
      <p className="text-caption text-fg-muted">Lớp cần chú ý</p>
      {state.status === 'loading' && (
        <p role="status" className="text-body text-fg-muted">
          Đang tải…
        </p>
      )}
      {state.status === 'error' && (
        <>
          <p className="text-body">Chưa tải được lớp cần chú ý.</p>
          <div>
            <Button size="sm" variant="secondary" onClick={state.onRetry}>
              Thử lại
            </Button>
          </div>
        </>
      )}
      {state.status === 'ok' && (
        <>
          <p className="text-h3 tabular font-semibold">{state.data.classes.length}</p>
          {state.data.classes.length === 0 ? (
            <p className="text-body">Không có lớp nào dưới ngưỡng.</p>
          ) : (
            <ul className="flex flex-col gap-1">
              {state.data.classes.map((c) => (
                <li key={c.class_id} className="text-body">
                  <span className="font-medium">{c.class_code}</span>
                  <span className="text-fg-muted"> · {attentionReasonText(c)}</span>
                </li>
              ))}
            </ul>
          )}
          <p className="text-caption text-fg-muted">{attentionRuleText(state.data)}</p>
        </>
      )}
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
              <span className="tabular">Điểm TB nhận xét {scoreText(s.review_avg)}</span>
              <Tag tone="success">{trendTag('TANG', s.diff)?.label}</Tag>
            </span>
          </li>
        ))}
      </ul>
    </section>
  );
}
