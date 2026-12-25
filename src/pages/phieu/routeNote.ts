// Câu «Sau khi gửi: ① … → ② … → bạn bấm Thực hiện» cho hộp thoại tạo phiếu, từ đường duyệt thật do máy chủ trả (app.preview_task_route, A-1205-03).
// Không viết cứng ai duyệt: Admin đổi cấp duyệt (QT-15) thì câu đổi theo.

export type RouteStep = {
  level: number;
  role: 'QUAN_LY_CO_SO' | 'QUAN_LY_CO_SO_DICH' | 'KE_TOAN';
  branch_name: string | null;
  approver: string | null;
};
export type TaskRoute = { task_type: string; steps: RouteStep[] };

const CIRCLED = ['①', '②', '③'] as const;

/** Nhãn vai và cơ sở của một cấp, ví dụ «Trưởng cơ sở Cơ sở 1» hoặc «Kế toán (toàn công ty)». */
export function stepRoleLabel(step: RouteStep): string {
  if (step.role === 'KE_TOAN') return 'Kế toán (toàn công ty)'; // Chat 15:47 22/12 (b): duyệt chung mọi cơ sở
  return step.branch_name ? `Trưởng cơ sở ${step.branch_name}` : 'Trưởng cơ sở';
}

/** Một cấp: có tên người duyệt thì «Tên (vai)», chưa gán ai thì chỉ ghi vai. */
export function stepText(step: RouteStep): string {
  return step.approver ? `${step.approver} (${stepRoleLabel(step)})` : stepRoleLabel(step);
}

/**
 * Câu đầy đủ; rỗng khi không có cấp nào (giao diện không hiện gì).
 * Thư Chat 19:45 25/12 (C-23-14): người tạo có quyền «Thực hiện phiếu» thì «bạn bấm Thực hiện»; không có (ví dụ Tư vấn) thì nói
 * người có quyền ở cơ sở bấm, vì app.execute_ticket_task chỉ kiểm quyền, không kiểm người tạo.
 */
export function routeSentence(route: TaskRoute | null | undefined, canExecute = true): string {
  if (!route || route.steps.length === 0) return '';
  const parts = route.steps.map((s, i) => `${CIRCLED[i] ?? `${i + 1}.`} ${stepText(s)}`);
  const last = canExecute
    ? 'bạn bấm Thực hiện'
    : 'người có quyền Thực hiện phiếu ở cơ sở bấm Thực hiện';
  return `Sau khi gửi: ${parts.join(' → ')} → ${last}.`;
}
