// Thẻ lớp của Kanban LOP-01 (khuôn K04): tên hiển thị, mã, giáo viên, cơ sở, sĩ số, nhóm, vận hành.
import { Link } from 'react-router';
import { Code } from '../../ui/Data';
import { classPath } from './classConfig';
import { classDisplayName, classTeacherText } from './classLabels';
import { OPERATING_LABEL, type ClassRow } from './classTypes';

export function ClassCard({ row }: { row: ClassRow }) {
  return (
    <div className="flex flex-col gap-1">
      {/* Soi UX LOP-01 dòng 16 (khung SOI2_LOP01_kanban): tên hiển thị chung ở trên, mã lớp ở dưới. */}
      <Link to={classPath(row.id)} className="font-semibold text-link hover:underline">
        {classDisplayName(row)}
      </Link>
      <Code>{row.code}</Code>
      <span className="text-caption text-fg-muted">
        {[
          classTeacherText(row.teacher_names, row.planned_teacher_name, ''),
          row.branch_code,
          row.max_students > 0 ? `${row.enrolled}/${row.max_students}` : `${row.enrolled} học sinh`,
          row.group_name && `nhóm ${row.group_name}`,
          row.operating_status && OPERATING_LABEL[row.operating_status],
        ]
          .filter(Boolean)
          .join(' · ')}
      </span>
    </div>
  );
}
