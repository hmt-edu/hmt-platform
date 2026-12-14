// Gửi thư cấp tài khoản cho nhân viên, giáo viên, trợ giảng (thẻ C-1512-MAT-KHAU-APPS-SCRIPT, bước 2).
// pg_cron gọi app.email_outbox_tick() mỗi 10 phút, hàm này gọi Function bằng pg_net (migration 880). Function KHÔNG nhận gì từ người gọi:
// danh sách thư do DB chọn (claim_email_outbox, chỉ service_role). Chỉ nhận lời gọi có header x-email-outbox-token đúng secret EMAIL_OUTBOX_TOKEN.
// Mỗi thư: sinh mã dùng một lần bằng auth.admin.generateLink (loại recovery; chỉ TẠO mã, không gọi hook gửi thư nên không đụng hạn 2 email/giờ của Supabase),
// ghép liên kết trỏ về màn /dat-mat-khau của ứng dụng, gửi qua Apps Script RIÊNG của HMT (giao thức Chat chốt 03:06: {secret, items:[{to,name,link,kind}]}).
// Secret của Function: EMAIL_OUTBOX_TOKEN, APPS_SCRIPT_MAIL_URL, APPS_SCRIPT_MAIL_KEY, APP_BASE_URL (miền ứng dụng). Không vào VITE_*.
// KHÔNG BAO GIỜ in email, liên kết, mã hay khoá ra log; chỉ trả số đếm.
import { createClient } from 'npm:@supabase/supabase-js@2.117.3';
import { type MailDeps, type OutboxItem, parseMailReply, runOutbox } from '../_shared/account-mail.ts';
import { tokenMatches } from '../_shared/file-cleanup-auth.ts';
import { fail, HTTP, json, secretKey } from '../_shared/http.ts';

const SUPABASE_URL = Deno.env.get('SUPABASE_URL') ?? '';
const TOKEN_HEADER = 'x-email-outbox-token';
const MAIL_TIMEOUT_MS = 20000; // allow-number: hạn chờ Apps Script (mili giây)

function buildDeps(mailUrl: string, mailKey: string): MailDeps {
  const admin = createClient(SUPABASE_URL, secretKey(), { db: { schema: 'app' }, auth: { persistSession: false } });
  return {
    async claim() {
      const { data, error } = await admin.rpc('claim_email_outbox');
      if (error) throw new Error(error.message);
      return (data ?? []) as OutboxItem[];
    },
    async makeTokenHash(email) {
      const { data, error } = await admin.auth.admin.generateLink({ type: 'recovery', email });
      return error ? null : (data.properties?.hashed_token ?? null);
    },
    async send(item) {
      const response = await fetch(mailUrl, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ secret: mailKey, items: [item] }),
        redirect: 'follow',
        signal: AbortSignal.timeout(MAIL_TIMEOUT_MS),
      });
      return parseMailReply(response.status, await response.json().catch(() => null));
    },
    async finish(id, ok, code, retryMinutes) {
      const { error } = await admin.rpc('finish_email_outbox', { p_id: id, p_ok: ok, p_error: code, p_retry_minutes: retryMinutes ?? null });
      if (error) throw new Error(error.message);
    },
  };
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return fail(req, HTTP.METHOD_NOT_ALLOWED, 'HMT_SAI_PHUONG_THUC', 'Chỉ nhận POST.');
  // Thiếu secret, thiếu header hoặc sai đều 401, chưa chạm DB hay Apps Script.
  if (!(await tokenMatches(req.headers.get(TOKEN_HEADER), Deno.env.get('EMAIL_OUTBOX_TOKEN')))) {
    return fail(req, HTTP.UNAUTHORIZED, 'HMT_KHONG_DUOC_PHEP', 'Không được phép.');
  }
  const mailUrl = Deno.env.get('APPS_SCRIPT_MAIL_URL');
  const mailKey = Deno.env.get('APPS_SCRIPT_MAIL_KEY');
  const baseUrl = Deno.env.get('APP_BASE_URL');
  if (!mailUrl || !mailKey || !baseUrl) {
    return fail(req, HTTP.UNAVAILABLE, 'HMT_CHUA_CAI_GUI_THU', 'Chưa cài đặt gửi thư.');
  }
  try {
    const summary = await runOutbox(buildDeps(mailUrl, mailKey), baseUrl);
    return json(req, HTTP.OK, summary);
  } catch {
    return fail(req, HTTP.SERVER_ERROR, 'HMT_LOI', 'Chưa gửi được, thử lại sau.');
  }
});
