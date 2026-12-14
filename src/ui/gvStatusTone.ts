// Màu chip trạng thái cổng Giáo viên (artifact «Trải nghiệm luồng», anh giao 09:23 14/12).
import type { TagTone } from './Data';

/**
 * Màu theo trạng thái ticket (artifact GV14a): đang xử lý cam, chờ thông tin xanh dương, đã xử lý chờ xác nhận xanh lá, đã đóng xám.
 * Mã lạ (danh mục thêm sau) thì xám.
 */
export function ticketStatusTone(code: string): TagTone {
  switch (code) {
    case 'MOI':
    case 'DA_GIAO':
    case 'DANG_XU_LY':
      return 'brand';
    case 'CHO_THONG_TIN':
      return 'info';
    case 'DA_XU_LY':
      return 'success';
    default:
      return 'neutral';
  }
}
