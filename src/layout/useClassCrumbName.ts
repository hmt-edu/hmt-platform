// Tên lớp cho đường dẫn trên thanh trên ở các trang con của một lớp (/gv/lop/:id/...). Dùng chung khoá 'gv-class'
// với các trang lớp nên trang đã tải lớp thì không gọi thêm.
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../lib/db';
import type { ClassOverview } from '../pages/gv/classOverviewLogic';
import { classTitle } from '../pages/gv/classesLogic';

export function useClassCrumbName(pathname: string): string | null {
  const supabase = useDb();
  const classId = /^\/gv\/lop\/([^/]+)\/./.exec(pathname)?.[1];
  const query = useQuery({
    queryKey: ['gv-class', classId],
    enabled: classId !== undefined,
    queryFn: () => rpc<ClassOverview>(supabase, 'teacher_class_overview', { p_class_id: classId }),
  });
  if (!classId || !query.data) return null;
  return classTitle(query.data.class) || query.data.class.code;
}
