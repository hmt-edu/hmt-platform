// Khoá và hàm gọi ghi chú + lịch sử của một bản ghi (app.record_notes, app.record_history), dùng chung cho Chatter và màn gọi sớm.
import { rpc, type useDb } from '../../lib/db';
import type { HistoryRow, NoteRow } from './entries';

export const chatterKey = (entityType: string, entityId: string) => [
  'chatter',
  entityType,
  entityId,
];

/** Khoá và hàm gọi ghi chú + lịch sử của một bản ghi: dùng chung cho Chatter và cho màn gọi sớm (Hồ sơ 360). */
export function chatterQuery(
  supabase: ReturnType<typeof useDb>,
  entityType: string,
  entityId: string,
) {
  return {
    queryKey: chatterKey(entityType, entityId),
    queryFn: async () => {
      const args = { p_entity_type: entityType, p_entity_id: entityId };
      const [notes, history] = await Promise.all([
        rpc<NoteRow[]>(supabase, 'record_notes', args),
        rpc<HistoryRow[]>(supabase, 'record_history', args),
      ]);
      return { notes, history };
    },
    retry: false,
  };
}
