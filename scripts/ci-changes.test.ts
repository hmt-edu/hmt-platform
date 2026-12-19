import { execFileSync } from 'node:child_process';
import { chmodSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, describe, expect, it, vi } from 'vitest';

// Bước "Chọn phần CI cần chạy" của ci.yml (Đ281): mọi lỗi thì chạy đủ (full=true, ui=true, e2e=true). Dùng `gh` giả, không gọi mạng.
// Mỗi bài chạy bash thật; khi cả bộ test chạy song song trên máy bận, 5 giây mặc định không đủ (trượt chập chờn 06/11): nới riêng cho file này.
vi.setConfig({ testTimeout: 30_000 });
const dirs: string[] = [];
afterEach(() => {
  while (dirs.length > 0) rmSync(dirs.pop() ?? '', { recursive: true, force: true });
});

function run(ghScript: string, env: Record<string, string> = {}): string {
  const dir = mkdtempSync(join(tmpdir(), 'hmt-gh-'));
  dirs.push(dir);
  const gh = join(dir, 'gh');
  writeFileSync(gh, `#!/usr/bin/env bash\n${ghScript}\n`);
  chmodSync(gh, 0o755);
  return execFileSync('bash', ['scripts/ci-changes.sh'], {
    encoding: 'utf8',
    env: {
      ...process.env,
      PATH: `${dir}:${process.env.PATH ?? ''}`,
      EVENT_NAME: 'pull_request',
      REPO: 'hmt/hmt-platform',
      PR_NUMBER: '1',
      GITHUB_OUTPUT: '',
      ...env,
    },
  }).trim();
}

describe('scripts/ci-changes.sh (bước chọn phần CI)', () => {
  it('PR chỉ đổi deploy/: bỏ DB + Playwright và bản xem trước', () => {
    expect(run(`printf 'deploy/README.md\\ndeploy/.github/workflows/backup.yml\\n'`)).toBe(
      'full=false\nui=false\ne2e=false\nblocking=',
    );
  });

  it('PR đổi src/ không đụng tiền: chạy DB, cần bản xem trước (khi có nhãn), bỏ Playwright (Q-21)', () => {
    expect(run(`printf 'deploy/README.md\\nsrc/a.tsx\\n'`)).toBe(
      'full=true\nui=true\ne2e=false\nblocking=crm,gv,hoc',
    );
  });

  it('PR đổi màn đơn hàng hoặc phiếu thu (đụng tiền): chạy cả Playwright (Q-21)', () => {
    expect(run(`printf 'src/pages/don-hang/OrderRecordPage.tsx\\n'`)).toBe(
      'full=true\nui=true\ne2e=true\nblocking=crm',
    );
    expect(run(`printf 'src/pages/phieu-thu/ReceiptListPage.tsx\\n'`)).toBe(
      'full=true\nui=true\ne2e=true\nblocking=crm',
    );
  });

  it('gh lỗi (không lấy được danh sách file): chạy đủ, cả bản xem trước', () => {
    expect(run('exit 1')).toBe('full=true\nui=true\ne2e=true\nblocking=crm,gv,hoc');
  });

  it('gh thành công nhưng danh sách trống: chạy đủ, cả bản xem trước', () => {
    expect(run('exit 0')).toBe('full=true\nui=true\ne2e=true\nblocking=crm,gv,hoc');
  });

  it('PR có migration: chạy DB và Playwright (Q-21)', () => {
    expect(
      run(
        `printf 'supabase/migrations/20261105000071_x.sql\\nsupabase/tests/database/062_x.test.sql\\ndocs/a.md\\n'`,
      ),
    ).toBe('full=true\nui=false\ne2e=true\nblocking=crm,gv,hoc');
  });

  it('PR chỉ đổi Edge Function hoặc seed (không migration, không đụng tiền): chạy DB, bỏ Playwright (Q-21)', () => {
    expect(run(`printf 'supabase/seed.sql\\n'`)).toBe(
      'full=true\nui=false\ne2e=false\nblocking=crm,gv,hoc',
    );
    expect(run(`printf 'supabase/functions/login/index.ts\\n'`)).toBe(
      'full=true\nui=false\ne2e=false\nblocking=crm,gv,hoc',
    );
  });

  it('nhãn full-ci buộc chạy đủ, kể cả khi chỉ đổi migration', () => {
    const gh = `case "$*" in *labels*) echo full-ci;; *) printf 'supabase/migrations/x.sql\\n';; esac`;
    expect(run(gh)).toBe('full=true\nui=true\ne2e=true\nblocking=crm,gv,hoc');
  });

  it('nhãn full-ci ép chạy Playwright cả khi PR chỉ đổi giao diện không đụng tiền', () => {
    const gh = `case "$*" in *labels*) echo full-ci;; *) printf 'src/pages/lead/a.tsx\\n';; esac`;
    expect(run(gh)).toBe('full=true\nui=true\ne2e=true\nblocking=crm');
  });

  it('nhãn khác không ép chạy đủ', () => {
    const gh = `case "$*" in *labels*) echo bug;; *) printf 'src/pages/lead/a.tsx\\n';; esac`;
    expect(run(gh)).toBe('full=true\nui=true\ne2e=false\nblocking=crm');
  });

  it('chạy tay (không phải pull_request): chạy đủ', () => {
    expect(run(`printf 'deploy/README.md\\n'`, { EVENT_NAME: 'workflow_dispatch' })).toBe(
      'full=true\nui=true\ne2e=true\nblocking=crm,gv,hoc',
    );
  });
});
