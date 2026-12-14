// Kiểm bộ gửi email Apps Script (A-1512-MAIL-GAS) bằng MailApp, CacheService, Utilities giả trong vm.
// Dữ liệu giả: tên «Mẫu», email @example.test. Giao thức: ký HMAC-SHA256 kèm thời gian và nonce (thỏa thuận code-c 15/12).
import { createHmac, randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { runInNewContext } from 'node:vm';
import { beforeEach, describe, expect, it } from 'vitest';

type Reply = { ok: boolean; sent: number; failed: number; failed_index?: number[]; error?: string };
type Mail = { to: string; subject: string; body: string; htmlBody: string; noReply?: boolean };
const KEY = 'khoa-thu-nghiem-0123456789';
const PREFIX = 'https://hmt.example.test/dat-mat-khau';
const PROPS = { HMT_MAIL_KEY: KEY, HMT_LINK_PREFIXES: PREFIX };

function load(props: Record<string, string>, quota = 100, failFor: string[] = []) {
  const sentMails: Mail[] = [];
  const logs: string[] = [];
  const cache = new Map<string, string>();
  const ctx: Record<string, unknown> = {
    PropertiesService: {
      getScriptProperties: () => ({ getProperty: (k: string) => props[k] ?? null }),
    },
    CacheService: {
      getScriptCache: () => ({
        get: (k: string) => cache.get(k) ?? null,
        put: (k: string, v: string) => cache.set(k, v),
      }),
    },
    Utilities: {
      Charset: { UTF_8: 'UTF_8' },
      // Giả đúng hợp đồng: chỉ ký đúng UTF-8 khi được nói rõ; không nói thì ký theo Latin-1 (làm hỏng chữ có dấu) để bài kiểm bắt lỗi.
      computeHmacSha256Signature: (message: string, key: string, charset?: string) =>
        Array.from(
          createHmac('sha256', key)
            .update(Buffer.from(message, charset === 'UTF_8' ? 'utf8' : 'latin1'))
            .digest(),
        ).map((b) => (b > 127 ? b - 256 : b)),
    },
    MailApp: {
      getRemainingDailyQuota: () => quota,
      sendEmail: (m: Mail) => {
        if (failFor.includes(m.to)) throw new Error('gửi lỗi');
        sentMails.push(m);
      },
    },
    ContentService: {
      MimeType: { JSON: 'json' },
      createTextOutput: (t: string) => ({ text: t, setMimeType: () => ({ text: t }) }),
    },
    console: { log: (s: string) => logs.push(s) },
    Date,
    JSON,
    Math,
    Array,
    String,
    Number,
  };
  runInNewContext(readFileSync(join(__dirname, 'GuiEmail.gs'), 'utf8'), ctx);
  const send = (raw: string): Reply =>
    JSON.parse(
      (ctx.doPost as (e: unknown) => { text: string })({ postData: { contents: raw } }).text,
    ) as Reply;
  return { send, sentMails, logs };
}

type Opts = { key?: string; ts?: number; nonce?: string; hours?: number; badSig?: boolean };
/** Dựng thân lời gọi đã ký như Edge Function sẽ làm. */
function signed(items: unknown, o: Opts = {}) {
  const itemsRaw = typeof items === 'string' ? items : JSON.stringify(items);
  const ts = o.ts ?? Date.now();
  const nonce = o.nonce ?? randomUUID();
  const hours = o.hours ?? 24;
  const sig = createHmac('sha256', o.key ?? KEY)
    .update(`${ts}.${nonce}.${itemsRaw}.${hours}`)
    .digest('hex');
  return JSON.stringify({
    items_raw: itemsRaw,
    expires_hours: hours,
    ts,
    nonce,
    sig: o.badSig ? sig.replace(/.$/, sig.endsWith('0') ? '1' : '0') : sig,
  });
}
const item = {
  email: 'mau@example.test',
  name: 'Mẫu A',
  link: `${PREFIX}?token_hash=abc&type=recovery`,
};

describe('Bộ gửi email HMT', () => {
  let env: ReturnType<typeof load>;
  beforeEach(() => {
    env = load(PROPS);
  });

  it('chữ ký đúng: gửi một thư, có tên, liên kết, hạn, dòng «bỏ qua thư này»', () => {
    const r = env.send(signed([item], { hours: 12 }));
    expect(r).toMatchObject({ ok: true, sent: 1, failed: 0 });
    const m = env.sentMails[0]!;
    expect(m.to).toBe(item.email);
    expect(m.body).toContain('Mẫu A');
    expect(m.body).toContain(item.link);
    expect(m.body).toContain('12 giờ');
    expect(m.body).toContain('hãy bỏ qua thư này');
  });

  it('sai chữ ký, ký bằng khoá khác, thiếu trường: không gửi, trả SIG', () => {
    expect(env.send(signed([item], { badSig: true })).error).toBe('SIG');
    expect(env.send(signed([item], { key: 'khoa-khac' })).error).toBe('SIG');
    expect(env.send(JSON.stringify({ items_raw: '[]' })).error).toBe('SIG');
    expect(env.sentMails).toHaveLength(0);
  });

  it('thân bị sửa sau khi ký (đổi người nhận): chữ ký không khớp', () => {
    const body = JSON.parse(signed([item])) as { items_raw: string };
    body.items_raw = JSON.stringify([{ ...item, email: 'ke-xau@example.test' }]);
    expect(env.send(JSON.stringify(body)).error).toBe('SIG');
    expect(env.sentMails).toHaveLength(0);
  });

  it('chưa đặt khoá trong Script Properties: từ chối hết', () => {
    const open = load({ HMT_LINK_PREFIXES: PREFIX });
    expect(open.send(signed([item], { key: '' })).error).toBe('SIG');
    expect(open.sentMails).toHaveLength(0);
  });

  it('lệch giờ quá 5 phút (cũ hoặc tương lai): chặn; trong 5 phút: nhận', () => {
    expect(env.send(signed([item], { ts: Date.now() - 6 * 60 * 1000 })).error).toBe('SIG');
    expect(env.send(signed([item], { ts: Date.now() + 6 * 60 * 1000 })).error).toBe('SIG');
    expect(env.send(signed([item], { ts: Date.now() - 4 * 60 * 1000 })).ok).toBe(true);
  });

  it('phát lại cùng một lời gọi (nonce đã thấy): lần hai bị chặn, không gửi thêm thư', () => {
    const raw = signed([item]);
    expect(env.send(raw).ok).toBe(true);
    expect(env.send(raw).error).toBe('SIG');
    expect(env.sentMails).toHaveLength(1);
  });

  it('liên kết ngoài tiền tố cho phép, http, hoặc có ký tự lạ: chặn, không gửi ai', () => {
    for (const link of [
      'https://xau.example.test/x',
      'http://hmt.example.test/dat-mat-khau',
      `${PREFIX}"><script>`,
    ]) {
      expect(env.send(signed([item, { ...item, link }])).error).toBe('LINK');
    }
    expect(env.sentMails).toHaveLength(0);
  });

  it('chưa khai tiền tố liên kết: chặn mọi liên kết', () => {
    const none = load({ HMT_MAIL_KEY: KEY });
    expect(none.send(signed([item])).error).toBe('LINK');
  });

  it('email sai dạng: chặn; một dòng sai thì không gửi dòng nào', () => {
    expect(env.send(signed([item, { ...item, email: 'khong-phai-email' }])).error).toBe('EMAIL');
    expect(env.sentMails).toHaveLength(0);
  });

  it('quá hạn mức ngày: trả QUOTA, không gửi', () => {
    const low = load(PROPS, 1);
    expect(low.send(signed([item, item])).error).toBe('QUOTA');
    expect(low.sentMails).toHaveLength(0);
  });

  it('thân hỏng, items_raw không phải JSON, rỗng, quá nhiều người: trả BODY hoặc SIG', () => {
    expect(env.send('không phải json').error).toBe('BODY');
    expect(env.send(signed('không phải json')).error).toBe('BODY');
    expect(env.send(signed([])).error).toBe('BODY');
    expect(env.send(signed(Array.from({ length: 51 }, () => item))).error).toBe('BODY');
  });

  it('tên có mã HTML bị thoát trong phần HTML', () => {
    env.send(signed([{ ...item, name: '<b>x</b>' }]));
    expect(env.sentMails[0]!.htmlBody).toContain('&lt;b&gt;x&lt;/b&gt;');
  });

  it('nhật ký không chứa email, tên, liên kết, khoá, chữ ký', () => {
    const ok = signed([item]);
    env.send(ok);
    env.send(signed([item], { badSig: true }));
    const all = env.logs.join('\n');
    const { sig } = JSON.parse(ok) as { sig: string };
    for (const secret of [item.email, 'Mẫu A', item.link, KEY, sig])
      expect(all).not.toContain(secret);
    expect(all).toContain('so_nguoi=1');
  });

  it('noReply mặc định TẮT (Gmail thường không dùng được), bật khi HMT_NO_REPLY=1', () => {
    env.send(signed([item]));
    expect(env.sentMails[0]!.noReply).toBeUndefined();
    const ws = load({ ...PROPS, HMT_NO_REPLY: '1' });
    ws.send(signed([item]));
    expect(ws.sentMails[0]!.noReply).toBe(true);
  });

  it('gửi lỗi một phần: trả vị trí dòng lỗi, không trả email', () => {
    const bad = 'loi@example.test';
    const part = load(PROPS, 100, [bad]);
    const r = part.send(signed([item, { ...item, email: bad }, item]));
    expect(r).toMatchObject({ ok: false, sent: 2, failed: 1, failed_index: [1], error: 'MAIL' });
    expect(JSON.stringify(r)).not.toContain(bad);
  });
});
