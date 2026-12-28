import { useQueryClient } from '@tanstack/react-query';
import { useEffect } from 'react';
import { customerUpcomingQuery } from '../../features/appointments/appointmentApi';
import { chatterQuery } from '../../features/chatter/chatterQuery';
import { recordSummaryQuery } from '../../features/record360/useRecordSummary';
import { useDb } from '../../lib/db';
import { useAccess } from '../../nav/AccessContext';

/**
 * Gọi sớm các khối phụ của Hồ sơ 360 ngay từ id trên URL (đo staging 28/12: chờ get_student_record xong mới gọi, thêm 0,35–0,55 s).
 * Cùng khoá với khối trong StudentView nên khối dùng lại lượt đó, không gọi hai lần. Chỉ khi được xem Học sinh; lịch hẹn chỉ khi được xem Lịch hẹn.
 * Lỗi một khối (prefetch nuốt lỗi) chỉ làm khối đó tự gọi lại khi dựng, không làm hỏng cả màn. Tài khoản app cần mã học sinh nên vẫn gọi sau.
 */
export function usePrefetchStudentRecord(id: string | undefined) {
  const supabase = useDb();
  const client = useQueryClient();
  const access = useAccess();
  const canView = access.can('STUDENT', 'XEM');
  const canAppointments = access.can('APPOINTMENT', 'XEM');
  useEffect(() => {
    if (!id || !canView) return;
    void client.prefetchQuery(recordSummaryQuery(supabase, 'STUDENT', id));
    void client.prefetchQuery(chatterQuery(supabase, 'STUDENT', id));
    if (canAppointments)
      void client.prefetchQuery(customerUpcomingQuery(supabase, { key: 'student_id', id }));
  }, [id, canView, canAppointments, client, supabase]);
}
