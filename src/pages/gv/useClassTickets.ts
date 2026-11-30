// Yêu cầu của một lớp (app.teacher_class_tickets lọc p_class_id): thẻ số «Yêu cầu · Đang mở» và tab «Yêu cầu» dùng chung một lần gọi.
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import type { TicketPage } from './ticketLogic';

export function useClassTickets(classId: string) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['gv-class-tickets', classId],
    retry: false,
    queryFn: () => rpc<TicketPage>(supabase, 'teacher_class_tickets', { p_class_id: classId }),
  });
}
