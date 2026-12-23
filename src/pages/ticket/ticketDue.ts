// Ô «Hạn phản hồi» ở bản ghi ticket (Soi UX CSKH dòng 7, Chat 22:07 23/12): quá hạn thì báo đỏ «Quá hạn», không lặp chữ của nhãn.
// Chỉ để hiển thị: so với giờ máy như báo cáo ticket (response_overdue_open: chưa phản hồi, chưa huỷ, đã qua hạn).
export type ResponseDue =
  | { kind: 'done'; at: string }
  | { kind: 'overdue'; at: string }
  | { kind: 'due'; at: string }
  | { kind: 'none' };

export function responseDue(
  t: { first_response_at: string | null; response_due_at: string | null; status_code: string },
  now: Date,
): ResponseDue {
  if (t.first_response_at) return { kind: 'done', at: t.first_response_at };
  if (!t.response_due_at) return { kind: 'none' };
  // Ticket đã huỷ, đã đóng không còn chờ phản hồi: chỉ ghi hạn, không báo quá hạn.
  const open = t.status_code !== 'DA_HUY' && t.status_code !== 'DA_DONG';
  if (open && now.getTime() > new Date(t.response_due_at).getTime())
    return { kind: 'overdue', at: t.response_due_at };
  return { kind: 'due', at: t.response_due_at };
}
