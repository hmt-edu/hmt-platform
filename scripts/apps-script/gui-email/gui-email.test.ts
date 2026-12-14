// Kiểm bộ gửi email Apps Script (A-1512-MAIL-GAS) bằng MailApp giả trong vm. Dữ liệu giả: tên «Mẫu», email @example.test.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { runInNewContext } from 'node:vm';
import { beforeEach, describe, expect, it } from 'vitest';

type Reply = { ok: boolean; sent: number; failed: number; failed_index?: number[]; error?: string };
const KEY = 'khoa-thu-nghiem-0123456789';
const PREFIX = 'https://hmt.example.test/dat-mat-khau';

function load(props: Record<string, string>, quota = 100, failFor: string[] = []) {
  const sentMails: {
    to: string;
    subject: string;
    body: string;
    htmlBody: string;
    noReply?: boolean;
  }[] = [];
  const logs: string[] = [];
  const ctx: Record<string, unknown> = {
    PropertiesService: {
      getScriptProperties: () => ({ getProperty: (k: string) => props[k] ?? null }),
    },
    MailApp: {
      getRemainingDailyQuota: () => quota,
      sendEmail: (m: (typeof sentMails)[number]) => {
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
  const post = (body: unknown): Reply =>
    JSON.parse(
      (ctx.doPost as (e: unknown) => { text: string })({
        postData: { contents: typeof body === 'string' ? body : JSON.stringify(body) },
      }).text,
    ) as Reply;
  return { post, sentMails, logs };
}
const item = { email: 'mau@example.test', name: 'Mẫu A', link: `${PREFIX}?t=abc` };

describe('Bộ gửi email HMT', () => {
  let env: ReturnType<typeof load>;
  beforeEach(() => {
    env = load({ HMT_MAIL_KEY: KEY, HMT_LINK_PREFIXES: PREFIX });
  });

  it('khoá đúng: gửi một thư, có tên, liên kết, hạn, dòng «bỏ qua thư này»', () => {
    const r = env.post({ key: KEY, items: [item], expires_hours: 12 });
    expect(r).toMatchObject({ ok: true, sent: 1, failed: 0 });
    const m = env.sentMails[0]!;
    expect(m.to).toBe(item.email);
    expect(m.body).toContain('Mẫu A');
    expect(m.body).toContain(item.link);
    expect(m.body).toContain('12 giờ');
    expect(m.body).toContain('hãy bỏ qua thư này');
  });

  it('sai khoá, thiếu khoá: không gửi, trả KEY', () => {
    expect(env.post({ key: 'sai', items: [item] }).error).toBe('KEY');
    expect(env.post({ items: [item] }).error).toBe('KEY');
    expect(env.sentMails).toHaveLength(0);
  });

  it('chưa đặt khoá trong Script Properties: từ chối hết kể cả khoá rỗng', () => {
    const open = load({ HMT_LINK_PREFIXES: PREFIX });
    expect(open.post({ key: '', items: [item] }).error).toBe('KEY');
    expect(open.sentMails).toHaveLength(0);
  });

  it('liên kết ngoài tiền tố cho phép, http, hoặc có ký tự lạ: chặn, không gửi ai', () => {
    for (const link of [
      'https://xau.example.test/x',
      'http://hmt.example.test/dat-mat-khau',
      `${PREFIX}"><script>`,
    ]) {
      expect(env.post({ key: KEY, items: [item, { ...item, link }] }).error).toBe('LINK');
    }
    expect(env.sentMails).toHaveLength(0);
  });

  it('chưa khai tiền tố liên kết: chặn mọi liên kết', () => {
    const none = load({ HMT_MAIL_KEY: KEY });
    expect(none.post({ key: KEY, items: [item] }).error).toBe('LINK');
  });

  it('email sai dạng: chặn; một dòng sai thì không gửi dòng nào', () => {
    expect(
      env.post({ key: KEY, items: [item, { ...item, email: 'khong-phai-email' }] }).error,
    ).toBe('EMAIL');
    expect(env.sentMails).toHaveLength(0);
  });

  it('quá hạn mức ngày: trả QUOTA, không gửi', () => {
    const low = load({ HMT_MAIL_KEY: KEY, HMT_LINK_PREFIXES: PREFIX }, 1);
    expect(low.post({ key: KEY, items: [item, item] }).error).toBe('QUOTA');
    expect(low.sentMails).toHaveLength(0);
  });

  it('thân lời gọi hỏng, rỗng, quá nhiều người: trả BODY', () => {
    expect(env.post('không phải json').error).toBe('BODY');
    expect(env.post({ key: KEY, items: [] }).error).toBe('BODY');
    expect(env.post({ key: KEY, items: Array.from({ length: 51 }, () => item) }).error).toBe(
      'BODY',
    );
  });

  it('tên có mã HTML bị thoát trong phần HTML', () => {
    env.post({ key: KEY, items: [{ ...item, name: '<b>x</b>' }] });
    expect(env.sentMails[0]!.htmlBody).toContain('&lt;b&gt;x&lt;/b&gt;');
  });

  it('nhật ký không chứa email, tên, liên kết hay khoá', () => {
    env.post({ key: KEY, items: [item] });
    env.post({ key: 'sai', items: [item] });
    const all = env.logs.join('\n');
    for (const secret of [item.email, 'Mẫu A', item.link, KEY, 'sai'])
      expect(all).not.toContain(secret);
    expect(all).toContain('so_nguoi=1');
  });

  it('noReply mặc định TẮT (Gmail thường không dùng được), bật khi HMT_NO_REPLY=1', () => {
    env.post({ key: KEY, items: [item] });
    expect(env.sentMails[0]!.noReply).toBeUndefined();
    const ws = load({ HMT_MAIL_KEY: KEY, HMT_LINK_PREFIXES: PREFIX, HMT_NO_REPLY: '1' });
    ws.post({ key: KEY, items: [item] });
    expect(ws.sentMails[0]!.noReply).toBe(true);
  });

  it('gửi lỗi một phần: trả vị trí dòng lỗi, không trả email', () => {
    const bad = 'loi@example.test';
    const part = load({ HMT_MAIL_KEY: KEY, HMT_LINK_PREFIXES: PREFIX }, 100, [bad]);
    const r = part.post({ key: KEY, items: [item, { ...item, email: bad }, item] });
    expect(r).toMatchObject({ ok: false, sent: 2, failed: 1, failed_index: [1], error: 'MAIL' });
    expect(JSON.stringify(r)).not.toContain(bad);
  });
});
