// Nút liên kết «Nhận xét buổi (x/y)» ở BUOI-02: x = số em có mặt đã đủ tiêu chí, y = số em có mặt (cùng cách đếm với màn chấm GV-07).
// Buổi Kiểm tra chấm bằng điểm nên không có nút này.
import type { SmartItem } from '../../record/Detail';
import { classProgress, EMPTY_DRAFT, type ReviewSheet } from '../gv/review';

export function reviewSmartItem(sheet: ReviewSheet | undefined, onOpen: () => void): SmartItem[] {
  if (!sheet || sheet.session.review_form === 'DIEM') return [];
  const { done, total } = classProgress(EMPTY_DRAFT, sheet.students, sheet.criteria);
  return [
    {
      key: 'nhan-xet',
      label: `Nhận xét buổi (${done}/${total})`,
      icon: 'file',
      count: done,
      // GV2-08_crm_chi_tiet_buoi: dòng phụ nói rõ nút mở màn của giáo viên ở chế độ chỉ đọc.
      note: 'Mở màn Buổi dạy chỉ đọc',
      onOpen,
    },
  ];
}
