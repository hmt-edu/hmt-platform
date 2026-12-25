// Đường mở thông báo theo quyền của người dùng (Chat 17:56, mig 1114): thiếu Ghi danh · Xem thì không mở hồ sơ ghi danh.
import { useCallback } from 'react';
import { useAccessOrNull } from '../nav/AccessContext';
import { notificationPathFor, type NotificationRow } from './notificationLogic';

export function useNotificationPath(): (
  n: Pick<NotificationRow, 'kind' | 'entity_type' | 'entity_id' | 'ref_kind'>,
) => string | null {
  const access = useAccessOrNull();
  return useCallback(
    (n) => notificationPathFor(n, (module) => access?.can(module, 'XEM') ?? false),
    [access],
  );
}
