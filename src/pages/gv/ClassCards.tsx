// GV2-05 Lớp học trên điện thoại (khung 390px): mỗi lớp một thẻ bấm được cả thẻ: tên, trạng thái và vai, Buổi, Sĩ số, Chuyên cần, lịch cố định.
// Chỉ đổi bố cục so với bảng trên laptop; số liệu và chữ dùng chung classesLogic. Chữ trong thẻ từ cỡ thân trở lên.
import { Link } from 'react-router';
import { Tag } from '../../ui/Data';
import {
  attendanceText,
  className,
  progressText,
  roleText,
  slotPreview,
  stateTag,
  type MyClass,
} from './classesLogic';

/** Phần trăm buổi đã học (0 đến 100) cho thanh tiến độ; lớp chưa có tổng buổi thì 0. */
function progressPercent(c: Pick<MyClass, 'done_sessions' | 'total_sessions'>): number {
  if (!c.total_sessions) return 0;
  return Math.min(100, Math.round((c.done_sessions / c.total_sessions) * 100)); // allow-number: đổi tỷ lệ sang phần trăm để vẽ thanh
}

function Fact({ label, value }: { label: string; value: string }) {
  return (
    <span className="flex flex-col">
      <span className="text-body text-fg-muted">{label}</span>
      <span className="tabular text-body font-semibold">{value}</span>
    </span>
  );
}

/** `grid`: dạng thẻ nhiều cột trên laptop (canvas GV10c); không có thì một cột như điện thoại. */
export function ClassCards({ rows, grid = false }: { rows: MyClass[]; grid?: boolean }) {
  return (
    <ul
      aria-label="Lớp học của tôi"
      className={grid ? 'grid grid-cols-2 gap-3 xl:grid-cols-3' : 'flex flex-col gap-3'}
    >
      {rows.map((c) => {
        const state = stateTag(c.state);
        return (
          <li key={c.class_id}>
            <Link
              to={`/gv/lop/${c.class_id}`}
              className="focus-ring flex flex-col gap-2 rounded-card border border-border bg-surface p-3"
            >
              <span className="text-h4">{className(c)}</span>
              {grid && (
                <span className="text-caption text-fg-muted">
                  {[c.subject_name, c.grade_name, c.branch_name].filter(Boolean).join(' · ')} ·{' '}
                  {c.class_code}
                </span>
              )}
              <span className="flex flex-wrap gap-1">
                <Tag tone={state.tone} icon={state.icon}>
                  {state.label}
                </Tag>
                <Tag>{roleText(c.my_role)}</Tag>
              </span>
              <span className="grid grid-cols-2 gap-2">
                <Fact label="Buổi" value={progressText(c)} />
                <Fact label="Sĩ số" value={`${c.student_count} em`} />
                <Fact label="Chuyên cần" value={attendanceText(c)} />
              </span>
              {slotPreview(c).map((line) => (
                <span key={line} className="tabular text-body text-fg-muted">
                  {line}
                </span>
              ))}
              {grid && (
                <>
                  {/* Thanh tiến độ buổi (canvas GV10c): buổi đã học trên tổng buổi, máy chủ đếm. */}
                  <span aria-hidden="true" className="h-1.5 overflow-hidden rounded-full bg-border">
                    <span
                      className="block h-full rounded-full bg-brand-600"
                      style={{ width: `${progressPercent(c)}%` }}
                    />
                  </span>
                  <span
                    className={
                      c.state === 'DANG_HOC'
                        ? 'inline-flex min-h-11 items-center justify-center self-end rounded-control bg-brand-600 px-4 font-semibold text-neutral-0'
                        : 'inline-flex min-h-11 items-center justify-center self-end rounded-control border border-border-strong px-4 font-semibold'
                    }
                  >
                    {c.state === 'DANG_HOC' ? 'Vào lớp' : 'Xem chi tiết'}
                  </span>
                </>
              )}
            </Link>
          </li>
        );
      })}
    </ul>
  );
}
