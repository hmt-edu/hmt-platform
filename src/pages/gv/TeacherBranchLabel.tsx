// «Cơ sở» cạnh chuông (canvas «Cổng Giáo viên», anh chốt Q1 11/12). Chỉ cơ sở của lớp được phân công (R-GV-13); mới là nhãn,
// phần chọn để lọc làm sau.
import { Icon } from '../../ui/icons';
import { useMyClassList } from './useClassNames';

export function TeacherBranchLabel() {
  const rows = useMyClassList();
  const names = [...new Set((rows ?? []).flatMap((r) => (r.branch_name ? [r.branch_name] : [])))];
  if (names.length === 0) return null;
  return (
    <p className="flex items-center gap-1 text-body text-fg-label max-lg:hidden">
      <Icon name="location" size={16} />
      {names.sort((a, b) => a.localeCompare(b, 'vi')).join(', ')}
    </p>
  );
}
