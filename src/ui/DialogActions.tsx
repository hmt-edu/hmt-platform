// Chân hộp thoại dùng chung cho Dialog, Drawer và hộp hỏi (khuôn K4, K4e). Nơi dùng truyền nút theo thứ tự nút phụ trước, nút
// chính sau cùng: máy tính một hàng căn phải (nút chính ngoài cùng phải); điện thoại đủ chỗ thì một hàng, không đủ thì xếp dọc,
// nút đầy ngang, nút chính trên cùng. Từ ba nút (nút hoặc liên kết) trên điện thoại luôn xếp dọc. Chữ kèm (tổng tiền, ghi chú) đứng trên các nút.
import type { ReactNode } from 'react';
import { cn } from './cn';

export function DialogActions({
  children,
  sheet,
  plain = false,
}: {
  children: ReactNode;
  /** Đang là tấm trượt của điện thoại (dưới 640px). */
  sheet: boolean;
  /** Không kẻ ngang phía trên (hộp gọn cổng Giáo viên). */
  plain?: boolean | undefined;
}) {
  return (
    <div
      className={cn(
        'flex gap-2 px-4',
        plain ? 'pt-1 pb-4' : 'border-t border-border py-3',
        sheet
          ? 'flex-wrap-reverse *:grow has-[>:is(button,a):nth-last-child(3)]:flex-col-reverse has-[>:is(button,a):nth-last-child(3)]:flex-nowrap has-[>:is(button,a):nth-last-child(3)]:*:w-full [&>span]:order-last [&>span]:basis-full'
          : 'justify-end',
      )}
    >
      {children}
    </div>
  );
}
