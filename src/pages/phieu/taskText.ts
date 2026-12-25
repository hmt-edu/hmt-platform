// Câu chữ trên trang Phiếu nghiệp vụ (Soi UX CS-06): thông báo nói đúng thao tác, câu chờ duyệt nói chờ ai.
import type { TaskAction } from './usePhieuData';
import { LEVEL_ROLE_LABEL } from './phieuTypes';

/** Thông báo sau thao tác, không chung chung «Đã cập nhật phiếu». */
export const TASK_ACTION_DONE: Record<TaskAction, string> = {
  submit: 'Đã gửi duyệt',
  approve: 'Đã duyệt',
  reject: 'Đã từ chối',
  execute: 'Đã thực hiện',
  cancel: 'Đã huỷ',
};

/** Phiếu chờ duyệt mà người xem không có lượt duyệt: nói chờ vai trò (và người) nào ở cấp nào, để không tưởng là lỗi quyền. */
export function waitingApprovalText(
  level: number,
  levels: string[],
  nextApprover: string | null | undefined,
): string {
  const code = levels[level - 1];
  const role = code ? (LEVEL_ROLE_LABEL[code] ?? code) : '';
  const who = nextApprover ? `${role} (${nextApprover})` : role;
  return `Phiếu đang chờ ${who} duyệt ở cấp ${level}. Bạn không có lượt duyệt ở cấp này.`;
}

/**
 * Câu dưới hộp Duyệt (canvas CSN06): bạn duyệt ở cấp nào; cấp cuối thì phiếu sang Đã duyệt, chưa cuối thì chuyển cấp kế.
 * Tester 18:39 25/12: Thực hiện không riêng người tạo. Hàm app.execute_ticket_task chỉ kiểm quyền «Thực hiện phiếu» ở cơ sở của phiếu
 * (C-23-14, mig 626), nên câu nói người có quyền ở cơ sở, không nói «người tạo».
 */
export function approveHint(level: number, levels: string[]): string {
  const role = (l: string | undefined) => (l ? (LEVEL_ROLE_LABEL[l] ?? l) : '');
  const head = `Bạn duyệt ở cấp ${level}: ${role(levels[level - 1])}. `;
  return level >= levels.length
    ? `${head}Sau khi duyệt, phiếu sang Đã duyệt; người có quyền Thực hiện phiếu ở cơ sở bấm Thực hiện.`
    : `${head}Sau khi duyệt, phiếu chuyển lên cấp ${level + 1}: ${role(levels[level])}.`;
}
