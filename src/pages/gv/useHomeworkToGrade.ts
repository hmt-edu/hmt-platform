// Gọi dữ liệu «Bài tập cần chấm» (mig 887): một lần gọi hàm DB, phân trang ở máy chủ.
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';

export type HomeworkToGradeRow = {
  class_id: string;
  class_code: string;
  subject_name: string | null;
  session_id: string;
  session_no: number;
  session_date: string;
  given_session_no: number;
  given_session_date: string;
  to_grade: number;
  total: number;
  graded: number;
};

export type HomeworkToGrade = { total: number; pending_total: number; rows: HomeworkToGradeRow[] };

export function useHomeworkToGrade(limit: number | null, offset: number) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['gv-homework-to-grade', limit, offset],
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<HomeworkToGrade>(supabase, 'teacher_my_homework_to_grade', {
        p_limit: limit,
        p_offset: offset,
      }),
  });
}

/** Gom các dòng theo lớp (giữ thứ tự máy chủ đã xếp: mã lớp, buổi mới nhất trước). */
export function groupByClass(rows: HomeworkToGradeRow[]) {
  const groups: {
    classId: string;
    code: string;
    subject: string | null;
    rows: HomeworkToGradeRow[];
  }[] = [];
  for (const row of rows) {
    const last = groups[groups.length - 1];
    if (last && last.classId === row.class_id) last.rows.push(row);
    else
      groups.push({
        classId: row.class_id,
        code: row.class_code,
        subject: row.subject_name,
        rows: [row],
      });
  }
  return groups;
}
