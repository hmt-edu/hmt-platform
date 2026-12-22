// Nút bị chặn theo trạng thái (HMT-13, UX-G02; lô C4 Soi UX 22/12): người dùng có quyền nhưng bản ghi chưa đủ điều kiện.
// Nút vẫn bấm được và bàn phím tới được (không dùng disabled hay aria-disabled vì cả hai làm nút không bấm được với công cụ
// hỗ trợ; không giấu lý do trong title); trông mờ để báo chưa làm được, đánh dấu data-blocked.
// Bấm thì hộp ④ (BlockingDialog) liệt kê từng lý do, lý do nào sửa được thì có nút đi tới chỗ sửa.
// Không có quyền thì nơi dùng không hiện nút (UX-G02), không dùng thành phần này.
import { useState, type ReactNode } from 'react';
import { buttonClass, type ButtonSize } from './buttonClass';
import { BlockingDialog, type BlockReason } from './Dialogs';
import { Icon, type IconName } from './icons';

export function BlockedButton({
  children,
  dialogTitle,
  reasons,
  size,
  icon,
  className,
}: {
  /** Chữ trên nút, giống hệt nút khi làm được. */
  children: ReactNode;
  /** Tiêu đề hộp, ví dụ «Chưa tạo được cơ hội». */
  dialogTitle: string;
  /** Mỗi lý do một dòng; có onGo thì hiện nút đi tới chỗ sửa. */
  reasons: BlockReason[];
  size?: ButtonSize | undefined;
  icon?: IconName | undefined;
  className?: string | undefined;
}) {
  const [open, setOpen] = useState(false);
  return (
    <>
      <button
        type="button"
        data-blocked="true"
        aria-haspopup="dialog"
        onClick={() => setOpen(true)}
        // Dáng mờ của nút khoá nhưng con trỏ là bàn tay: bấm được để xem lý do.
        className={buttonClass({ size, disabled: true, className }).replace(
          'cursor-not-allowed',
          'cursor-pointer',
        )}
      >
        {icon && <Icon name={icon} size={16} />}
        {children}
      </button>
      <BlockingDialog open={open} onOpenChange={setOpen} title={dialogTitle} reasons={reasons} />
    </>
  );
}
