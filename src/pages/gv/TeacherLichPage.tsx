// Lịch dạy (BA Cổng Giáo viên mục 4, 6): lịch của tôi, hoặc bộ lọc «Việc còn nợ» (thay mục menu «Cần làm»).
import { useSearchParams } from 'react-router';
import { DEBT_FILTER } from '../../nav/teacherNav';
import { TeacherSchedulePage } from './TeacherSchedulePage';
import { TeacherTodoPage } from './TeacherTodoPage';

export function TeacherLichPage() {
  const [params] = useSearchParams();
  return params.get('loc') === DEBT_FILTER ? <TeacherTodoPage /> : <TeacherSchedulePage />;
}
