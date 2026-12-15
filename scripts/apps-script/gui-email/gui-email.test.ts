// Kiểm bộ gửi email Apps Script (A-1512-MAIL-GAS) bằng MailApp giả trong vm. Dữ liệu giả: tên «Mẫu», email @example.test.
// Giao thức Chat chốt 03:06 15/12: { secret, items: [{ to, name, link, kind }] }, khoá ở Script Property SECRET.
import { createHmac, randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { runInNewContext } from 'node:vm';
import { beforeEach, describe, expect, it } from 'vitest';

type Reply = { ok: boolean; sent: number; failed: number; failed_index?: number[]; error?: string };
type Mail = { to: string; subject: string; body: string; htmlBody: string; noReply?: boolean };
const KEY = 'khoa-thu-nghiem-0123456789';
const PREFIX = 'https://hmt.example.test/dat-mat-khau';
const PROPS = { SECRET: KEY, HMT_LINK_PREFIXES: PREFIX };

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
      // Giả đúng hợp đồng: chỉ ký UTF-8 khi được nói rõ; không nói thì Latin-1 (làm hỏng chữ có dấu) để bài kiểm bắt lỗi.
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
  const send = (body: unknown): Reply =>
    JSON.parse(
      (ctx.doPost as (e: unknown) => { text: string })({
        postData: { contents: typeof body === 'string' ? body : JSON.stringify(body) },
      }).text,
    ) as Reply;
  return { send, sentMails, logs };
}

const item = {
  to: 'mau@example.test',
  name: 'Nguyễn Văn Mẫu',
  link: `${PREFIX}?token_hash=abc&type=recovery`,
  kind: 'MOI',
};
/** Cách đơn giản (chỉ khi bật ALLOW_SIMPLE_SECRET). */
const call = (items: unknown, secret: string | undefined = KEY) => ({ secret, items });
const SIMPLE = { ...PROPS, ALLOW_SIMPLE_SECRET: '1' };

type Opts = { key?: string; ts?: number; nonce?: string; hours?: number; badSig?: boolean };
/** Dựng thân đã ký HMAC như Edge Function (cách chính thức). */
function signed(items: unknown, o: Opts = {}) {
  const itemsRaw = typeof items === 'string' ? items : JSON.stringify(items);
  const ts = o.ts ?? Date.now();
  const nonce = o.nonce ?? randomUUID();
  const hours = o.hours ?? 24;
  const sig = createHmac('sha256', o.key ?? KEY)
    .update(`${ts}.${nonce}.${itemsRaw}.${hours}`)
    .digest('hex');
  return {
    items_raw: itemsRaw,
    expires_hours: hours,
    ts,
    nonce,
    sig: o.badSig ? sig.replace(/.$/, sig.endsWith('0') ? '1' : '0') : sig,
  };
}

describe('Bộ gửi email HMT · cách đơn giản (khoá trong thân, chỉ khi bật)', () => {
  let env: ReturnType<typeof load>;
  beforeEach(() => {
    env = load(SIMPLE);
  });

  it('khoá đúng: gửi một thư có tên, liên kết, hạn, dòng «bỏ qua thư này»', () => {
    const r = env.send(call([item]));
    expect(r).toMatchObject({ ok: true, sent: 1, failed: 0 });
    const m = env.sentMails[0]!;
    expect(m.to).toBe(item.to);
    expect(m.subject).toBe('HMT: đặt mật khẩu cho tài khoản của bạn');
    expect(m.body).toContain('Nguyễn Văn Mẫu');
    expect(m.body).toContain(item.link);
    expect(m.body).toContain('24 giờ');
    expect(m.body).toContain('hãy bỏ qua thư này');
  });

  it('kind DAT_LAI: thư nói đặt lại mật khẩu', () => {
    env.send(call([{ ...item, kind: 'DAT_LAI' }]));
    expect(env.sentMails[0]!.subject).toBe('HMT: đặt lại mật khẩu');
    expect(env.sentMails[0]!.body).toContain('đặt lại mật khẩu');
  });

  it('hạn liên kết lấy ở Script Property LINK_EXPIRES_HOURS', () => {
    const e = load({ ...SIMPLE, LINK_EXPIRES_HOURS: '12' });
    e.send(call([item]));
    expect(e.sentMails[0]!.body).toContain('12 giờ');
  });

  it('sai khoá, thiếu khoá, khoá gần đúng: không gửi, trả KEY', () => {
    expect(env.send(call([item], 'sai')).error).toBe('KEY');
    expect(env.send({ items: [item] }).error).toBe('KEY');
    expect(env.send(call([item], KEY.slice(0, -1))).error).toBe('KEY');
    expect(env.send(call([item], `${KEY}x`)).error).toBe('KEY');
    expect(env.sentMails).toHaveLength(0);
  });

  it('chưa đặt khoá trong Script Properties: từ chối hết kể cả khoá rỗng', () => {
    const open = load({ HMT_LINK_PREFIXES: PREFIX, ALLOW_SIMPLE_SECRET: '1' });
    expect(open.send(call([item], '')).error).toBe('KEY');
    expect(open.sentMails).toHaveLength(0);
  });

  it('liên kết ngoài tiền tố cho phép, http, hoặc có ký tự lạ: chặn, không gửi ai', () => {
    for (const link of [
      'https://xau.example.test/x',
      'http://hmt.example.test/dat-mat-khau',
      `${PREFIX}"><script>`,
    ]) {
      expect(env.send(call([item, { ...item, link }])).error).toBe('LINK');
    }
    expect(env.sentMails).toHaveLength(0);
  });

  it('chưa khai tiền tố liên kết: chặn mọi liên kết', () => {
    expect(load({ SECRET: KEY, ALLOW_SIMPLE_SECRET: '1' }).send(call([item])).error).toBe('LINK');
  });

  it('email sai dạng, kind lạ: chặn; một dòng sai thì không gửi dòng nào', () => {
    expect(env.send(call([item, { ...item, to: 'khong-phai-email' }])).error).toBe('EMAIL');
    expect(env.send(call([item, { ...item, kind: 'KHAC' }])).error).toBe('KIND');
    expect(env.sentMails).toHaveLength(0);
  });

  it('quá hạn mức ngày: trả QUOTA, không gửi', () => {
    const low = load(SIMPLE, 1);
    expect(low.send(call([item, item])).error).toBe('QUOTA');
    expect(low.sentMails).toHaveLength(0);
  });

  it('thân hỏng, rỗng, quá nhiều người: trả BODY', () => {
    expect(env.send('không phải json').error).toBe('BODY');
    expect(env.send(call([])).error).toBe('BODY');
    expect(env.send(call(Array.from({ length: 51 }, () => item))).error).toBe('BODY');
  });

  it('tên có mã HTML bị thoát trong phần HTML', () => {
    env.send(call([{ ...item, name: '<b>x</b>' }]));
    expect(env.sentMails[0]!.htmlBody).toContain('&lt;b&gt;x&lt;/b&gt;');
  });

  it('nhật ký không chứa email, tên, liên kết hay khoá', () => {
    env.send(call([item]));
    env.send(call([item], 'khoa-sai-xyz'));
    const all = env.logs.join('\n');
    for (const secret of [item.to, item.name, item.link, KEY, 'khoa-sai-xyz'])
      expect(all).not.toContain(secret);
    expect(all).toContain('so_nguoi=1');
  });

  it('noReply mặc định TẮT (Gmail thường không dùng được), bật khi HMT_NO_REPLY=1', () => {
    env.send(call([item]));
    expect(env.sentMails[0]!.noReply).toBeUndefined();
    const ws = load({ ...SIMPLE, HMT_NO_REPLY: '1' });
    ws.send(call([item]));
    expect(ws.sentMails[0]!.noReply).toBe(true);
  });

  it('gửi lỗi một phần: trả vị trí dòng lỗi, không trả email', () => {
    const bad = 'loi@example.test';
    const part = load(SIMPLE, 100, [bad]);
    const r = part.send(call([item, { ...item, to: bad }, item]));
    expect(r).toMatchObject({ ok: false, sent: 2, failed: 1, failed_index: [1], error: 'MAIL' });
    expect(JSON.stringify(r)).not.toContain(bad);
  });
});

describe('Bộ gửi email HMT · ký HMAC (cách chính thức)', () => {
  let env: ReturnType<typeof load>;
  beforeEach(() => {
    env = load(PROPS);
  });

  it('chữ ký đúng, tên có dấu: gửi một thư', () => {
    const r = env.send(signed([item], { hours: 12 }));
    expect(r).toMatchObject({ ok: true, sent: 1, failed: 0 });
    expect(env.sentMails[0]!.body).toContain('Nguyễn Văn Mẫu');
    expect(env.sentMails[0]!.body).toContain('12 giờ');
  });

  it('nhận cả trường email cũ thay cho to', () => {
    const { to, ...rest } = item;
    expect(env.send(signed([{ ...rest, email: to }])).ok).toBe(true);
  });

  it('sai chữ ký, khoá khác, thiếu trường: không gửi, trả KEY', () => {
    expect(env.send(signed([item], { badSig: true })).error).toBe('KEY');
    expect(env.send(signed([item], { key: 'khoa-khac' })).error).toBe('KEY');
    expect(env.send({ items_raw: '[]', sig: 'x' }).error).toBe('KEY');
    expect(env.sentMails).toHaveLength(0);
  });

  it('đổi người nhận sau khi ký: chữ ký không khớp', () => {
    const body = signed([item]);
    body.items_raw = JSON.stringify([{ ...item, to: 'ke-xau@example.test' }]);
    expect(env.send(body).error).toBe('KEY');
    expect(env.sentMails).toHaveLength(0);
  });

  it('lệch giờ quá 5 phút: chặn; trong 5 phút: nhận', () => {
    expect(env.send(signed([item], { ts: Date.now() - 6 * 60 * 1000 })).error).toBe('KEY');
    expect(env.send(signed([item], { ts: Date.now() + 6 * 60 * 1000 })).error).toBe('KEY');
    expect(env.send(signed([item], { ts: Date.now() - 4 * 60 * 1000 })).ok).toBe(true);
  });

  it('phát lại cùng lời gọi (nonce đã thấy): lần hai bị chặn', () => {
    const body = signed([item]);
    expect(env.send(body).ok).toBe(true);
    expect(env.send(body).error).toBe('KEY');
    expect(env.sentMails).toHaveLength(1);
  });

  it('cách đơn giản bị TẮT mặc định: gửi khoá trong thân thì từ chối', () => {
    expect(env.send(call([item])).error).toBe('KEY');
    expect(env.sentMails).toHaveLength(0);
  });

  it('items_raw không phải JSON: trả BODY; liên kết lạ vẫn bị chặn', () => {
    expect(env.send(signed('không phải json')).error).toBe('BODY');
    expect(env.send(signed([{ ...item, link: 'https://xau.example.test/x' }])).error).toBe('LINK');
  });

  it('nhật ký không chứa chữ ký, email, tên, liên kết', () => {
    const body = signed([item]);
    env.send(body);
    const all = env.logs.join('\n');
    for (const secret of [body.sig, item.to, item.name, item.link, KEY])
      expect(all).not.toContain(secret);
  });
});
