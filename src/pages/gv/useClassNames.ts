// Trang chủ GV2-04 (A1): tên lớp ngắn cho các dòng buổi, cùng nguồn với Danh sách lớp (app.teacher_my_classes, chỉ lớp của mình, R-GV-08).
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import type { MyClassesResult } from './classesLogic';

const CLASS_LIMIT = 100; // allow-number: trần số dòng một lần gọi của máy chủ; một giáo viên không dạy tới số lớp này

/** Danh sách lớp của tôi (kể cả lớp đã kết thúc, để buổi cũ trong «Việc cần làm» cũng có tên). Lỗi thì trả rỗng: tên cũ vẫn đọc được. */
export function useMyClassList() {
  const supabase = useDb();
  return useQuery({
    queryKey: ['gv-home-classes'],
    retry: false,
    queryFn: () =>
      rpc<MyClassesResult>(supabase, 'teacher_my_classes', {
        p_include_ended: true,
        p_limit: CLASS_LIMIT,
      }),
  }).data?.rows;
}
