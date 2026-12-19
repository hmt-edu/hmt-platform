// Việc 7.3 (18/12): hộp Giao chọn thêm Stage, Sub-stage (không bắt buộc). Hàm thuần dựng lựa chọn cho hộp; hàm DB app.assign_with_stage
// gọi đúng hàm chuyển giai đoạn nên kiểm lại mọi luật (R-CRM-02, 03, 09, 12 đến 17, 41). Ở đây chỉ để không mời chọn thứ chắc chắn bị chặn.
import {
  lockedStageReason,
  substageChoicesForMove,
  substageRule,
} from '../../pages/co-hoi/oppStage';
import { codeAndName } from '../../pages/lead/leadFormat';
import { selectableSubstages } from '../../pages/lead/leadStage';
import type { LeadCatalogs } from '../../pages/lead/useCatalogs';

export type AssignEntity = 'LEAD' | 'OPPORTUNITY';
type Catalogs = Pick<LeadCatalogs, 'options' | 'childrenOf'>;
type Option = { value: string; label: string };

/** Giai đoạn đích cơ hội phải xác nhận không hoàn tác (R-CRM-16). */
const OPP_CONFIRM_STAGE = 'L8';

/** Giai đoạn chọn được: cơ hội bỏ L6 (hệ thống chuyển, R-CRM-13); lead đủ danh mục. */
export function assignStageOptions(entity: AssignEntity, catalogs: Catalogs): Option[] {
  const catalog = entity === 'LEAD' ? 'LEAD_STAGE' : 'OPP_STAGE';
  return catalogs
    .options(catalog)
    .filter((o) => entity === 'LEAD' || lockedStageReason(o.value) === null)
    .map((o) => ({ value: o.value, label: codeAndName(o.value, o.label) }));
}

/**
 * Nhóm con chọn được khi giao kèm một giai đoạn: lead bỏ C4D (R-CRM-09); cơ hội bỏ nhóm con hệ thống gắn (L5, L8 không chọn; L6A, L6B
 * không chọn tay, R-CRM-13, 15, 16).
 */
export function assignSubstageOptions(
  entity: AssignEntity,
  catalogs: Catalogs,
  stage: string,
): Option[] {
  if (stage === '') return [];
  const raw =
    entity === 'LEAD'
      ? selectableSubstages(catalogs, stage)
      : catalogs.childrenOf('OPP_SUBSTAGE', 'OPP_STAGE', stage);
  if (entity === 'LEAD') return raw.map((o) => ({ ...o, label: codeAndName(o.value, o.label) }));
  const allowed = substageChoicesForMove(
    stage,
    substageRule(
      stage,
      null,
      raw.map((o) => o.value),
    ).allowed,
  );
  return raw
    .filter((o) => allowed.includes(o.value))
    .map((o) => ({ ...o, label: codeAndName(o.value, o.label) }));
}

/** Lead: giai đoạn có nhóm con chọn tay thì bắt chọn nhóm con (R-CRM-41). Cơ hội: không bắt. */
export function substageRequired(entity: AssignEntity, substages: Option[]): boolean {
  return entity === 'LEAD' && substages.length > 0;
}

/** Chọn giai đoạn này thì phải tích xác nhận không hoàn tác (cơ hội sang L8, R-CRM-16). */
export function needsIrreversibleConfirm(entity: AssignEntity, stage: string): boolean {
  return entity === 'OPPORTUNITY' && stage === OPP_CONFIRM_STAGE;
}

export type AssignResult = { assigned: number; skipped: { code: string | null; reason: string }[] };

/** Số lý do bỏ qua liệt kê trong thông báo (còn lại gộp «và n bản khác»). */
const LISTED_SKIPPED = 3; // allow-number: số dòng liệt kê trên giao diện, không phải số nghiệp vụ

/** Các dòng bỏ qua của một thao tác hàng loạt: «CO1: lý do; CO2: lý do; và 2 cơ hội khác» (Giao việc, Tái khai thác dùng chung). */
export function skippedText(noun: string, skipped: AssignResult['skipped']): string {
  const lines = skipped
    .slice(0, LISTED_SKIPPED)
    .map((s) => `${s.code ?? `${noun} không xem được`}: ${s.reason.replace(/\.$/, '')}`);
  const rest = skipped.length - LISTED_SKIPPED;
  return `${lines.join('; ')}${rest > 0 ? `; và ${rest} ${noun} khác` : ''}`;
}

/** «Đã giao 3 cơ hội cho A.» hoặc «2 cơ hội đã giao cho A, 1 bỏ qua: CO1: lý do.» */
export function assignSummary(noun: string, ownerName: string, result: AssignResult): string {
  const { assigned, skipped } = result;
  if (skipped.length === 0) return `Đã giao ${assigned} ${noun} cho ${ownerName}.`;
  return `${assigned} ${noun} đã giao cho ${ownerName}, ${skipped.length} bỏ qua: ${skippedText(noun, skipped)}.`;
}
