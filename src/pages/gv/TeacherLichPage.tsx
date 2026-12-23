// Lịch dạy: lịch của tôi, hoặc danh sách phiếu kiểm tra đầu vào chờ chấm (?loc=phieu-test). «Việc còn nợ» là kiểu Danh sách
// lọc sẵn của chính Lịch dạy (canvas S02b, KHO 5.12); đường cũ ?loc=viec-con-no chuyển sang đó.
import { Navigate, useSearchParams } from 'react-router';
import { DEBT_FILTER, DEBT_PATH, TESTS_FILTER } from '../../nav/teacherNav';
import { TeacherSchedulePage } from './TeacherSchedulePage';
import { TeacherTodoPage } from './TeacherTodoPage';

export function TeacherLichPage() {
  const [params] = useSearchParams();
  const loc = params.get('loc');
  if (loc === DEBT_FILTER) return <Navigate to={DEBT_PATH} replace />;
  if (loc === TESTS_FILTER) return <TeacherTodoPage testsOnly />;
  // Góc nhìn trên địa chỉ chỉ đọc lúc mở màn: đổi thì dựng lại màn (bấm «Việc còn nợ» ngay trên Lịch dạy).
  return <TeacherSchedulePage key={params.get('goc') ?? ''} />;
}
