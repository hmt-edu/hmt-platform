// Thành phần riêng cổng Giáo viên (/gv): chip trạng thái có màu theo trạng thái, dựng theo artifact «Trải nghiệm luồng»
// (anh giao 09:23 14/12; Chat chốt 11:12 phương án thành phần GvXxx). Không đổi Tag chung của CRM, chỉ bọc Tag.
import { Tag, type TagTone } from './Data';

export function GvStatusChip({ tone, children }: { tone: TagTone; children: string }) {
  return (
    <Tag tone={tone} dot>
      {children}
    </Tag>
  );
}
