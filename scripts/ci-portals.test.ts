import { execFileSync } from 'node:child_process';
import { readdirSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import {
  blockingPortals,
  PORTALS,
  readImporters,
  SHARED_SPECS,
  specGroup,
  specsOfGroup,
} from './ci-portals';

const importers = readImporters();
const blocking = (...files: string[]) => blockingPortals(files, importers);

describe('chia Playwright theo cổng (L-14)', () => {
  it('mỗi bài thuộc đúng một nhóm, không bài nào bị bỏ', () => {
    const all = readdirSync('e2e').filter((f) => f.endsWith('.spec.ts'));
    const grouped = [...PORTALS, 'chung' as const].flatMap((g) => specsOfGroup(g));
    expect(grouped.sort()).toEqual(all.map((f) => `e2e/${f}`).sort());
  });

  it('danh sách bài dùng chung không trỏ tới tệp đã xoá hay đổi tên', () => {
    const all = readdirSync('e2e');
    expect(SHARED_SPECS.filter((n) => !all.includes(`${n}.spec.ts`))).toEqual([]);
  });

  it('nhóm theo tên tệp', () => {
    expect(specGroup('gv-noi-dung.spec.ts')).toBe('gv');
    expect(specGroup('hoc-nop-bai.spec.ts')).toBe('hoc');
    expect(specGroup('cong-phu-huynh.spec.ts')).toBe('hoc');
    expect(specGroup('co-hoi.spec.ts')).toBe('crm');
    expect(specGroup('smoke.spec.ts')).toBe('chung');
  });

  it('PR chỉ đụng màn một cổng: chỉ cổng đó phải xanh', () => {
    expect(blocking('src/pages/co-hoi/OpportunityListPage.tsx')).toEqual(['crm']);
    expect(blocking('src/pages/gv/TeacherTicketsPage.tsx')).toEqual(['gv']);
    expect(blocking('src/pages/ph/ParentHomePage.tsx')).toEqual(['hoc']);
    expect(blocking('e2e/gv-ticket.spec.ts', 'docs/a.md')).toEqual(['gv']);
  });

  it('mã của cổng này được cổng khác dùng lại thì cả hai phải xanh', () => {
    expect(blocking('src/pages/gv/review.ts')).toEqual(['crm', 'gv']);
    // CRM dùng ReviewGradingPage, màn này lại dùng scheduleLogic: đi gián tiếp cũng tính.
    expect(blocking('src/pages/gv/scheduleLogic.ts')).toEqual(['crm', 'gv', 'hoc']);
    expect(blocking('src/pages/lead/csv.ts')).toContain('gv');
  });

  it('phần dùng chung, migration, cấu hình, tệp lạ hoặc không có danh sách: chặn đủ ba cổng', () => {
    for (const file of [
      'src/ui/Chatter.tsx',
      'src/lib/format.ts',
      'src/app/routes.tsx',
      'supabase/migrations/x.sql',
      'supabase/seed.sql',
      'e2e/helpers.ts',
      'e2e/smoke.spec.ts',
      '.github/workflows/ci.yml',
      'package.json',
    ])
      expect(blocking(file)).toEqual([...PORTALS]);
    expect(blocking()).toEqual([...PORTALS]);
  });

  it('chỉ tài liệu, pgTAP, bài Vitest: không cổng nào bị chặn vì Playwright', () => {
    expect(blocking('docs/a.md', 'supabase/tests/database/a.test.sql')).toEqual([]);
  });

  it('chạy như lệnh: in đường dẫn bài của nhóm', () => {
    const out = execFileSync('node', ['scripts/ci-portals.ts', 'hoc'], { encoding: 'utf8' });
    expect(out.trim().split('\n')).toEqual(specsOfGroup('hoc'));
  });
});
