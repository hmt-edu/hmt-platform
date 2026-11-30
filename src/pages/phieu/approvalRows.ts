// Bảng «Duyệt» của chi tiết phiếu nghiệp vụ (canvas CSN-06: Cấp, Người duyệt, Kết quả, Lúc): dựng từ các cấp duyệt và nhật ký, không gộp thành một dòng chữ.
import type { TaskEvent } from './phieuTypes';

export type ApprovalRow = {
  level: number;
  role: string;
  approver: string | null;
  /** «Đã duyệt», «Đang chờ», «Chưa tới», «Từ chối», «Chưa gửi» (phiếu Nháp) hoặc «—» (phiếu đã huỷ), theo canvas CSN-06. */
  result: string;
  at: string | null;
};

/** Chỉ tính nhật ký từ lần trình gần nhất (phiếu bị từ chối rồi trình lại thì duyệt đếm lại từ cấp 1). */
export function approvalRows(
  levels: string[],
  status: string,
  events: TaskEvent[],
  roleLabel: (level: string) => string,
  nextApprover: string | null = null,
): ApprovalRow[] {
  const lastSubmit = events.map((e) => e.event_type).lastIndexOf('TRINH');
  const cycle = lastSubmit >= 0 ? events.slice(lastSubmit) : [];
  const approved = cycle.filter((e) => e.event_type === 'DUYET');
  const rejected = cycle.find((e) => e.event_type === 'TU_CHOI') ?? null;
  return levels.map((level, i) => {
    const done = approved[i];
    const base = { level: i + 1, role: roleLabel(level) };
    if (done)
      return { ...base, approver: done.created_by_name, result: 'Đã duyệt', at: done.created_at };
    // Mã trạng thái phiếu huỷ là DA_HUY (trước đây so nhầm 'HUY' nên phiếu huỷ hiện «Chưa tới»).
    if (status === 'DA_HUY') return { ...base, approver: null, result: '—', at: null };
    if (status === 'NHAP') return { ...base, approver: null, result: 'Chưa gửi', at: null };
    if (i === approved.length && rejected && status === 'TU_CHOI')
      return {
        ...base,
        approver: rejected.created_by_name,
        result: 'Từ chối',
        at: rejected.created_at,
      };
    if (i === approved.length && status === 'CHO_DUYET')
      return { ...base, approver: nextApprover, result: 'Đang chờ', at: null };
    return { ...base, approver: null, result: 'Chưa tới', at: null };
  });
}

const COUNT_WORD = ['', 'Một', 'Hai', 'Ba', 'Bốn'];

/**
 * Dòng chú dưới thanh trạng thái phiếu (canvas CSN-06): nhánh khác và các cấp duyệt của loại phiếu, ví dụ
 * «… Hai cấp duyệt: quản lý cơ sở, rồi kế toán.»; tên cấp lấy từ cấu hình người duyệt, không viết cứng.
 */
export function taskStageNote(levels: string[], roleLabel: (level: string) => string): string {
  const head = 'Nhánh khác: Từ chối (bắt buộc lý do), Huỷ.';
  if (levels.length === 0) return `${head} Loại phiếu này không cần duyệt.`;
  const names = levels.map((l) => roleLabel(l).toLocaleLowerCase('vi'));
  const count = COUNT_WORD[levels.length] ?? String(levels.length);
  return `${head} ${count} cấp duyệt: ${names.join(', rồi ')}.`;
}
