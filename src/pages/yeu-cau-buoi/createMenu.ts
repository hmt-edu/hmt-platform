// YC-01 «Tạo yêu cầu» (canvas Soi UX 2: SOI2_YC01_menu_mo, SOI2_YC01_tu_buoi_hoc): một nút mở menu ba loại yêu cầu, cùng thứ tự với
// khung (Học bù, Củng cố, Bổ trợ). Dùng ở danh sách Yêu cầu buổi và danh sách Buổi học. Có lớp (màn Buổi học lọc theo lớp) thì mở thẳng
// biểu mẫu của lớp đó; không có thì biểu mẫu cho chọn lớp.
import type { MenuItem } from '../../ui/Overlays';

export const CREATE_REQUEST_LABEL = 'Tạo yêu cầu';

export function requestCreateItems(open: (to: string) => void, classId?: string): MenuItem[] {
  const lop = classId ? `?lop=${classId}` : '';
  return [
    { kind: 'action', label: 'Học bù', onSelect: () => open(`/crm/yeu-cau-buoi/tao-hoc-bu${lop}`) },
    {
      kind: 'action',
      label: 'Củng cố',
      onSelect: () => open(`/crm/yeu-cau-buoi/tao-cung-co${lop}`),
    },
    { kind: 'action', label: 'Bổ trợ', onSelect: () => open(`/crm/yeu-cau-buoi/tao-bo-tro${lop}`) },
  ];
}
