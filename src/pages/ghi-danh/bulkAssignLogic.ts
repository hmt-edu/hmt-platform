// Lô-gic hộp «Xếp n em vào lớp» (Soi UX LOP-03 dòng 129, khung SOI2_LOP03_hop_co_em_loi, _xong): nhãn kết quả xem trước theo mã lỗi
// máy chủ (app.class_assign_precheck, mig 1063) và các em được xếp. Giao diện không tự kiểm luật: chỉ đọc kết quả máy chủ trả.
import { upcomingLabel } from './enrollLogic';
import type { AssignPrecheck } from './useEnrollmentData';

/** Nhãn ngắn của cột Kết quả: «Xếp được», «Trùng giờ», «Hết chỗ», «Ngày không hợp», còn lại «Không hợp lớp». */
export function precheckLabel(r: Pick<AssignPrecheck, 'ok' | 'code'>): string {
  if (r.ok) return 'Xếp được';
  if (r.code === 'HMT_XEP_LOP_TRUNG_GIO') return 'Trùng giờ';
  if (r.code === 'HMT_LOP_HET_CHO') return 'Hết chỗ';
  if (r.code?.startsWith('HMT_NGAY_VAO_LOP')) return 'Ngày không hợp';
  return 'Không hợp lớp';
}

/** Câu lý do hiện dưới nhãn: bỏ tiền tố «Xếp lớp: » của câu máy chủ (hộp đã nói là xếp lớp). */
export function precheckReason(r: Pick<AssignPrecheck, 'message'>): string {
  return (r.message ?? '').replace(/^Xếp lớp:\s*/, '');
}

/** Các ghi danh «Xếp được», theo thứ tự máy chủ trả (thứ tự chọn). */
export function assignableIds(results: AssignPrecheck[]): string[] {
  return results.filter((r) => r.ok).map((r) => r.enrollment_id);
}

/** Ô «Ngày vào lớp» (hộp Xếp thêm và xếp lớp theo nhóm): mỗi ngày một lựa chọn. Lớp có nhiều buổi cùng ngày thì gộp số buổi («buổi 3, 4»),
 * tránh hai lựa chọn trùng giá trị làm ô ngày dính chữ (Chat 10:54 24/12, sau #1857). */
export function assignDateOptions(
  dates: { date: string; session_no: number | null }[],
): { value: string; label: string }[] {
  const byDate = new Map<string, (number | null)[]>();
  for (const d of dates) byDate.set(d.date, [...(byDate.get(d.date) ?? []), d.session_no]);
  return [...byDate].map(([date, nos]) => {
    const known = nos.filter((n): n is number => n !== null);
    const rest = known.slice(1);
    return {
      value: date,
      label: upcomingLabel(date, known[0] ?? null) + (rest.length ? `, ${rest.join(', ')}` : ''),
    };
  });
}
