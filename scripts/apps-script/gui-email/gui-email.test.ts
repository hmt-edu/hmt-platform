// Kiểm bộ gửi email Apps Script (A-1512-MAIL-GAS) bằng MailApp giả trong vm. Dữ liệu giả: tên «Mẫu», email @example.test.
// Giao thức Chat chốt 03:06 15/12: { secret, items: [{ to, name, link, kind }] }, khoá ở Script Property SECRET.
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
  const ctx: Record<string, unknown> = {
    PropertiesService: {
      getScriptProperties: () => ({ getProperty: (k: string) => props[k] ?? null }),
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
const call = (items: unknown, secret: string | undefined = KEY) => ({ secret, items });

describe('Bộ gửi email HMT', () => {
  let env: ReturnType<typeof load>;
  beforeEach(() => {
    env = load(PROPS);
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
    const e = load({ ...PROPS, LINK_EXPIRES_HOURS: '12' });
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
    const open = load({ HMT_LINK_PREFIXES: PREFIX });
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
    expect(load({ SECRET: KEY }).send(call([item])).error).toBe('LINK');
  });

  it('email sai dạng, kind lạ: chặn; một dòng sai thì không gửi dòng nào', () => {
    expect(env.send(call([item, { ...item, to: 'khong-phai-email' }])).error).toBe('EMAIL');
    expect(env.send(call([item, { ...item, kind: 'KHAC' }])).error).toBe('KIND');
    expect(env.sentMails).toHaveLength(0);
  });

  it('quá hạn mức ngày: trả QUOTA, không gửi', () => {
    const low = load(PROPS, 1);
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
    const ws = load({ ...PROPS, HMT_NO_REPLY: '1' });
    ws.send(call([item]));
    expect(ws.sentMails[0]!.noReply).toBe(true);
  });

  it('gửi lỗi một phần: trả vị trí dòng lỗi, không trả email', () => {
    const bad = 'loi@example.test';
    const part = load(PROPS, 100, [bad]);
    const r = part.send(call([item, { ...item, to: bad }, item]));
    expect(r).toMatchObject({ ok: false, sent: 2, failed: 1, failed_index: [1], error: 'MAIL' });
    expect(JSON.stringify(r)).not.toContain(bad);
  });
});
