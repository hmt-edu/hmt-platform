// Gọi dữ liệu màn Lead: danh sách, Kanban, đếm nhóm, dòng của nhóm lá, nhân sự được giao, và các thao tác ghi.
// Mọi lọc, sắp xếp, phân trang, nhóm làm ở cơ sở dữ liệu (CLAUDE.md, Hiệu năng); mỗi màn vài lần gọi.
import { keepPreviousData, useQuery, useQueryClient } from '@tanstack/react-query';
import type { SupabaseClient } from '@supabase/supabase-js';
import { useCallback, useEffect, useRef, useState } from 'react';
import { rpc, errorOf, useDb } from '../../lib/db';
import type { LeadFilters } from './leadFilters';
import type { BoardColumn, ExportResult, GroupCounts, LeadPage, LeadRow } from './leadTypes';

export function useLeadPage(
  filters: LeadFilters,
  sort: string | undefined,
  offset: number,
  limit: number | null,
  enabled: boolean,
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['lead-list', filters, sort ?? null, offset, limit],
    enabled: enabled && limit !== null,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<LeadPage>(supabase, 'list_leads', {
        p_filters: filters,
        p_sort: sort ?? 'created_desc',
        p_limit: limit,
        p_offset: offset,
      }),
  });
}

export function useLeadBoard(filters: LeadFilters, perColumn: number | null, enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['lead-board', filters, perColumn],
    enabled: enabled && perColumn !== null,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<BoardColumn[]>(supabase, 'lead_board', { p_filters: filters, p_per_column: perColumn }),
  });
}

export function useGroupCounts(
  filters: LeadFilters,
  fields: string[],
  enabled: boolean,
  dateLevels: Record<string, string> = {},
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['lead-groups', filters, fields, dateLevels],
    enabled: enabled && fields.length > 0,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<GroupCounts>(supabase, 'lead_group_counts', {
        p_filters: filters,
        p_fields: fields,
        p_date_levels: dateLevels,
      }),
  });
}

export type Leaf<Row = LeadRow> = { rows: Row[]; total: number; loading: boolean };

type LeafStore<Row> = { key: string; leaves: Record<string, Leaf<Row>> };

/**
 * Dòng của các nhóm lá (Group By ở máy chủ): tải khi người dùng mở nhóm, "Xem thêm" tải trang kế tiếp.
 * `resetKey` đổi (đổi bộ lọc, sắp xếp, làm mới) thì bỏ dữ liệu cũ và tải lại các nhóm đang mở.
 * Nhóm đang mở mà chưa có dữ liệu coi là đang tải. Lỗi báo qua `onError` (hộp thông báo của màn).
 */
const NO_EXTRA_ARGS: Record<string, unknown> = {};
const SPREAD = (base: LeadFilters, group: LeadFilters): LeadFilters => ({ ...base, ...group });

export function useLeafRows<Row = LeadRow>(
  baseFilters: LeadFilters,
  /** null: hàm danh sách không có tham số p_sort (ví dụ list_tickets), không gửi. */
  sort: string | null | undefined,
  pageSize: number | null,
  resetKey: string,
  onError: (message: string) => void,
  /** Hàm danh sách phân trang gọi để tải dòng của nhóm (mặc định danh sách lead). */
  listFunction: string = 'list_leads',
  /** Tham số thêm của hàm danh sách (ví dụ p_month của đối chiếu tái tục); mặc định không có. */
  extraArgs: Record<string, unknown> = NO_EXTRA_ARGS,
  /**
   * Ghép bộ lọc đang chọn với bộ lọc của nhóm LÚC GỌI máy chủ (mặc định nhóm ghi đè). Màn cần phần giao khoảng ngày (Phiếu Test)
   * truyền hàm riêng: nhóm đang mở vẫn đúng khi người dùng đổi bộ lọc sau khi mở. Hàm nên cố định (khai báo ngoài component).
   */
  mergeFilters: (base: LeadFilters, group: LeadFilters) => LeadFilters = SPREAD,
) {
  const supabase = useDb();
  const [store, setStore] = useState<LeafStore<Row>>({ key: resetKey, leaves: {} });
  const loadingLeaf: Leaf<Row> = { rows: [], total: 0, loading: true };
  const [open, setOpen] = useState<Record<string, LeadFilters>>({});
  const latestKey = useRef(resetKey);
  const inflight = useRef(new Set<string>());
  const loaded = store.key === resetKey ? store.leaves : undefined;

  const fetchPage = useCallback(
    async (
      key: string,
      groupFilters: LeadFilters,
      offset: number,
    ): Promise<{ total: number; rows: Row[] } | null> => {
      if (pageSize === null) return null;
      try {
        return await rpc<{ total: number; rows: Row[] }>(supabase, listFunction, {
          p_filters: mergeFilters(baseFilters, groupFilters),
          ...(sort === null ? {} : { p_sort: sort ?? 'created_desc' }),
          p_limit: pageSize,
          p_offset: offset,
          ...extraArgs,
        });
      } catch (error) {
        onError(errorOf(error).message);
        return null;
      } finally {
        inflight.current.delete(`${resetKey}|${key}|${offset}`);
      }
    },
    [
      supabase,
      baseFilters,
      sort,
      pageSize,
      resetKey,
      onError,
      listFunction,
      extraArgs,
      mergeFilters,
    ],
  );

  const apply = useCallback(
    (key: string, page: { total: number; rows: Row[] } | null, append: boolean) => {
      // Trả lời của bộ lọc cũ (đã đổi trong lúc chờ): bỏ.
      if (latestKey.current !== resetKey) return;
      setStore((prev) => {
        const base = prev.key === resetKey ? prev.leaves : {};
        const old = base[key];
        const next: Leaf<Row> = page
          ? {
              rows: append ? [...(old?.rows ?? []), ...page.rows] : page.rows,
              total: page.total,
              loading: false,
            }
          : { rows: old?.rows ?? [], total: old?.total ?? 0, loading: false };
        return { key: resetKey, leaves: { ...base, [key]: next } };
      });
    },
    [resetKey],
  );

  useEffect(() => {
    latestKey.current = resetKey;
  }, [resetKey]);

  // Nhóm đang mở chưa có dữ liệu (lần đầu mở, hoặc sau khi đổi bộ lọc): tải trang đầu.
  useEffect(() => {
    for (const [key, groupFilters] of Object.entries(open)) {
      const flight = `${resetKey}|${key}|0`;
      if (loaded?.[key] || inflight.current.has(flight)) continue;
      inflight.current.add(flight);
      void fetchPage(key, groupFilters, 0).then((page) => apply(key, page, false));
    }
  }, [open, loaded, resetKey, fetchPage, apply]);

  const leaves: Record<string, Leaf<Row>> = {};
  for (const key of Object.keys(open)) leaves[key] = loaded?.[key] ?? loadingLeaf;

  const toggle = (key: string, groupFilters: LeadFilters, isOpen: boolean) =>
    setOpen((current) => {
      const next = { ...current };
      if (isOpen) next[key] = groupFilters;
      else delete next[key];
      return next;
    });

  const more = (key: string, groupFilters: LeadFilters) => {
    const current = loaded?.[key];
    if (!current || current.loading) return;
    setStore({
      key: resetKey,
      leaves: { ...(loaded ?? {}), [key]: { ...current, loading: true } },
    });
    void fetchPage(key, groupFilters, current.rows.length).then((page) => apply(key, page, true));
  };

  return { leaves, toggle, more };
}

/**
 * Đổi giai đoạn lead (kéo thả Kanban, Hoàn tác). Hàm trong cơ sở dữ liệu kiểm quyền và luật C4D.
 * expect (Hoàn tác trên toast): giai đoạn, nhóm con mà thao tác vừa đặt; lead đã đổi tiếp (kể cả đã tạo cơ hội) thì máy chủ từ chối.
 */
export async function changeLeadStage(
  supabase: SupabaseClient,
  id: string,
  stage: string,
  substage: string | null,
  expect?: { stage: string; substage: string | null },
): Promise<void> {
  await rpc<null>(supabase, 'change_lead_stage', {
    p_id: id,
    p_stage_code: stage,
    p_substage_code: substage,
    ...(expect ? { p_expect_stage: expect.stage, p_expect_substage: expect.substage } : {}),
  });
}

export async function exportLeads(
  supabase: SupabaseClient,
  filters: LeadFilters,
  sort: string | undefined,
): Promise<ExportResult> {
  // Cùng cách sắp xếp đang chọn trên bảng (mig 902); không chọn thì máy chủ dùng thứ tự mặc định.
  return rpc<ExportResult>(supabase, 'export_leads', {
    p_filters: filters,
    ...(sort ? { p_sort: sort } : {}),
  });
}

/** Tải lại mọi dữ liệu màn Lead sau một thao tác ghi. */
export type CancelOptions = {
  single: boolean;
  bulk: boolean;
  bulk_max: number | null;
  restore: boolean;
};

export type BulkResult = {
  done: number;
  skipped: { id: string; code: string | null; reason: string }[];
};

/** Người đăng nhập được huỷ, khôi phục lead tới đâu (máy chủ vẫn kiểm lại khi làm, R-CRM-45, 46). */
export function useLeadCancelOptions() {
  const supabase = useDb();
  return useQuery({
    queryKey: ['lead-cancel-options'],
    queryFn: () => rpc<CancelOptions>(supabase, 'lead_cancel_options'),
  });
}

export type ImportBatch = {
  id: string;
  created_at: string;
  file_name: string | null;
  importer_name: string;
  branch_code: string;
  imported_count: number;
  active_count: number;
};

/** Các lần nhập từ file còn gắn lead, mới nhất trước (ô lọc «Lần nhập», R-CRM-45). */
export function useLeadImportBatches() {
  const supabase = useDb();
  return useQuery({
    queryKey: ['lead-import-batches'],
    queryFn: () => rpc<ImportBatch[]>(supabase, 'list_lead_import_batches'),
  });
}

export function useRefreshLeads() {
  const client = useQueryClient();
  return useCallback(async () => {
    await Promise.all([
      client.invalidateQueries({ queryKey: ['lead-list'] }),
      client.invalidateQueries({ queryKey: ['lead-import-batches'] }),
      client.invalidateQueries({ queryKey: ['lead-board'] }),
      client.invalidateQueries({ queryKey: ['lead-groups'] }),
    ]);
  }, [client]);
}
