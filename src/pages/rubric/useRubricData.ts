// Gọi dữ liệu CH-07: đọc rubric (một lần gọi get_rubric, bộ chung mọi môn), sửa mô tả, tạo phiên bản (mỗi nút một hàm DB).
import { keepPreviousData, useQuery, useQueryClient } from '@tanstack/react-query';
import { useCallback } from 'react';
import type { SupabaseClient } from '@supabase/supabase-js';
import { rpc, useDb } from '../../lib/db';
import type { Phrase, Rubric, RubricHistoryPage } from './rubricLogic';

export function useRubric(subjectSet: string, versionId: string | null) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['rubric', subjectSet, versionId],
    queryFn: () =>
      rpc<Rubric>(supabase, 'get_rubric', { p_subject_set: subjectSet, p_version_id: versionId }),
  });
}

/** Lưu nhiều ô trong MỘT giao dịch (update_review_level_descs). */
export function saveLevelDescs(
  supabase: SupabaseClient,
  versionId: string,
  items: { criterionId: string; level: number; description: string }[],
): Promise<number> {
  return rpc<number>(supabase, 'update_review_level_descs', {
    p_version_id: versionId,
    p_items: items.map((i) => ({
      criterion_id: i.criterionId,
      level: i.level,
      description: i.description,
    })),
  });
}

export function createRubricVersion(
  supabase: SupabaseClient,
  subjectSet: string,
  note: string,
): Promise<string> {
  return rpc<string>(supabase, 'create_rubric_version', {
    p_subject_set: subjectSet,
    p_note: note,
  });
}

export function useRefreshRubric() {
  const client = useQueryClient();
  return useCallback(async () => {
    await client.invalidateQueries({ queryKey: ['rubric'] });
    await client.invalidateQueries({ queryKey: ['rubric-phrases'] });
    await client.invalidateQueries({ queryKey: ['rubric-history'] });
  }, [client]);
}

/** 24 câu mẫu (một lần gọi). */
export function usePhrases() {
  const supabase = useDb();
  return useQuery({
    queryKey: ['rubric-phrases'],
    queryFn: () => rpc<Phrase[]>(supabase, 'get_parent_phrases'),
  });
}

/** Lưu nhiều câu trong MỘT giao dịch (update_parent_phrases). */
export function savePhrases(supabase: SupabaseClient, items: Phrase[]): Promise<number> {
  return rpc<number>(supabase, 'update_parent_phrases', { p_items: items });
}

/** Lịch sử sửa một phiên bản rubric (mig 1064): «Sửa lần cuối» (trang đầu, một dòng) và hộp Lịch sử thay đổi (phân trang). */
export function useRubricHistory(
  versionId: string,
  offset: number,
  limit: number | null,
  enabled = true,
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['rubric-history', versionId, offset, limit],
    enabled: enabled && limit !== null,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<RubricHistoryPage>(supabase, 'list_rubric_history', {
        p_version_id: versionId,
        p_limit: limit,
        p_offset: offset,
      }),
  });
}
