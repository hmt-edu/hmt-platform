import { createContext, useContext } from 'react';

export type ToastTone = 'success' | 'info' | 'warning' | 'danger';
export type ToastInput = {
  tone?: ToastTone;
  title: string;
  /**
   * Nhóm của toast (ví dụ form đang sửa): toast mới cùng nhóm thay các toast cũ của nhóm đó, nên lưu được rồi
   * thì toast lỗi «Chưa lưu được…» tự gỡ (Soi UX 22/12, TS-L2 dòng 19).
   */
  scope?: string | undefined;
  /** Không tự tắt, người dùng bấm Đóng (kết quả có việc cần đọc, ví dụ buổi bị bỏ qua khi Done hàng loạt). Toast lỗi luôn như vậy. */
  sticky?: boolean;
  /** Thao tác kèm theo (Hoàn tác, Thử lại). */
  action?: { label: string; onClick: () => void };
};

export const ToastContext = createContext<((toast: ToastInput) => void) | null>(null);

/** Hiện thông báo ngắn sau một thao tác: const toast = useToast(); toast({ title: 'Đã lưu' }). */
export function useToast(): (toast: ToastInput) => void {
  const show = useContext(ToastContext);
  if (!show) throw new Error('useToast phải nằm trong ToastProvider.');
  return show;
}
