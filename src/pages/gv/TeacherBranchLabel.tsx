// «Cơ sở» cạnh chuông (canvas «Cổng Giáo viên», anh chốt Q1 11/12). Chỉ cơ sở của lớp được phân công (R-GV-13); mới là nhãn,
// phần chọn để lọc làm sau. Chưa có lớp nào thì hiện cơ sở trong hồ sơ đăng nhập.
import { useAuth } from '../../lib/auth/authContext';
import { useAccess } from '../../nav/AccessContext';
import { Icon } from '../../ui/icons';
import { useMyClassList } from './useClassNames';

export function TeacherBranchLabel() {
  const rows = useMyClassList();
  const { claims } = useAuth();
  const access = useAccess();
  const fromClasses = [
    ...new Set((rows ?? []).flatMap((r) => (r.branch_name ? [r.branch_name] : []))),
  ].sort((a, b) => a.localeCompare(b, 'vi'));
  const own = access.branchName(claims?.branchCode ?? null);
  const text = fromClasses.length > 0 ? fromClasses.join(', ') : own;
  if (!text) return null;
  return (
    <p className="flex items-center gap-1 text-body text-fg-label max-lg:hidden">
      <Icon name="location" size={16} />
      {text}
      <Icon name="chevronDown" size={16} />
    </p>
  );
}
