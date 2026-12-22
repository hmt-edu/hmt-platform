// Gọi máy chủ cho màn Nhập: xem trước và nạp thật dùng cùng một đường (p_commit / commit), nên kết quả luôn khớp nhau.
import type { SupabaseClient } from '@supabase/supabase-js';
import { callFunction, rpc } from '../../lib/db';
import type { ImportResult } from './importFile';
import type { ImportKindConfig } from './importKinds';

export function runImport(
  supabase: SupabaseClient,
  config: ImportKindConfig,
  rows: Record<string, string | number>[],
  commit: boolean,
  fileName: string,
): Promise<ImportResult> {
  if (config.viaFunction) {
    return callFunction<ImportResult>(supabase, 'import-users', { rows, commit, fileName });
  }
  return rpc<ImportResult>(
    supabase,
    config.training ? 'import_training_records' : 'import_records',
    {
      p_kind: config.kind,
      p_rows: rows,
      p_commit: commit,
      p_file_name: fileName,
    },
  );
}

/** QT-L5 (mig 979): lần nạp gần nhất của mỗi loại (không có tên tệp). */
export type ImportLast = {
  kind: string;
  at: string;
  rows_total: number;
  imported_count: number;
  duplicate_count: number;
  error_count: number;
  importer_name: string | null;
};
export const listImportLast = (supabase: SupabaseClient) =>
  rpc<ImportLast[]>(supabase, 'list_import_last', {});
