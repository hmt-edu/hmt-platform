// GV11 Nhận xét, BTVN: khối «Học sinh cần chú ý» theo artifact (tên, lý do, chip trạng thái, liên kết Hồ sơ). Dùng chung hai tab.
// Dữ liệu là dòng học sinh của app.teacher_class_student_stats; máy chủ đã quyết cảnh báo và ghép chữ (R-GV-08, R-GV-12).
import { Link } from 'react-router';
import { Tag } from '../../ui/Data';
import { GvAvatar } from '../../ui/GvAvatar';
import { Icon } from '../../ui/icons';
import { attentionItems, studentStatusTag, type StudentRow } from './classStudentsLogic';

export function ClassAttention({
  classId,
  rows,
  kind,
}: {
  classId: string;
  rows: StudentRow[];
  kind: 'review' | 'homework';
}) {
  const items = attentionItems(rows, kind);
  return (
    <section
      aria-labelledby={`gv11-chu-y-${kind}`}
      className="flex flex-col gap-2 rounded-card border border-border bg-surface p-4"
    >
      <h2 id={`gv11-chu-y-${kind}`} className="flex items-center gap-3 text-h4">
        <span
          aria-hidden="true"
          className="flex size-10 items-center justify-center rounded-control bg-danger-subtle text-on-danger-subtle"
        >
          <Icon name="alert" />
        </span>
        Học sinh cần chú ý
      </h2>
      {items.length === 0 ? (
        <p className="text-body text-fg-muted">Chưa có em nào cần chú ý.</p>
      ) : (
        <ul>
          {items.map((i) => {
            const t = studentStatusTag(i.status);
            return (
              <li
                key={i.row.student_id}
                className="flex items-center gap-3 border-t border-border py-3 first:border-t-0"
              >
                <GvAvatar name={i.row.full_name} size="sm" tone="info" />
                <span className="flex min-w-0 flex-1 flex-col">
                  <span className="font-semibold">{i.row.full_name}</span>
                  <span className="text-caption text-fg-muted">{i.reason}</span>
                </span>
                <Tag tone={t.tone}>{t.label}</Tag>
                <Link
                  to={`/gv/lop/${classId}/hoc-sinh/${i.row.student_id}`}
                  aria-label={`Hồ sơ ${i.row.full_name}`}
                  className="font-semibold text-brand-700 hover:underline"
                >
                  Hồ sơ
                </Link>
              </li>
            );
          })}
        </ul>
      )}
    </section>
  );
}
