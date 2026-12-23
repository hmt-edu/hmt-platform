// GV2-08 CRM chi tiết buổi: chữ khối «Báo cáo lớp và phiếu từng em» và nút «Phiếu từng em x/y» (canvas GV2 v7, GHI_CHU mục 5).
// Số và hạn do máy chủ trả (app.session_record, migration 751); ở đây chỉ đặt chữ.
import { formatDate, formatTime } from '../../lib/format';
import type { SessionProgress } from './sessionTypes';

/** "01/12 05:15" như khung (ngày giờ Việt Nam, không năm). */
export function shortDateTime(value: string): string {
  return `${formatDate(value).slice(0, 5)} ${formatTime(value)}`; // allow-number: cắt chuỗi dd/mm/yyyy
}

/** Báo cáo lớp: «Đã xuất 30/11 22:10» hoặc «Chưa xuất»; chưa có tiến độ (Nháp, Huỷ, máy chủ cũ) thì null. */
export function classReportText(p: SessionProgress | null | undefined): string | null {
  if (!p || !('class_report_exported_at' in p)) return null;
  return p.class_report_exported_at
    ? `Đã xuất ${shortDateTime(p.class_report_exported_at)}`
    : 'Chưa xuất';
}

/** Phiếu từng em: «0/8 đã xuất» (trên số em có mặt). */
export function studentSlipsText(p: SessionProgress | null | undefined): string | null {
  if (!p || p.exported_done === undefined || p.exported_total === undefined) return null;
  return `${p.exported_done}/${p.exported_total} đã xuất`;
}

/** Dòng phụ của nút «Phiếu từng em» (khung GV2-08): «Báo cáo lớp: chưa xuất · hạn 01/12 09:15» hoặc «Báo cáo lớp: đã xuất 30/11 22:10». */
export function classReportNote(p: SessionProgress | null | undefined): string | null {
  if (!p || !('class_report_exported_at' in p)) return null;
  if (p.class_report_exported_at)
    return `Báo cáo lớp: đã xuất ${shortDateTime(p.class_report_exported_at)}`;
  return p.class_report_due_at
    ? `Báo cáo lớp: chưa xuất · hạn ${shortDateTime(p.class_report_due_at)}`
    : 'Báo cáo lớp: chưa xuất';
}

/** Soi UX Đào tạo dòng 156 (UX-C08): dòng phụ ngắn để ô hẹp không cắt hạn: «Hạn 24/12 08:00», «Đã xuất 30/11 22:10»,
 * «Chưa xuất»; câu đủ (classReportNote) hiện khi rê chuột. */
export function classReportShortNote(p: SessionProgress | null | undefined): string | null {
  if (!p || !('class_report_exported_at' in p)) return null;
  if (p.class_report_exported_at) return `Đã xuất ${shortDateTime(p.class_report_exported_at)}`;
  return p.class_report_due_at ? `Hạn ${shortDateTime(p.class_report_due_at)}` : 'Chưa xuất';
}

/** Quá hạn (GHI_CHU v9 mục 5: nút trung tính, chỉ đổi màu khi quá hạn): đã qua hạn xuất mà báo cáo lớp chưa xuất hoặc còn phiếu chưa xuất. */
export function slipsOverdue(p: SessionProgress | null | undefined, now: Date): boolean {
  if (!p?.class_report_due_at || new Date(p.class_report_due_at) >= now) return false;
  const slipsLeft = (p.exported_done ?? 0) < (p.exported_total ?? 0);
  return !p.class_report_exported_at || slipsLeft;
}

/** Nhãn nút liên kết: «Phiếu từng em 0/8». */
export function studentSlipsLabel(p: SessionProgress | null | undefined): string | null {
  if (!p || p.exported_done === undefined || p.exported_total === undefined) return null;
  return `Phiếu từng em ${p.exported_done}/${p.exported_total}`;
}
