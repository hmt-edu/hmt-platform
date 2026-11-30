// BUOI-02 › «Nhận xét buổi»: người ở cổng CRM xem nhận xét của buổi, chỉ đọc, xuất được phiếu (BA Cổng GV 29/11 mục 11).
// Dựng tạm trên màn chấm của cổng giáo viên (GV-07) ở chế độ chỉ đọc; chờ khung riêng. Quyền do máy chủ kiểm (Điểm danh · Xem).
import { useParams } from 'react-router';
import { useCrumbTail } from '../../layout/CrumbTail';
import { ReviewScreen } from '../gv/ReviewGradingPage';

export function SessionReviewPage() {
  const { id } = useParams();
  useCrumbTail('Nhận xét buổi');
  return <ReviewScreen sessionId={id} readOnly />;
}
