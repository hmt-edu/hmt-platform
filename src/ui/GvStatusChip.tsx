// Thành phần riêng cổng Giáo viên (/gv): chip trạng thái có màu theo trạng thái, dựng theo artifact «Trải nghiệm luồng»
// (anh giao 09:23 14/12; Chat chốt 11:12 phương án thành phần GvXxx). Không đổi Tag chung của CRM, chỉ bọc Tag.
// `pill`: chip trong danh sách học sinh (artifact S03): viên thuốc bo tròn, không chấm đầu (Chat 23:30 15/12).
import { Tag, type TagTone } from './Data';

export function GvStatusChip({
  tone,
  pill = false,
  children,
}: {
  tone: TagTone;
  pill?: boolean;
  children: string;
}) {
  return (
    <Tag tone={tone} dot={!pill} pill={pill}>
      {children}
    </Tag>
  );
}
