// Dọn kho tệp hằng đêm (G-DON-KHO, migration 783). pg_cron gọi app.file_cleanup_tick(), hàm này gọi Function bằng pg_net (xem mig 783).
// Function KHÔNG nhận gì từ người gọi: danh sách tệp do DB chọn (file_cleanup_begin, chỉ service_role), mặc định CHẠY THỬ (chỉ ghi sổ).
// Chỉ nhận lời gọi có header x-file-cleanup-token đúng secret FILE_CLEANUP_TOKEN (migration 786).
// Gọi lại nhiều lần vô hại: DB bỏ qua lần gọi trong 10 phút, tệp đã xoá không bị chọn lại. Khoá kho tệp chỉ ở secret của Function.
import { createClient } from 'npm:@supabase/supabase-js@2.117.3';
import { createAppsScriptClient } from '../_shared/apps-script-client.ts';
import { runCleanup, type BeginResult, type CleanupDeps } from '../_shared/file-cleanup-flow.ts';
import { TOKEN_HEADER, tokenMatches } from '../_shared/file-cleanup-auth.ts';
import { fail, HTTP, json, secretKey } from '../_shared/http.ts';

const SUPABASE_URL = Deno.env.get('SUPABASE_URL') ?? '';

function buildDeps(): CleanupDeps {
  const admin = createClient(SUPABASE_URL, secretKey(), { db: { schema: 'app' }, auth: { persistSession: false } });
  let store: ReturnType<typeof createAppsScriptClient> | null = null;
  const getStore = () => {
    if (store) return store;
    const url = Deno.env.get('APPS_SCRIPT_URL');
    const secret = Deno.env.get('APPS_SCRIPT_SHARED_SECRET');
    if (!url || !secret) throw Object.assign(new Error('Kho tệp chưa được cài đặt.'), { code: 'HMT_KHO_TEP_CHUA_CAI' });
    store = createAppsScriptClient({ url, secret });
    return store;
  };
  return {
    async begin() {
      const { data, error } = await admin.rpc('file_cleanup_begin');
      if (error) throw new Error(error.message);
      return data as BeginResult;
    },
    async mark(runId, fileId, ok, errorCode) {
      const { error } = await admin.rpc('file_cleanup_mark', { p_run: runId, p_file: fileId, p_ok: ok, p_error: errorCode });
      if (error) throw new Error(error.message);
    },
    async finish(runId) {
      const { error } = await admin.rpc('file_cleanup_finish', { p_run: runId });
      if (error) throw new Error(error.message);
    },
    async remove(storageKey) {
      await getStore().remove(storageKey);
    },
  };
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return fail(req, HTTP.METHOD_NOT_ALLOWED, 'HMT_SAI_PHUONG_THUC', 'Chỉ nhận POST.');
  // Mật khẩu dùng chung với lịch (migration 786): thiếu secret, thiếu header hoặc sai đều 401, chưa chạm DB hay kho tệp.
  if (!(await tokenMatches(req.headers.get(TOKEN_HEADER), Deno.env.get('FILE_CLEANUP_TOKEN')))) {
    return fail(req, HTTP.UNAUTHORIZED, 'HMT_KHONG_DUOC_PHEP', 'Không được phép.');
  }
  try {
    const summary = await runCleanup(buildDeps());
    // Chỉ trả số đếm (không tên tệp, không khoá tệp).
    return json(req, HTTP.OK, summary);
  } catch {
    return fail(req, HTTP.SERVER_ERROR, 'HMT_LOI', 'Chưa dọn được, xem sổ dọn tệp.');
  }
});
