// Nhóm con chọn tay khi lead đổi giai đoạn (R-CRM-41). Danh sách lấy từ danh mục LEAD_SUBSTAGE, không viết cứng.
// C4D do hệ thống gắn khi tạo cơ hội nên không bao giờ nằm trong lựa chọn của người dùng (R-CRM-09).
import type { LeadCatalogs } from './useCatalogs';

export const SYSTEM_SUBSTAGE = 'C4D';

/** Giai đoạn đầu «Data mới» (R-CRM-39). */
export const FIRST_STAGE = 'C1';

/** Câu báo khi chặn lead có cơ hội về C1 (cùng ý câu lỗi HMT_LEAD_CO_CO_HOI_VE_C1 của máy chủ, mig 945). */
export const BACK_TO_FIRST_BLOCKED = 'Lead đã có cơ hội nên không chuyển về «Data mới» được.';

/** Lead đã có cơ hội đang dùng thì không đổi tay về C1 (Q-123, mig 945). Máy chủ chặn lại; đây chỉ để không gọi thừa. */
export function blocksBackToFirst(from: string, to: string, hasOpportunity: boolean): boolean {
  return hasOpportunity && to === FIRST_STAGE && from !== FIRST_STAGE;
}

/**
 * Thanh giai đoạn lead: đổi qua lại được. Không co vừa khung (anh Trường 09:27 29/12, Chat 09:29): mỗi bước đủ «mã + tên»,
 * thiếu chỗ thì trượt ngang trong thanh, đủ chỗ thì chia đều (StageBar).
 */
export const LEAD_STAGE_BAR = { forwardOnly: false } as const;

type Children = Pick<LeadCatalogs, 'childrenOf'>;

/** Nhóm con người dùng chọn được của một giai đoạn (rỗng = giai đoạn không có nhóm con, như C1). */
export function selectableSubstages(
  catalogs: Children,
  stage: string,
): { value: string; label: string }[] {
  return catalogs
    .childrenOf('LEAD_SUBSTAGE', 'LEAD_STAGE', stage)
    .filter((o) => o.value !== SYSTEM_SUBSTAGE);
}

/**
 * Hoàn tác về (giai đoạn, nhóm con) cũ có làm được không: C4D hệ thống gắn thì không; giai đoạn có nhóm con mà bản ghi cũ
 * chưa có nhóm con (dữ liệu trước luật R-CRM-41) thì hàm DB sẽ chặn nên không mời Hoàn tác.
 */
export function canRestore(catalogs: Children, stage: string, substage: string | null): boolean {
  if (substage === SYSTEM_SUBSTAGE) return false;
  return substage !== null || selectableSubstages(catalogs, stage).length === 0;
}
