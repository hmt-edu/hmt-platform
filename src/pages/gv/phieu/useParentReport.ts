// Dữ liệu màn «Gửi phụ huynh»: MỘT lần gọi cho cả buổi (ba mẫu phiếu, mọi em), không gọi lặp theo từng em.
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../../lib/db';
import type { ParentReportData } from './parentReport';

export const PARENT_REPORT_RPC = 'session_parent_reports';

export function parentReportKey(sessionId: string) {
  return ['gv-parent-report', sessionId] as const;
}

export function useParentReport(sessionId: string) {
  const supabase = useDb();
  return useQuery({
    queryKey: parentReportKey(sessionId),
    retry: false,
    queryFn: () => rpc<ParentReportData>(supabase, PARENT_REPORT_RPC, { p_session_id: sessionId }),
  });
}
