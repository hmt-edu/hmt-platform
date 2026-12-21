// Xuất lead một cơ sở, một tháng cho Sheet «HMT · Lead MKT 2027» (việc 15.4, Q-92). Người gọi: Apps Script của file Sheet (dongBoCs4, mỗi giờ).
// Xác thực: header x-sheet-export-token phải khớp secret SHEET_EXPORT_TOKEN (đặt bằng `supabase secrets set`, không nằm trong mã).
// Function chỉ gọi đúng MỘT hàm DB app.export_marketing_leads (chỉ service_role gọi được). Hàm DB kiểm cơ sở có trong tham số
// sheet_export_branches (mặc định CS4), ghi nhật ký mỗi lần gọi và trả bộ 26 cột theo khuôn Sheet.
import { createClient } from 'npm:@supabase/supabase-js@2.117.3';
import { tokenMatches } from '../_shared/file-cleanup-auth.ts';
import { fail, HTTP, json, secretKey } from '../_shared/http.ts';
import { dbErrorCode, parseExportBody, SHEET_TOKEN_HEADER } from '../_shared/sheet-export-flow.ts';

const SUPABASE_URL = Deno.env.get('SUPABASE_URL') ?? '';

Deno.serve(async (req) => {
  if (req.method !== 'POST') return fail(req, HTTP.METHOD_NOT_ALLOWED, 'HMT_SAI_PHUONG_THUC', 'Chỉ nhận POST.');
  // Thiếu secret, thiếu header hoặc sai đều 401, chưa chạm DB.
  if (!(await tokenMatches(req.headers.get(SHEET_TOKEN_HEADER), Deno.env.get('SHEET_EXPORT_TOKEN')))) {
    return fail(req, HTTP.UNAUTHORIZED, 'HMT_KHONG_DUOC_PHEP', 'Không được phép.');
  }
  let body: unknown;
  try {
    body = await req.json();
  } catch {
    body = null;
  }
  const parsed = parseExportBody(body);
  if (!parsed.ok) return fail(req, HTTP.BAD_REQUEST, 'HMT_DAU_VAO_SAI', parsed.message);

  const admin = createClient(SUPABASE_URL, secretKey(), { db: { schema: 'app' }, auth: { persistSession: false } });
  const { data, error } = await admin.rpc('export_marketing_leads', {
    p_branch_code: parsed.input.branchCode,
    p_month: parsed.input.month,
  });
  if (error) {
    const code = dbErrorCode(error);
    return code
      ? fail(req, HTTP.FORBIDDEN, code, error.message)
      : fail(req, HTTP.SERVER_ERROR, 'HMT_LOI', 'Chưa xuất được, thử lại sau.');
  }
  // Cơ sở không có trong sheet_export_branches: hàm DB trả { error } (không raise, để dòng nhật ký còn lại).
  const refused = (data as { error?: { code: string; message: string } } | null)?.error;
  if (refused) return fail(req, HTTP.FORBIDDEN, refused.code, refused.message);
  return json(req, HTTP.OK, data);
});
