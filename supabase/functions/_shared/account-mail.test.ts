import { describe, expect, it } from 'vitest';
import { buildSetPasswordLink, type MailDeps, type OutboxItem, parseMailReply, QUOTA_RETRY_MINUTES, runOutbox } from './account-mail.ts';

const item = (n: number): OutboxItem => ({ id: `id${n}`, user_id: `u${n}`, email: `a${n}@x.test`, name: `Tên ${n}`, kind: 'MOI' });

function makeDeps(items: OutboxItem[], send: MailDeps['send'], token: MailDeps['makeTokenHash'] = async () => 'tok') {
  const finished: { id: string; ok: boolean; code: string | null; retry?: number }[] = [];
  const sentLinks: string[] = [];
  const deps: MailDeps = {
    claim: async () => items,
    makeTokenHash: token,
    send: async (m) => {
      sentLinks.push(m.link);
      return send(m);
    },
    finish: async (id, ok, code, retry) => {
      finished.push({ id, ok, code, retry });
    },
  };
  return { deps, finished, sentLinks };
}

describe('liên kết đặt mật khẩu', () => {
  it('trỏ về màn của mình, kèm mã, bỏ dấu / thừa, mã được mã hoá an toàn', () => {
    expect(buildSetPasswordLink('https://app.example/', 'a b+c')).toBe('https://app.example/dat-mat-khau?token_hash=a%20b%2Bc&type=recovery');
  });
});

describe('đọc trả lời của Apps Script', () => {
  it('ok và không có dòng lỗi: thành công', () => {
    expect(parseMailReply(200, { ok: true, sent: 1, failed_index: [] })).toEqual({ ok: true });
  });
  it('có failed_index thì là lỗi dù ok', () => {
    expect(parseMailReply(200, { ok: true, sent: 0, failed_index: [0] })).toEqual({ ok: false, code: 'TRA_LOI' });
  });
  it('mã lỗi ngắn được giữ; câu lạ hoặc thân rỗng thành TRA_LOI (không chép nội dung lạ vào DB)', () => {
    expect(parseMailReply(200, { ok: false, error: 'QUOTA' })).toEqual({ ok: false, code: 'QUOTA' });
    expect(parseMailReply(200, { ok: false, error: 'email a@b.c sai' })).toEqual({ ok: false, code: 'TRA_LOI' });
    expect(parseMailReply(500, null)).toEqual({ ok: false, code: 'TRA_LOI' });
  });
});

describe('gửi thư đến hạn', () => {
  it('gửi được: ghi thành công, liên kết mỗi người một mã, không lộ gì trong tóm tắt', async () => {
    const { deps, finished, sentLinks } = makeDeps([item(1), item(2)], async () => ({ ok: true }));
    const summary = await runOutbox(deps, 'https://app.example');
    expect(summary).toEqual({ claimed: 2, sent: 2, failed: 0, deferred: 0 });
    expect(finished.map((f) => [f.id, f.ok])).toEqual([['id1', true], ['id2', true]]);
    expect(sentLinks[0]).toContain('/dat-mat-khau?token_hash=tok');
    expect(JSON.stringify(summary)).not.toMatch(/@|tok/);
  });
  it('một thư lỗi không làm hỏng thư khác', async () => {
    const { deps, finished } = makeDeps([item(1), item(2)], async (m) => (m.to === 'a1@x.test' ? { ok: false, code: 'MAIL' } : { ok: true }));
    const summary = await runOutbox(deps, 'https://app.example');
    expect(summary).toMatchObject({ sent: 1, failed: 1 });
    expect(finished[0]).toMatchObject({ id: 'id1', ok: false, code: 'MAIL' });
    expect(finished[1]).toMatchObject({ id: 'id2', ok: true });
  });
  it('lỗi mạng khi gọi Apps Script: ghi mã MANG để thử lại', async () => {
    const { deps, finished } = makeDeps([item(1)], async () => {
      throw new Error('mạng');
    });
    await runOutbox(deps, 'https://app.example');
    expect(finished[0]).toMatchObject({ ok: false, code: 'MANG' });
  });
  it('không sinh được mã đặt mật khẩu: không gọi Apps Script, ghi lỗi LIEN_KET', async () => {
    const { deps, finished, sentLinks } = makeDeps([item(1)], async () => ({ ok: true }), async () => null);
    await runOutbox(deps, 'https://app.example');
    expect(sentLinks).toHaveLength(0);
    expect(finished[0]).toMatchObject({ ok: false, code: 'LIEN_KET' });
  });
  it('hết hạn mức ngày: dừng gọi, các thư còn lại hẹn sang ngày sau', async () => {
    const { deps, finished, sentLinks } = makeDeps([item(1), item(2), item(3)], async () => ({ ok: false, code: 'QUOTA' }));
    const summary = await runOutbox(deps, 'https://app.example');
    expect(sentLinks).toHaveLength(1);
    expect(summary).toMatchObject({ sent: 0, deferred: 3 });
    expect(finished.every((f) => f.code === 'QUOTA' && f.retry === QUOTA_RETRY_MINUTES)).toBe(true);
  });
});
