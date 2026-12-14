// GV2-05 Lớp học trên điện thoại (khung 390px): mỗi lớp một thẻ bấm được cả thẻ: tên, trạng thái và vai, Buổi, Sĩ số, Chuyên cần, lịch cố định.
// Chỉ đổi bố cục so với bảng trên laptop; số liệu và chữ dùng chung classesLogic. Chữ trong thẻ từ cỡ thân trở lên.
import { Link } from 'react-router';
import { Tag } from '../../ui/Data';
import { Icon } from '../../ui/icons';
import { PercentRing } from './HomeRing';
import {
  attendanceText,
  className,
  progressText,
  sessionPercent,
  roleText,
  slotPreview,
  stateTag,
  type MyClass,
} from './classesLogic';

function Fact({ label, value }: { label: string; value: string }) {
  return (
    <span className="flex flex-col">
      <span className="text-body text-fg-muted">{label}</span>
      <span className="tabular text-body font-semibold">{value}</span>
    </span>
  );
}

/** Thẻ lớp dạng lưới trên laptop (artifact GV10c): viền trên và ô biểu tượng theo trạng thái, tên lớp, chip trạng thái ở góc phải,
 * «môn · khối · cơ sở», mã lớp, lịch, buổi, sĩ số kèm vòng chuyên cần, thanh tiến độ, chân là vai và nút vào lớp. */
function GridCard({ c }: { c: MyClass }) {
  const state = stateTag(c.state);
  const active = c.state === 'DANG_HOC';
  return (
    <li>
      <Link
        to={`/gv/lop/${c.class_id}`}
        className={`focus-ring flex h-full flex-col gap-3 rounded-card border border-border border-t-4 bg-surface p-4 ${active ? 'border-t-brand-600' : 'border-t-border-strong'}`}
      >
        <span className="flex items-start gap-3">
          <span
            aria-hidden="true"
            className={`flex size-11 shrink-0 items-center justify-center rounded-control ${active ? 'bg-brand-50 text-brand-700' : 'bg-surface-subtle text-fg-muted'}`}
          >
            <Icon name="classes" />
          </span>
          <span className="flex min-w-0 flex-1 flex-col">
            <span className="text-h4">{c.subject_name ?? c.class_code}</span>
            <span className="text-caption text-fg-muted">
              {[c.subject_name, c.grade_name, c.branch_name].filter(Boolean).join(' · ')}
            </span>
            <span className="text-caption text-fg-muted">{c.class_code}</span>
          </span>
          <Tag tone={state.tone} icon={state.icon}>
            {state.label}
          </Tag>
        </span>
        {slotPreview(c).map((line) => (
          <span key={line} className="tabular flex items-center gap-2 text-body text-fg-muted">
            <Icon name="calendar" />
            {line}
          </span>
        ))}
        <span className="flex items-end justify-between gap-2">
          <span className="tabular text-body">Buổi: {progressText(c).replace('/', ' / ')}</span>
          <span className="flex items-center gap-2 text-body">
            <span className="tabular">{c.student_count} học sinh</span>
            <PercentRing value={c.attendance.rate} color="var(--success-solid)" />
            <span className="tabular">{attendanceText(c)}</span>
          </span>
        </span>
        <span aria-hidden="true" className="h-1.5 overflow-hidden rounded-full bg-border">
          <span
            className="block h-full rounded-full bg-brand-600"
            style={{ width: `${sessionPercent(c)}%` }}
          />
        </span>
        <span className="mt-auto flex items-center justify-between gap-2">
          <span className="flex items-center gap-1.5 text-body text-fg-muted">
            <Icon name="user" />
            {roleText(c.my_role)}
          </span>
          <span
            className={
              active
                ? 'inline-flex min-h-11 items-center justify-center gap-1.5 rounded-control bg-brand-600 px-4 font-semibold text-neutral-0'
                : 'inline-flex min-h-11 items-center justify-center rounded-control border border-border-strong px-4 font-semibold'
            }
          >
            {active && <Icon name="arrowRight" />}
            {active ? 'Vào lớp' : 'Xem chi tiết'}
          </span>
        </span>
      </Link>
    </li>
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
        if (grid) return <GridCard key={c.class_id} c={c} />;
        const state = stateTag(c.state);
        return (
          <li key={c.class_id}>
            <Link
              to={`/gv/lop/${c.class_id}`}
              className="focus-ring flex flex-col gap-2 rounded-card border border-border bg-surface p-3"
            >
              <span className="text-h4">{className(c)}</span>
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
            </Link>
          </li>
        );
      })}
    </ul>
  );
}
