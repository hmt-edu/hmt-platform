// GD-07 Sắp hết giờ: logic hiển thị thuần của danh sách dự báo (R-GD-07: hạn gói chỉ để dự báo, không chặn; ĐỀ XUẤT docs/spec/de-xuat-luat-a.md).
import { formatNumber } from '../../lib/format';

export type ExpiringStatus = 'HET_GIO' | 'SAP_HET_GIO' | 'SAP_HET_HAN_GOI' | 'QUA_HAN_CON_GIO';

export type ExpiringRow = {
  student_id: string;
  student_name: string;
  class_id: string;
  class_code: string;
  enrollment_codes: string[];
  /** Mig 1068 (Soi UX Đào tạo dòng 73): id và mã từng ghi danh, để cột Ghi danh là liên kết. Bản cũ chưa có thì dùng enrollment_codes. */
  enrollments?: { id: string; code: string }[];
  hours_left: number;
  projected_end: string | null;
  validity_date: string | null;
  status_code: ExpiringStatus;
  /** Phiếu tái tục đang mở của (học sinh, lớp), nếu có (canvas GD07, thẻ F51). */
  upsale_id: string | null;
  upsale_code: string | null;
  /** Mig 1134 (Chat 09:37 29/12): cơ sở của lớp bật tự sinh phiếu tái tục (upsale_auto_generate_enabled). Bản cũ chưa có thì coi như bật. */
  upsale_auto?: boolean;
};

export type ExpiringPage = { total: number; rows: ExpiringRow[] };

const NAMES: Record<ExpiringStatus, string> = {
  HET_GIO: 'Hết giờ',
  SAP_HET_GIO: 'Sắp hết giờ',
  SAP_HET_HAN_GOI: 'Sắp hết hạn gói',
  QUA_HAN_CON_GIO: 'Quá hạn gói, còn giờ',
};

export function statusName(code: ExpiringStatus): string {
  return NAMES[code];
}

/** Hết giờ là đỏ, sắp hết giờ là cam, quá hạn gói mà còn giờ là trung tính (vẫn học bình thường, R-GD-07). */
export function statusTone(code: ExpiringStatus): 'danger' | 'warning' | 'neutral' {
  if (code === 'HET_GIO') return 'danger';
  return code === 'SAP_HET_GIO' || code === 'SAP_HET_HAN_GOI' ? 'warning' : 'neutral';
}

/** "2026-11-30" thành "30/11/2026"; rỗng thì gạch ngang. */
export function dateText(iso: string | null): string {
  if (iso === null) return '—';
  const [y, m, d] = iso.split('-');
  return `${d ?? ''}/${m ?? ''}/${y ?? ''}`;
}

/** Giờ còn kiểu Việt, cùng số lẻ với hồ sơ ghi danh («9,09», «2,5», «3»; Tester 12:05 28/12: không làm tròn một chữ số). */
export function hoursText(hours: number): string {
  return formatNumber(hours);
}

/**
 * Ô «Phiếu tái tục» khi chưa có phiếu: Hết giờ thì nói rõ phiếu sẽ do đợt quét đêm sinh (canvas GD07), còn lại gạch ngang.
 * Cơ sở của lớp tắt tự sinh phiếu (mig 1134) thì đợt quét đêm không sinh phiếu: chỉ ghi «Chưa có phiếu» (Chat 09:37 29/12).
 */
export function noUpsaleText(status: ExpiringStatus, autoGenerate = true): string {
  if (status !== 'HET_GIO') return '—';
  return autoGenerate ? 'Chưa có phiếu · chờ đợt quét đêm' : 'Chưa có phiếu';
}

/** Ngưỡng giờ nhắc tái tục theo loại lớp và khối (mig 1086, Q-183): lớp riêng, lớp chung, lớp chung khối cao. */
export interface RenewHoursThresholds {
  privateClass: number;
  group: number;
  groupHigh: number;
}

/**
 * Câu giải thích đầu danh sách (canvas GD07). Ngưỡng giờ lấy từ ba tham số renew_hours_private, renew_hours_group_low,
 * renew_hours_group_high (mig 1086), ngưỡng ngày từ upsale_days_left_threshold (không viết cứng); chưa đọc được thì bỏ phần ngưỡng.
 */
export function expiringIntro(
  hours: RenewHoursThresholds | null,
  daysThreshold: number | null,
  todayText: string,
): string {
  const base = 'Mỗi dòng là một học sinh trong một lớp; giờ còn là tổng các ghi danh còn hiệu lực.';
  if (hours === null || daysThreshold === null) return base;
  return `${base} Gắn «Sắp hết giờ» khi giờ còn ≤ ngưỡng của lớp (lớp riêng ${hours.privateClass} giờ, lớp chung ${hours.group} giờ, lớp chung khối cao ${hours.groupHigh} giờ) hoặc ngày hết giờ dự kiến ≤ ${daysThreshold} ngày tính từ hôm nay (${todayText}).`;
}

/** Trường nhóm giao diện GD-07 (canvas GD07: Tình trạng; mig 1027: Cơ sở, Lớp) → tên trường của app.expiring_group_counts. */
export const EXPIRING_GROUP_FIELD_OF: Record<string, string> = {
  status: 'status',
  branch: 'branch',
  class: 'class',
};

/** Bộ lọc của MỘT nhóm (để mở nhóm tải dòng bằng list_expiring_enrollments). */
export function expiringGroupFilter(field: string, key: string): Record<string, unknown> {
  if (key === '') return {};
  if (field === 'status') return { status: [key] };
  if (field === 'branch') return { branch_id: key };
  if (field === 'class') return { class_id: key };
  return {};
}

/**
 * Ô «Hết giờ dự kiến» (Soi UX GD-07 dòng 69): còn giờ mà máy chủ không tính được ngày (lớp chưa có Time Table) thì ghi «Chưa có lịch»,
 * không để «—» như ô bỏ trống.
 */
export function projectedEndText(iso: string | null, hoursLeft: number): string {
  if (iso === null) return hoursLeft > 0 ? 'Chưa có lịch' : '—';
  return dateText(iso);
}

/** Lọc nâng cao Cơ sở (Soi UX Đào tạo dòng 68): điều kiện «Cơ sở là …» → khoá branch_id của máy chủ (mig 940). */
export function expiringBranchCondition(
  conditions: { field: string; op: string; value: string | string[] }[],
): string | undefined {
  for (const c of conditions) {
    const v = (Array.isArray(c.value) ? c.value[0] : c.value)?.trim();
    if (c.field === 'branch' && c.op === 'eq' && v) return v;
  }
  return undefined;
}

/** Mig 1059 (Soi UX Đào tạo dòng 67): điều kiện lọc nâng cao → khoá máy chủ. Cơ sở → branch_id, Môn → subject_code,
 *  CSKH phụ trách lớp → cskh_id. Chỉ toán tử «là» một giá trị; điều kiện trống bỏ qua. */
const CONDITION_KEY: Record<string, string> = {
  branch: 'branch_id',
  subject: 'subject_code',
  cskh: 'cskh_id',
};

export function expiringConditionFilters(
  conditions: { field: string; op: string; value: string | string[] }[],
): Record<string, string> {
  const out: Record<string, string> = {};
  for (const c of conditions) {
    const key = CONDITION_KEY[c.field];
    const v = (Array.isArray(c.value) ? c.value[0] : c.value)?.trim();
    if (key && c.op === 'eq' && v && out[key] === undefined) out[key] = v;
  }
  return out;
}

/** Mig 1068 (Soi UX Đào tạo dòng 72): cột sắp được ở máy chủ và tham số sort tương ứng; mặc định Giờ còn tăng dần. */
const SORT_PARAM: Record<string, string> = { hours: 'hours', end: 'end', validity: 'validity' };

/** Soi UX Đào tạo dòng 72 (Tester 24/12): cột nào màn cho sắp ở máy chủ (Số giờ còn, Hết giờ dự kiến, Hạn gói). */
export function isExpiringSortKey(key: string): boolean {
  return key in SORT_PARAM;
}

export function expiringSortParam(sort: { key: string; direction: 'asc' | 'desc' } | null): string {
  const base = sort ? SORT_PARAM[sort.key] : undefined;
  if (!base || !sort) return 'hours_asc';
  return `${base}_${sort.direction}`;
}
