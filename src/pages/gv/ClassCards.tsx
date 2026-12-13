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
