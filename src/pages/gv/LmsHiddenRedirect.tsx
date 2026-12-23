// Bài LMS tạm ẩn (Chat 13/12, canvas GV11 chỉ có 5 tab): mọi đường dưới /gv/lop/:id/bai-giao về Chi tiết lớp. Mã màn LMS giữ nguyên.
import { Navigate, useParams } from 'react-router';

export function LmsHiddenRedirect() {
  const { classId = '' } = useParams();
  return <Navigate to={`/gv/lop/${classId}`} replace />;
}
