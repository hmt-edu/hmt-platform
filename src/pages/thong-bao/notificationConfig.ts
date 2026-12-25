// Cấu hình › Thông báo (Q-197, anh OK 13:11 25/12; khung CH_thong_bao, CH_thong_bao_sua đã duyệt 13:41): dữ liệu và hàm thuần.
// Máy chủ: app.notification_kind_configs() (đọc), app.save_notification_kind_config(...) (Quản trị sửa, mig 1106).
// Luật (Chat 13:41): «Bắt buộc» = vẫn kêu khi nhân viên đang tắt tiếng; «Vai nhận» chỉ sửa ở loại gửi theo vai (máy chủ báo
// roles_editable); loại gửi đích danh hiện chữ cố định (recipient_rule_name). Không viết cứng danh sách loại, vai, tiếng.
import { useQuery, useQueryClient } from '@tanstack/react-query';
import type { SupabaseClient } from '@supabase/supabase-js';
import { rpc, toHmtError, useDb } from '../../lib/db';

/** Cổng của vai nhân sự (app.role.portals): vai nhận thông báo chuông chọn trong các vai này. */
const STAFF_PORTALS = ['crm', 'gv'];

export type NotificationKindConfig = {
  kind: string;
  name: string;
  is_enabled: boolean;
  recipient_rule: string;
  /** Tên tiếng Việt của luật nhận (loại gửi đích danh hiện chữ này thay cho danh sách vai). */
  recipient_rule_name: string | null;
  recipient_roles: string[];
  recipient_role_names: string[];
  /** Loại gửi theo vai: sửa được «Vai nhận» (Cơ hội mới khi chưa giao, Ticket mới, PH không đồng ý). */
  roles_editable: boolean;
  play_sound: boolean;
  sound_code: string;
  sound_name: string;
  is_mandatory: boolean;
  updated_at: string;
  updated_by_name: string | null;
};

export type Option = { value: string; label: string };

/** Giá trị đang sửa trong hộp Sửa loại thông báo. */
export type KindDraft = {
  is_enabled: boolean;
  recipient_roles: string[];
  play_sound: boolean;
  sound_code: string;
  /** Vẫn kêu khi nhân viên đang tắt tiếng (Chat 14:42: Quản trị sửa được). Bật thì loại phải đang bật. */
  is_mandatory: boolean;
};

export const CONFIG_KEY = ['notification-kind-configs'] as const;

export function useNotificationKindConfigs() {
  const supabase = useDb();
  return useQuery({
    queryKey: CONFIG_KEY,
    queryFn: () => rpc<NotificationKindConfig[]>(supabase, 'notification_kind_configs'),
  });
}

/** Tiếng chuông (danh mục NOTIFICATION_SOUND) và vai đang dùng: lựa chọn của hộp Sửa. Một lần gọi mỗi bảng, giữ lâu. */
export function useNotificationOptions() {
  const supabase = useDb();
  return useQuery({
    queryKey: ['notification-config-options'],
    staleTime: Infinity,
    queryFn: async () => {
      const [sounds, roles] = await Promise.all([
        supabase
          .schema('app')
          .from('catalog_item')
          .select('code, name')
          .eq('catalog_code', 'NOTIFICATION_SOUND')
          .eq('is_active', true)
          .order('sort_order'),
        // Code E 17:21: chỉ vai nhân sự (cổng CRM, Giáo viên); Học sinh, Phụ huynh không nhận thông báo chuông.
        supabase
          .schema('app')
          .from('role')
          .select('code, name')
          .overlaps('portals', STAFF_PORTALS)
          .order('sort_order'),
      ]);
      if (sounds.error) throw toHmtError(sounds.error);
      if (roles.error) throw toHmtError(roles.error);
      const toOptions = (rows: { code: string; name: string }[] | null): Option[] =>
        (rows ?? []).map((r) => ({ value: r.code, label: r.name }));
      return { sounds: toOptions(sounds.data), roles: toOptions(roles.data) };
    },
  });
}

export function useRefreshNotificationConfigs() {
  const client = useQueryClient();
  return () => client.invalidateQueries({ queryKey: CONFIG_KEY });
}

export function saveKindConfig(supabase: SupabaseClient, kind: string, draft: KindDraft) {
  return rpc<NotificationKindConfig>(supabase, 'save_notification_kind_config', {
    p_kind: kind,
    p_is_enabled: draft.is_enabled,
    p_recipient_roles: draft.recipient_roles,
    p_play_sound: draft.play_sound,
    p_sound_code: draft.sound_code,
    p_is_mandatory: draft.is_mandatory,
  });
}

export function draftOf(c: NotificationKindConfig): KindDraft {
  return {
    is_enabled: c.is_enabled,
    recipient_roles: [...c.recipient_roles],
    play_sound: c.play_sound,
    sound_code: c.sound_code,
    is_mandatory: c.is_mandatory,
  };
}

const sameSet = (a: string[], b: string[]) =>
  a.length === b.length && a.every((x) => b.includes(x));

/** Đã đổi gì chưa (chưa đổi thì nút Lưu mờ). Loại không sửa được vai thì không so vai. */
export function draftChanged(c: NotificationKindConfig, d: KindDraft): boolean {
  return (
    c.is_enabled !== d.is_enabled ||
    c.play_sound !== d.play_sound ||
    c.sound_code !== d.sound_code ||
    c.is_mandatory !== d.is_mandatory ||
    (c.roles_editable && !sameSet(c.recipient_roles, d.recipient_roles))
  );
}

/** Lỗi chặn Lưu, câu hiện thẳng; null khi lưu được. */
export function draftError(c: NotificationKindConfig, d: KindDraft): string | null {
  if (d.is_mandatory && !d.is_enabled) return 'Loại bắt buộc không tắt được.';
  if (c.roles_editable && d.is_enabled && d.recipient_roles.length === 0)
    return 'Chọn ít nhất một vai nhận.';
  return null;
}

/** Chữ ở cột «Vai nhận»: tên vai (loại gửi theo vai) hoặc luật nhận cố định (loại gửi đích danh). */
export function recipientLabels(c: NotificationKindConfig): string[] {
  if (c.roles_editable) return c.recipient_role_names;
  return c.recipient_rule_name ? [c.recipient_rule_name] : c.recipient_role_names;
}
