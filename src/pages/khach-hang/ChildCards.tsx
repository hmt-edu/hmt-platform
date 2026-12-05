// Tab «Các con» của hồ sơ phụ huynh (KH-02, canvas 9933: thẻ từng con): mỗi con một thẻ, cả thẻ bấm được để mở hồ sơ học sinh.
import { Link } from 'react-router';
import { Tag } from '../../ui/Data';
import { studentPath } from './custConfig';
import { STUDENT_STATUS_LABEL, studentStatusTone, type ParentRecord } from './custTypes';

export function ChildCards({ rows }: { rows: ParentRecord['children'] }) {
  if (rows.length === 0) return <p className="py-2 text-fg-muted">Chưa có học sinh.</p>;
  return (
    <ul aria-label="Các con" className="grid grid-cols-1 gap-3 md:grid-cols-2 xl:grid-cols-3">
      {rows.map((c) => (
        <li key={c.id}>
          <Link
            to={studentPath(c.id)}
            className="flex h-full flex-col gap-1 rounded-box border border-border bg-surface px-3 py-2 hover:border-brand-500 focus-visible:outline-2"
          >
            <span className="font-semibold text-link">{c.full_name}</span>
            <span className="text-caption text-fg-muted">
              {c.code}
              {c.grade ? ` · Lớp ${c.grade}` : ''}
            </span>
            <span>
              <Tag tone={studentStatusTone(c.status)} dot>
                {STUDENT_STATUS_LABEL[c.status]}
              </Tag>
            </span>
          </Link>
        </li>
      ))}
    </ul>
  );
}
