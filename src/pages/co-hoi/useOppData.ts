// Gọi dữ liệu màn Cơ hội: danh sách, Kanban L1–L8, đếm nhóm, bản ghi, và các thao tác ghi (đổi giai đoạn, Xuất).
// Mọi lọc, sắp xếp, phân trang, nhóm làm ở cơ sở dữ liệu (CLAUDE.md, Hiệu năng); mỗi màn vài lần gọi.
import { keepPreviousData, useQuery, useQueryClient } from '@tanstack/react-query';
import type { SupabaseClient } from '@supabase/supabase-js';
import { useCallback } from 'react';
import { rpc, useDb } from '../../lib/db';
import type { LeadFilters } from '../lead/leadFilters';
import type { ExportResult, GroupCounts } from '../lead/leadTypes';
import type { OppCareInfo, RenewResult } from './oppCare';
import type { OppBoardColumn, OppRecord, OpportunityPage } from './oppTypes';

export function useOppPage(
  filters: LeadFilters,
  sort: string | undefined,
  offset: number,
  limit: number | null,
  enabled: boolean,
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['opp-list', filters, sort ?? null, offset, limit],
    enabled: enabled && limit !== null,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<OpportunityPage>(supabase, 'list_opportunities', {
        p_filters: filters,
        p_sort: sort ?? 'created_desc',
        p_limit: limit,
        p_offset: offset,
      }),
  });
}

export function useOppBoard(filters: LeadFilters, perColumn: number | null, enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['opp-board', filters, perColumn],
    enabled: enabled && perColumn !== null,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<OppBoardColumn[]>(supabase, 'opportunity_board', {
        p_filters: filters,
        p_per_column: perColumn,
      }),
  });
}

export function useOppGroupCounts(
  filters: LeadFilters,
  fields: string[],
  enabled: boolean,
  dateLevels: Record<string, string> = {},
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['opp-groups', filters, fields, dateLevels],
    enabled: enabled && fields.length > 0,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<GroupCounts>(supabase, 'opportunity_group_counts', {
        p_filters: filters,
        p_fields: fields,
        p_date_levels: dateLevels,
      }),
  });
}

/** `allowed` = false (người xem không có quyền Cơ hội · Xem) thì không gọi, tránh lỗi 400 ngầm. */
export function useOpportunity(id: string | undefined, allowed = true) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['opp-record', id],
    enabled: id !== undefined && allowed,
    queryFn: () => rpc<OppRecord>(supabase, 'get_opportunity', { p_id: id }),
    retry: false,
  });
}

/** Đổi giai đoạn, nhóm con (TS-09). Hàm trong cơ sở dữ liệu kiểm quyền và mọi luật (R-CRM-02, 03, 12 đến 16). */
export async function changeOpportunityStage(
  supabase: SupabaseClient,
  args: {
    id: string;
    stage: string;
    substage: string | null;
    skipReason?: string | null;
    skipNote?: string | null;
    confirmL8?: boolean;
  },
): Promise<void> {
  await rpc<null>(supabase, 'change_opportunity_stage', {
    p_id: args.id,
    p_stage_code: args.stage,
    p_substage_code: args.substage,
    p_skip_reason_code: args.skipReason ?? null,
    p_skip_note: args.skipNote ?? null,
    p_confirm_l8: args.confirmL8 ?? false,
  });
}

/** Chọn L8D «Đã chốt – đơn trên Sheet» (mig 850): chỉ ở L8, chưa có đơn, cơ sở bật tham số. Hàm trong cơ sở dữ liệu kiểm lại mọi luật. */
export async function setOpportunityL8d(
  supabase: SupabaseClient,
  args: { id: string; closedOn: string; note: string | null },
): Promise<void> {
  await rpc<null>(supabase, 'set_opportunity_l8d', {
    p_id: args.id,
    p_closed_on: args.closedOn,
    p_note: args.note,
  });
}

/** Cơ sở của cơ hội có bật «Đã chốt – đơn trên Sheet» không (tham số theo cơ sở, mặc định tắt). Chỉ hỏi khi `enabled`. */
export function useL8dEnabled(branchId: string, enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['opp-l8d-enabled', branchId],
    enabled,
    staleTime: 60_000, // allow-number: thời gian giữ bộ nhớ đệm giao diện, không phải số nghiệp vụ
    queryFn: () =>
      rpc<boolean>(supabase, 'get_setting_bool', {
        p_key: 'opp_l8_external_order_enabled',
        p_branch_id: branchId,
      }),
  });
}

export async function exportOpportunities(
  supabase: SupabaseClient,
  filters: LeadFilters,
): Promise<ExportResult> {
  return rpc<ExportResult>(supabase, 'export_opportunities', { p_filters: filters });
}

export async function assignOpportunities(
  supabase: SupabaseClient,
  ids: string[],
  ownerId: string,
): Promise<number> {
  return rpc<number>(supabase, 'assign_owner', {
    p_entity_type: 'OPPORTUNITY',
    p_ids: ids,
    p_owner_id: ownerId,
  });
}

/** Tải lại mọi dữ liệu màn Cơ hội sau một thao tác ghi. */
export function useRefreshOpps() {
  const client = useQueryClient();
  return useCallback(async () => {
    await Promise.all(
      ['opp-list', 'opp-board', 'opp-groups'].map((key) =>
        client.invalidateQueries({ queryKey: [key] }),
      ),
    );
  }, [client]);
}

/** Tải lại bản ghi cơ hội, ghi chú và hoạt động, lịch hẹn sau một thao tác ghi. */
export function useRefreshOppRecord(oppId: string) {
  const client = useQueryClient();
  return useCallback(async () => {
    await Promise.all([
      client.invalidateQueries({ queryKey: ['opp-record', oppId] }),
      client.invalidateQueries({ queryKey: ['opp-care', oppId] }),
      client.invalidateQueries({ queryKey: ['chatter', 'OPPORTUNITY', oppId] }),
      client.invalidateQueries({ queryKey: ['opp-upcoming', oppId] }),
      client.invalidateQueries({ queryKey: ['opp-list'] }),
      client.invalidateQueries({ queryKey: ['opp-board'] }),
      client.invalidateQueries({ queryKey: ['opp-groups'] }),
    ]);
  }, [client, oppId]);
}

/** Trạng thái chăm sóc và dữ liệu hộp «Dừng chăm sóc» (mig 895): một lần gọi cho trang cơ hội. */
export function useOppCare(id: string, enabled = true) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['opp-care', id],
    enabled,
    queryFn: () => rpc<OppCareInfo>(supabase, 'opportunity_care_info', { p_id: id }),
  });
}

/** Dừng chăm sóc (mig 895): hàm trong cơ sở dữ liệu kiểm lý do, chặn khi có đơn đã duyệt, huỷ kèm việc đang mở. */
export async function stopOpportunityCare(
  supabase: SupabaseClient,
  args: { id: string; reason: string; note: string | null },
): Promise<void> {
  await rpc<unknown>(supabase, 'stop_opportunity_care', {
    p_id: args.id,
    p_reason_code: args.reason,
    p_note: args.note,
  });
}

/** Chăm sóc lại (mig 895): giữ giai đoạn; chặn khi cùng phụ huynh, học sinh đang có cơ hội khác được chăm sóc. */
export async function resumeOpportunityCare(supabase: SupabaseClient, id: string): Promise<void> {
  await rpc<unknown>(supabase, 'resume_opportunity_care', { p_id: id });
}

/** Tái khai thác một hoặc nhiều cơ hội (mig 896): dòng không qua luật bị bỏ qua, kèm lý do. */
export async function renewOpportunities(
  supabase: SupabaseClient,
  ids: string[],
  ownerId: string | null = null,
): Promise<RenewResult> {
  return rpc<RenewResult>(supabase, 'renew_opportunities', { p_ids: ids, p_owner_id: ownerId });
}
