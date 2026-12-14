// Gửi thư cấp tài khoản (thẻ C-1512-MAT-KHAU-APPS-SCRIPT): luồng thuần TypeScript để Vitest kiểm được; mọi việc chạm mạng và DB truyền vào qua `deps`.
// Luật: liên kết và email KHÔNG BAO GIỜ vào log hay phản hồi; kết quả trả ra chỉ có số đếm. Hết hạn mức ngày của Apps Script (QUOTA) thì dừng gọi và
// hẹn các thư còn lại sang ngày sau (không đốt lượt thử bằng những lần gọi chắc chắn lỗi).

export interface OutboxItem {
  id: string;
  user_id: string;
  email: string;
  name: string;
  kind: 'MOI' | 'DAT_LAI';
}

/** Kết quả một lần gọi Apps Script: ok, hoặc mã lỗi ngắn (KEY, BODY, EMAIL, LINK, QUOTA, MAIL, MANG, TRA_LOI). */
export type SendResult = { ok: true } | { ok: false; code: string };

export interface MailDeps {
  claim(): Promise<OutboxItem[]>;
  /** Sinh mã dùng một lần để đặt mật khẩu cho email này (Supabase generateLink, loại recovery); null nếu không sinh được. */
  makeTokenHash(email: string): Promise<string | null>;
  send(item: MailItem): Promise<SendResult>;
  finish(id: string, ok: boolean, code: string | null, retryMinutes?: number): Promise<void>;
}

/** Một thư gửi cho Apps Script. */
export interface MailItem {
  to: string;
  name: string;
  link: string;
  kind: OutboxItem['kind'];
}

/** Thân lời gọi Apps Script (giao thức Chat chốt 03:20: ký HMAC-SHA256 kèm thời gian và nonce). Khoá chỉ dùng để ký, không nằm trong thân. */
export interface SignedMailBody {
  items_raw: string;
  expires_hours: number;
  ts: number;
  nonce: string;
  sig: string;
}

const HEX_BASE = 16; // allow-number: cơ số thập lục phân
const HEX_DIGITS_PER_BYTE = 2; // allow-number: một byte là hai chữ số thập lục phân

function toHex(bytes: ArrayBuffer): string {
  return Array.from(new Uint8Array(bytes), (b) => b.toString(HEX_BASE).padStart(HEX_DIGITS_PER_BYTE, '0')).join('');
}

/**
 * Ký thân lời gọi: sig = hex HMAC-SHA256(khoá, ts + '.' + nonce + '.' + items_raw + '.' + expires_hours), chuỗi UTF-8.
 * items_raw là CHUỖI JSON của danh sách thư; Apps Script ký lại đúng chuỗi này rồi mới parse (không ký trên đối tượng đã parse). ts là mili giây từ 1970.
 */
export async function signMailRequest(
  items: MailItem[],
  expiresHours: number,
  key: string,
  ts: number,
  nonce: string,
): Promise<SignedMailBody> {
  const itemsRaw = JSON.stringify(items);
  const message = [String(ts), nonce, itemsRaw, String(expiresHours)].join('.');
  const cryptoKey = await crypto.subtle.importKey('raw', new TextEncoder().encode(key), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const signature = await crypto.subtle.sign('HMAC', cryptoKey, new TextEncoder().encode(message));
  return { items_raw: itemsRaw, expires_hours: expiresHours, ts, nonce, sig: toHex(signature) };
}

/** Phút chờ khi hết hạn mức ngày: sang ngày sau. */
export const QUOTA_RETRY_MINUTES = 1440; // allow-number: một ngày tính bằng phút

/** Liên kết trong thư trỏ về MÀN của mình, bấm nút ở đó mới xác thực mã: trình quét thư của Gmail không đốt mã. */
export function buildSetPasswordLink(baseUrl: string, tokenHash: string): string {
  const base = baseUrl.replace(/\/+$/, '');
  return `${base}/dat-mat-khau?token_hash=${encodeURIComponent(tokenHash)}&type=recovery`;
}

/** Đọc thân trả lời của Apps Script ({ok, sent, failed_index, error}). Không bao giờ trả lại nội dung thư. */
export function parseMailReply(status: number, body: unknown): SendResult {
  const reply = (body ?? {}) as { ok?: unknown; sent?: unknown; failed_index?: unknown; error?: unknown };
  const failedIndex = Array.isArray(reply.failed_index) ? reply.failed_index : [];
  if (status >= 200 && status < 300 && reply.ok === true && failedIndex.length === 0) return { ok: true }; // allow-number: miền mã HTTP thành công
  if (typeof reply.error === 'string' && /^[A-Z_]{2,20}$/.test(reply.error)) return { ok: false, code: reply.error };
  return { ok: false, code: 'TRA_LOI' };
}

export interface RunSummary {
  claimed: number;
  sent: number;
  failed: number;
  deferred: number;
}

/** Gửi các thư đến hạn. Một thư lỗi không làm hỏng thư khác. */
export async function runOutbox(deps: MailDeps, baseUrl: string): Promise<RunSummary> {
  const items = await deps.claim();
  const summary: RunSummary = { claimed: items.length, sent: 0, failed: 0, deferred: 0 };
  let quotaHit = false;
  for (const item of items) {
    if (quotaHit) {
      await deps.finish(item.id, false, 'QUOTA', QUOTA_RETRY_MINUTES);
      summary.deferred += 1;
      continue;
    }
    const tokenHash = await deps.makeTokenHash(item.email).catch(() => null);
    if (!tokenHash) {
      await deps.finish(item.id, false, 'LIEN_KET');
      summary.failed += 1;
      continue;
    }
    const result = await deps
      .send({ to: item.email, name: item.name, link: buildSetPasswordLink(baseUrl, tokenHash), kind: item.kind })
      .catch((): SendResult => ({ ok: false, code: 'MANG' }));
    if (result.ok) {
      await deps.finish(item.id, true, null);
      summary.sent += 1;
    } else if (result.code === 'QUOTA') {
      quotaHit = true;
      await deps.finish(item.id, false, 'QUOTA', QUOTA_RETRY_MINUTES);
      summary.deferred += 1;
    } else {
      await deps.finish(item.id, false, result.code);
      summary.failed += 1;
    }
  }
  return summary;
}
