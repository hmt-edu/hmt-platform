// Gọi máy chủ cho «Nạp cả bộ» (mig 816 của Code C): mở/tiếp tục lần nạp, nạp từng lô, đối soát, đóng lần nạp, danh sách dòng sai.
// Xem trước dùng đúng hàm nạp từng loại (p_commit = false) nên kết quả khớp với lúc nạp thật.
import type { SupabaseClient } from '@supabase/supabase-js';
import { callFunction, rpc } from '../../lib/db';
import type { ProblemRow, ReconcileRow, RunProgress, TabProgress } from './bundleLogic';
import type { ImportResult } from './importFile';
import { kindConfig, type ImportKind } from './importKinds';
import { runImport } from './useImportData';

export type OpenRun = {
  id: string;
  file_name: string;
  created_at: string;
  totals: Record<string, number>;
  progress: RunProgress;
};

export type RunReport = {
  id: string;
  file_name: string;
  status: 'DANG_CHAY' | 'XONG';
  reconcile: {
    matched: number;
    mismatched: number;
    invalid: number;
    rows: ReconcileRow[];
  } | null;
  tabs: ({ kind: string; total: number } & TabProgress)[];
};

export const importRunOrder = (supabase: SupabaseClient): Promise<string[]> =>
  rpc<string[]>(supabase, 'import_run_order');

export const importRunsOpen = (supabase: SupabaseClient): Promise<OpenRun[]> =>
  rpc<OpenRun[]>(supabase, 'import_runs_open');

export const importRunOpen = (
  supabase: SupabaseClient,
  fileName: string,
  totals: Record<string, number>,
): Promise<{
  id: string;
  resumed: boolean;
  totals: Record<string, number>;
  progress: RunProgress;
}> => rpc(supabase, 'import_run_open', { p_file_name: fileName, p_totals: totals });

/** Xem trước một lô của một tab (không ghi gì). */
export const previewBatch = (
  supabase: SupabaseClient,
  kind: ImportKind,
  rows: Record<string, string | number>[],
  fileName: string,
): Promise<ImportResult> => runImport(supabase, kindConfig(kind), rows, false, fileName);

/**
 * Nạp thật một lô trong lần nạp. Người dùng: tạo tài khoản qua Edge `import-users` rồi ghi tiến độ (import_run_mark);
 * loại khác qua import_run_batch (máy chủ kiểm thứ tự tab và vị trí lô).
 */
export async function importBatch(
  supabase: SupabaseClient,
  runId: string,
  kind: ImportKind,
  offset: number,
  rows: Record<string, string | number>[],
  fileName: string,
): Promise<ImportResult & { progress: TabProgress }> {
  if (kind === 'NGUOI_DUNG') {
    const result = await callFunction<ImportResult>(supabase, 'import-users', {
      rows,
      commit: true,
      fileName,
    });
    const progress = await rpc<TabProgress>(supabase, 'import_run_mark', {
      p_run_id: runId,
      p_kind: kind,
      p_offset: offset,
      p_count: rows.length,
      p_result: {
        imported: result.imported,
        duplicates: result.duplicates,
        errors: result.errors,
        deferred: result.deferred ?? 0,
      },
    });
    return { ...result, progress };
  }
  return rpc(supabase, 'import_run_batch', {
    p_run_id: runId,
    p_kind: kind,
    p_offset: offset,
    p_rows: rows,
  });
}

export const importReconcile = (
  supabase: SupabaseClient,
  rows: Record<string, string>[],
  runId: string,
): Promise<unknown> => rpc(supabase, 'import_reconcile', { p_rows: rows, p_run_id: runId });

export const importRunFinish = (supabase: SupabaseClient, runId: string): Promise<RunReport> =>
  rpc<RunReport>(supabase, 'import_run_finish', { p_run_id: runId });

/** Mọi dòng Lỗi, Hoãn của lần nạp, lấy theo trang (cỡ trang lớn nhất máy chủ cho) tới hết. */
export async function importRunProblems(
  supabase: SupabaseClient,
  runId: string,
  pageSize: number,
): Promise<ProblemRow[]> {
  const out: ProblemRow[] = [];
  for (;;) {
    const page = await rpc<{ total: number; rows: ProblemRow[] }>(supabase, 'import_run_problems', {
      p_run_id: runId,
      p_limit: pageSize,
      p_offset: out.length,
    });
    out.push(...page.rows);
    if (page.rows.length === 0 || out.length >= page.total) return out;
  }
}
