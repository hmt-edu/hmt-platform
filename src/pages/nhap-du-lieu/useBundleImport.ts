// Gọi máy chủ cho «Nạp cả bộ» (mig 816 của Code C): mở/tiếp tục lần nạp, nạp từng lô, đối soát, đóng lần nạp, danh sách dòng sai.
// Xem trước dùng đúng hàm nạp từng loại (p_commit = false) nên kết quả khớp với lúc nạp thật.
import type { SupabaseClient } from '@supabase/supabase-js';
import { callFunction, HmtError, rpc } from '../../lib/db';
import type { ProblemRow, ReconcileRow, RunProgress, TabProgress } from './bundleLogic';
import type { ImportResult } from './importFile';
import { kindConfig, type ImportKind } from './importKinds';
import { runImport } from './useImportData';
import { downloadText } from '../lead/csv';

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

// ---------------------------------------------------------------------------
// Xuất kiểm tra đối soát (mig 870, app.import_export_check): sau mỗi lần nạp, Admin tải dữ liệu đã nạp dạng băm (không SĐT, không tên)
// để người kiểm đối chiếu với bảng gốc bằng công cụ scripts/doi-soat. Muối ngẫu nhiên mỗi lần, KHÔNG lưu, KHÔNG vào log.
// ---------------------------------------------------------------------------

/** Hai loại xuất theo trang (khoá ref_hash) và một loại tổng kiểm. */
const EXPORT_PAGED_KINDS = ['COHOI', 'PHIEUTEST'] as const;
const SALT_BYTES = 16; // allow-number: 16 byte ngẫu nhiên = 32 ký tự hex, dài hơn mức tối thiểu 8 ký tự của máy chủ
const HEX_RADIX = 16; // allow-number: hệ thập lục phân

export type ExportCheckResult = {
  generated_at: string;
  branches: Record<string, Record<string, unknown>>;
  rowCount: number;
};

/** Muối ngẫu nhiên mật mã học, dạng hex. Chỉ giữ trong bộ nhớ của hộp, hiện một lần. */
export function newExportSalt(): string {
  const bytes = new Uint8Array(SALT_BYTES);
  crypto.getRandomValues(bytes);
  return [...bytes].map((b) => b.toString(HEX_RADIX).padStart(2, '0')).join(''); // allow-number: hai ký tự hex mỗi byte
}

type CheckPage = { rows?: unknown[]; next_after?: string | null; con_nua?: boolean };

/** Các loại đối soát từng dòng (mig 935; doanh_so mig 941; phu_huynh, so_du mig 985; app.legacy_row_fingerprints). */
const FINGERPRINT_KINDS = [
  'phu_huynh',
  'hoc_sinh',
  'lop',
  'ghi_danh',
  'so_du',
  'co_hoi',
  'doanh_so',
] as const;

async function fingerprintPages(
  supabase: SupabaseClient,
  branch: string,
  kind: string,
  salt: string,
): Promise<unknown[]> {
  const rows: unknown[] = [];
  let after: string | null = null;
  for (;;) {
    const page: CheckPage = await rpc<CheckPage>(supabase, 'legacy_row_fingerprints', {
      p_kind: kind,
      p_branch_code: branch,
      p_salt: salt,
      p_after: after,
    });
    rows.push(...(page.rows ?? []));
    if (!page.con_nua || !page.next_after) return rows;
    after = page.next_after;
  }
}

/** Lấy hết các trang COHOI, PHIEUTEST và TONG_KIEM của từng cơ sở (mỗi trang tối đa theo máy chủ). */
export async function importExportCheckAll(
  supabase: SupabaseClient,
  branches: string[],
  salt: string,
): Promise<ExportCheckResult> {
  const out: ExportCheckResult = {
    generated_at: new Date().toISOString(),
    branches: {},
    rowCount: 0,
  };
  for (const branch of branches) {
    const part: Record<string, unknown> = {};
    for (const kind of EXPORT_PAGED_KINDS) {
      const rows: unknown[] = [];
      let after: string | null = null;
      for (;;) {
        const page: CheckPage = await rpc<CheckPage>(supabase, 'import_export_check', {
          p_branch_code: branch,
          p_kind: kind,
          p_salt: salt,
          p_after: after,
        });
        rows.push(...(page.rows ?? []));
        if (!page.con_nua || !page.next_after) break;
        after = page.next_after;
      }
      part[kind] = rows;
      out.rowCount += rows.length;
    }
    part.TONG_KIEM = await rpc(supabase, 'import_export_check', {
      p_branch_code: branch,
      p_kind: 'TONG_KIEM',
      p_salt: salt,
    });
    // Mig 935 (16.7): mã băm từng trường của từng bản ghi nạp, để scripts/doi-soat/tung-dong-cli.ts so từng dòng với file nạp.
    // Môi trường chưa bật (bản chính, tham số tắt) thì chỉ ghi mã lỗi, phần xuất mig 870 vẫn chạy.
    try {
      const tungDong: Record<string, unknown[]> = {};
      for (const kind of FINGERPRINT_KINDS) {
        tungDong[kind] = await fingerprintPages(supabase, branch, kind, salt);
        out.rowCount += tungDong[kind].length;
      }
      part.TUNG_DONG = tungDong;
      // Mig 985: số bản ghi không có mã cũ theo bảng (chiều ngược của đối từng dòng; chỉ số đếm).
      part.KHONG_MA_CU = await rpc(supabase, 'legacy_rows_without_ref', { p_branch_code: branch });
    } catch (e) {
      part.TUNG_DONG_LOI = e instanceof HmtError ? e.code : 'HMT_LOI';
    }
    out.branches[branch] = part;
  }
  return out;
}

/** Ghi nhật ký xuất file (app.export_log): ai, lúc nào, cơ sở nào, bao nhiêu dòng. KHÔNG ghi muối. */
export const logExportCheck = (
  supabase: SupabaseClient,
  branches: string[],
  rowCount: number,
): Promise<unknown> =>
  rpc(supabase, 'log_export', {
    p_module: 'ADMIN',
    p_filters: { loai: 'XUAT_KIEM_TRA_DOI_SOAT', co_so: branches },
    p_row_count: rowCount,
  });

/** Xuất kiểm tra đối soát cho các cơ sở, ghi nhật ký xuất (không có muối), tải file JSON về máy. */
export async function downloadExportCheck(
  supabase: SupabaseClient,
  branches: string[],
  salt: string,
): Promise<void> {
  const result = await importExportCheckAll(supabase, branches, salt);
  await logExportCheck(supabase, branches, result.rowCount);
  downloadText(
    `kiem-tra-doi-soat-${branches.join('-').toLowerCase()}.json`,
    JSON.stringify(result, null, 2),
    'application/json;charset=utf-8',
  );
}
