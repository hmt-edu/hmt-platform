// Ngữ cảnh trung tâm chuông CRM (Q-197): âm lượng, tắt tiếng, Nghe thử, dải «Bật tiếng». Tách khỏi NotificationCenter.tsx (fast refresh).
import { createContext, useContext } from 'react';

/** Màn danh sách thông báo của CRM, lọc Chưa đọc (Chat 13:41: bấm ô nổi gộp mở danh sách lọc Chưa đọc). */
export const CRM_NOTIFICATIONS_UNREAD = '/crm/thong-bao?chua-doc=1';

export interface NotificationCenterValue {
  volume: number;
  muteUntil: Date | null;
  savePref: (volume: number, muteUntil: Date | null) => Promise<void>;
  preview: (volume: number) => Promise<void>;
  /** Trình duyệt đã chặn một lần kêu: hiện dải «Bật tiếng». */
  blocked: boolean;
  enableSound: () => void;
}

export const NotificationCenterCtx = createContext<NotificationCenterValue | null>(null);

/** Chuông đọc âm lượng, tắt tiếng; ngoài CRM (cổng Giáo viên) không có trung tâm thì trả null. */
export function useNotificationCenter(): NotificationCenterValue | null {
  return useContext(NotificationCenterCtx);
}
