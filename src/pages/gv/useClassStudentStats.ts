// Số liệu từng em và cả lớp của Chi tiết lớp: hai tab «Học sinh» và «BTVN» dùng chung một lần gọi (cùng khoá cache).
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import type { ClassStudentStats } from './classStudentsLogic';

export function useClassStudentStats(classId: string) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['gv-class-students', classId],
    queryFn: () =>
      rpc<ClassStudentStats>(supabase, 'teacher_class_student_stats', { p_class_id: classId }),
    refetchOnWindowFocus: true,
  });
}
