// Làm mới sau khi «Ghi nhận liên hệ» lưu xong (hồ sơ Phụ huynh, Học sinh).
// Liên hệ có «Hẹn lần sau» tạo một lịch hẹn, nên ngoài dòng thời gian và ô «Lần liên hệ cuối» còn phải làm mới
// khối «Hoạt động sắp tới», Việc của tôi, Lịch hẹn (Tester 23/12, luồng 4: khối «Hoạt động sắp tới (0)» không hiện hẹn vừa tạo).
import { useQueryClient, type QueryKey } from '@tanstack/react-query';
import { useRefreshAppointmentData } from '../appointments/appointmentApi';
import { RECORD_SUMMARY_ROOT } from '../record360/useRecordSummary';

export function useAfterContactSaved(chatterKey: QueryKey) {
  const queryClient = useQueryClient();
  const refreshAppointments = useRefreshAppointmentData();
  // Chỉ gọi trong onSaved của hộp thoại, không làm phụ thuộc của hook khác: không cần giữ cùng một hàm giữa các lần vẽ.
  return async () => {
    await Promise.all([
      queryClient.invalidateQueries({ queryKey: chatterKey }),
      queryClient.invalidateQueries({ queryKey: [RECORD_SUMMARY_ROOT] }),
      refreshAppointments(),
    ]);
  };
}
