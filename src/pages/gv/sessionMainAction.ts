// B4 (anh duyệt 02/12): màn Buổi dạy chỉ có MỘT nút cam chính tại một thời điểm. Thứ tự ưu tiên: đang có thay đổi chưa lưu → Lưu;
// cần báo vận hành → «Báo vận hành»; bước chấm máy trạng thái đánh dấu chính → nút đó; buổi Done → xuất báo cáo lớp.
export type SessionMainAction = 'save' | 'ops' | 'next' | 'export' | null;

export function sessionMainAction(s: {
  unsaved: boolean;
  opsReport: boolean;
  nextIsPrimary: boolean;
  canExport: boolean;
}): SessionMainAction {
  if (s.unsaved) return 'save';
  if (s.opsReport) return 'ops';
  if (s.nextIsPrimary) return 'next';
  return s.canExport ? 'export' : null;
}
