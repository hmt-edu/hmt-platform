// Khối «Học sinh» trên trang Phiếu Test đọc đúng em của phiếu trong cơ hội (một cơ hội có thể có nhiều em), không chép sang phiếu.
import type { ProspectStudent } from '../../features/prospect/prospectLogic';

export type StudentFacts = Pick<
  ProspectStudent,
  'birth_date' | 'birth_year' | 'school' | 'self_rating' | 'goal' | 'grade'
>;

type OppFacts = {
  students?: ProspectStudent[] | null;
  student_id: string | null;
  student_birth_date: string | null;
  student_birth_year: number | null;
  school: string | null;
  self_rating: string | null;
  goal: string | null;
};

/** Em có đúng mã hồ sơ của phiếu; không có trong danh sách em thì lấy các ô của cơ hội khi cơ hội gắn đúng em đó; không thì null. */
export function studentOfTest(opp: OppFacts, studentId: string): StudentFacts | null {
  const found = (opp.students ?? []).find((s) => s.student_id === studentId);
  if (found) return found;
  if (opp.student_id !== studentId) return null;
  return {
    birth_date: opp.student_birth_date,
    birth_year: opp.student_birth_year,
    school: opp.school,
    self_rating: opp.self_rating,
    goal: opp.goal,
  };
}
