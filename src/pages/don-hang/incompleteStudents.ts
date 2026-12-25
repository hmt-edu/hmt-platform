// Dòng đơn có em chưa đủ họ tên, năm sinh (R-TIEN-35): chia theo chỗ bổ sung được (mig 1105).
// Dòng gắn hồ sơ học sinh (đơn tái tục, em đã có hồ sơ) thì bổ sung ở hồ sơ học sinh; dòng chưa có hồ sơ thì ở danh sách em của cơ hội.
import type { OrderLine } from './orderTypes';

export type ProfileFix = { line_no: number; student_id: string; label: string; missing: string };

export function incompleteStudents(lines: OrderLine[]): {
  profile: ProfileFix[];
  opportunity: number[];
} {
  const profile: ProfileFix[] = [];
  const opportunity: number[] = [];
  for (const l of lines) {
    if (l.student_complete) continue;
    const missing = [l.student_name ? null : 'họ tên', l.student_birth_year ? null : 'năm sinh']
      .filter((x): x is string => x !== null)
      .join(' và ');
    if (l.student_id) {
      profile.push({
        line_no: l.line_no,
        student_id: l.student_id,
        label: l.student_name ?? l.student_code ?? 'Học sinh',
        missing,
      });
    } else opportunity.push(l.line_no);
  }
  return { profile, opportunity };
}
