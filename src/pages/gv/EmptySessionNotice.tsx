// Buổi đã chốt mà không còn em nào để dạy (lớp chưa ghi danh, hoặc mọi em bị loại lúc chốt: hết giờ, bảo lưu…; R-GIO-03).
// Anh Trường chốt 09:47 15/12: không cho hoàn tất buổi 0 em, Vận hành huỷ buổi ở CRM rồi xếp học lại. Chat 09:48, 10:26: mọi màn
// bước của buổi (Điểm danh S05, Nhận xét S07, Chấm kiểm tra S08, Chấm BTVN S09) nói rõ cùng MỘT khuôn StateView «empty» và khoá
// nút đi tiếp, thay vì hiện bảng trống. Số em và lý do lấy từ app.teacher_attendance_sheet ('excluded'), cùng khoá bộ đệm màn Điểm danh.
import { StateView } from '../../ui/Feedback';
import type { EmptySheetNotice } from './attendanceLogic';

/** Khuôn chung: có chuyện gì (tiêu đề) · vì sao (số em theo lý do) · giờ làm gì (Vận hành xử lý). */
export function EmptySessionNotice({ notice }: { notice: EmptySheetNotice }) {
  return (
    <StateView kind="empty" title={notice.title} headingLevel={2}>
      {notice.lines.map((line) => (
        <span key={line} className="block">
          {line}
        </span>
      ))}
    </StateView>
  );
}
