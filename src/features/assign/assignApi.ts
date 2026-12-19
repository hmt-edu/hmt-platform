// Gọi hàm DB giao người phụ trách kèm giai đoạn (mig 894, app.assign_with_stage). Không chọn giai đoạn thì hàm giao như app.assign_owner.
import type { SupabaseClient } from '@supabase/supabase-js';
import { rpc } from '../../lib/db';
import type { AssignStage } from './AssignDialog';
import type { AssignEntity, AssignResult } from './assignStage';

export function assignRecords(
  supabase: SupabaseClient,
  entity: AssignEntity,
  ids: string[],
  ownerId: string,
  stage: AssignStage | null,
): Promise<AssignResult> {
  return rpc<AssignResult>(supabase, 'assign_with_stage', {
    p_entity_type: entity,
    p_ids: ids,
    p_owner_id: ownerId,
    p_stage_code: stage?.stage ?? null,
    p_substage_code: stage?.substage ?? null,
    p_confirm_l8: stage?.confirmIrreversible ?? false,
  });
}
