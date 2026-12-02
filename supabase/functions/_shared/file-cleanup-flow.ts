// Lõi việc dọn kho tệp hằng đêm (G-DON-KHO, migration 783). Không biết gì về mạng: mọi lời gọi đi qua `deps` để thay bằng giả lập khi kiểm thử.
// Luồng: hỏi DB chọn tệp (begin) → xoá từng tệp ở kho → báo từng tệp (mark) → kết thúc (finish). Lỗi một tệp không chặn tệp khác.
// Chạy thử (dry_run) thì DB trả danh sách rỗng: Function không xoá gì. Ở đây không có luật tính toán nào ngoài việc điều phối.

export interface CleanupFile {
  id: string;
  storage_key: string;
  thumb_storage_key: string | null;
  size_bytes: number;
}

export type BeginResult =
  | { skipped: string }
  | { run_id: string; dry_run: boolean; found: number; files: CleanupFile[] };

export interface CleanupDeps {
  begin(): Promise<BeginResult>;
  mark(runId: string, fileId: string, ok: boolean, errorCode: string | null): Promise<void>;
  finish(runId: string): Promise<void>;
  /** Xoá VĨNH VIỄN một tệp ở kho; tệp không còn thì coi như xong. */
  remove(storageKey: string): Promise<void>;
}

export interface CleanupSummary {
  skipped: string | null;
  dryRun: boolean;
  found: number;
  deleted: number;
  failed: number;
}

/** Mã lỗi đưa vào sổ: chỉ mã HMT_* của kho tệp; lỗi lạ thành HMT_LOI (không đưa chữ tự do vào sổ). */
export function errorCodeOf(e: unknown): string {
  const code = e && typeof e === 'object' && 'code' in e ? String((e as { code: unknown }).code) : '';
  return /^HMT_[A-Z0-9_]{1,60}$/.test(code) ? code : 'HMT_LOI';
}

export async function runCleanup(deps: CleanupDeps): Promise<CleanupSummary> {
  const began = await deps.begin();
  if ('skipped' in began) return { skipped: began.skipped, dryRun: false, found: 0, deleted: 0, failed: 0 };
  const summary: CleanupSummary = { skipped: null, dryRun: began.dry_run, found: began.found, deleted: 0, failed: 0 };
  // Chạy thử: DB không trả tệp nào để xoá; vòng lặp bên dưới không chạy. Chặn thêm một lớp phòng DB trả nhầm.
  const files = began.dry_run ? [] : began.files;
  try {
    for (const f of files) {
      try {
        await deps.remove(f.storage_key);
        // Ảnh thu nhỏ xoá sau tệp chính: lỗi ảnh thu nhỏ cũng tính là lỗi của tệp (thử lại đêm sau), không để mồ côi.
        if (f.thumb_storage_key) await deps.remove(f.thumb_storage_key);
        await deps.mark(began.run_id, f.id, true, null);
        summary.deleted += 1;
      } catch (e) {
        summary.failed += 1;
        try {
          await deps.mark(began.run_id, f.id, false, errorCodeOf(e));
        } catch {
          // Không ghi được lỗi vào sổ: bỏ qua, tệp vẫn giữ nguyên trạng thái nên đêm sau thử lại.
        }
      }
    }
  } finally {
    await deps.finish(began.run_id);
  }
  return summary;
}
