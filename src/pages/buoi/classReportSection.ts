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

/** Nhãn nút liên kết: «Phiếu từng em 0/8». */
export function studentSlipsLabel(p: SessionProgress | null | undefined): string | null {
  if (!p || p.exported_done === undefined || p.exported_total === undefined) return null;
  return `Phiếu từng em ${p.exported_done}/${p.exported_total}`;
}
