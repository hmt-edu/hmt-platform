// E-23-39: tài khoản tập theo cơ sở lấy từ danh sách cơ sở, không viết cứng.
import { describe, expect, it } from 'vitest';
import { SEED_USERS, buildPracticeUsers, buildTestBranchTwins } from './seed-users';

const branches = [
  { code: 'CS1', is_office: false },
  { code: 'CS3', is_office: true },
  { code: 'CS5', is_office: false },
];

describe('buildPracticeUsers', () => {
  const users = buildPracticeUsers(branches);

  it('mỗi cơ sở dạy học có 1 quản lý, 3 tư vấn tuyển sinh, 3 CSKH, 3 vận hành; văn phòng không có', () => {
    for (const code of ['CS1', 'CS5']) {
      const of = users.filter((u) => u.branch === code);
      expect(of.filter((u) => u.roles[0] === 'BRANCH_MANAGER')).toHaveLength(1);
      expect(of.filter((u) => u.roles[0] === 'SALES')).toHaveLength(3);
      expect(of.filter((u) => u.key.startsWith('cskh'))).toHaveLength(3);
      expect(of.filter((u) => u.key.startsWith('vh'))).toHaveLength(3);
      expect(of.filter((u) => u.roles[0] === 'TEACHER')).toHaveLength(3);
    }
    expect(users.filter((u) => u.branch === 'CS3').map((u) => u.key)).toEqual([
      'ketoan.tap',
      'mkt.tap',
      'bgd.tap',
    ]);
  });

  it('toàn hệ thống có đúng 1 Kế toán, 1 Trưởng nhóm Marketing, 1 Admin; tên đăng nhập không trùng', () => {
    expect(users.filter((u) => u.roles[0] === 'ACCOUNTANT')).toHaveLength(1);
    expect(users.filter((u) => u.roles[0] === 'MARKETING_MANAGER')).toHaveLength(1);
    expect(users.filter((u) => u.roles[0] === 'ADMIN')).toHaveLength(1);
    expect(new Set(users.map((u) => u.key)).size).toBe(users.length);
  });

  it('thêm cơ sở mới thì có thêm tài khoản (không viết cứng cơ sở); tên giả rõ ràng', () => {
    const more = buildPracticeUsers([...branches, { code: 'CS7', is_office: false }]);
    expect(more.length - users.length).toBe(13);
    expect(users.every((u) => u.name.endsWith('(giả)'))).toBe(true);
  });

  it('mọi tài khoản tập đánh dấu practice (dùng mật khẩu riêng), tài khoản thử của Tester thì không', () => {
    expect(users.every((u) => u.practice === true)).toBe(true);
    expect(SEED_USERS.some((u) => u.practice)).toBe(false);
  });

  it('không đụng tên đăng nhập của tài khoản e2e hiện có', () => {
    const existing = new Set(SEED_USERS.map((u) => u.key));
    expect(users.some((u) => existing.has(u.key))).toBe(false);
  });
});

describe('buildTestBranchTwins (16.3: tài khoản thử .cs9 ở cơ sở thử nghiệm CS9)', () => {
  const twins = buildTestBranchTwins(SEED_USERS);

  it('mỗi tài khoản thử .cs5 có một bản .cs9 gắn CS9, cùng vai trò', () => {
    const gv = twins.find((u) => u.key === 'gv.cs9');
    expect(gv).toMatchObject({ branch: 'CS9', roles: ['TEACHER'], name: 'Giáo viên CS9 (giả)' });
    expect(twins.find((u) => u.key === 'truongcs.cs9')?.roles).toEqual(['BRANCH_MANAGER']);
    expect(twins.find((u) => u.key === 'sale.cs9')?.roles).toEqual(['SALES']);
    expect(twins.every((u) => u.branch === 'CS9' && u.key.endsWith('.cs9'))).toBe(true);
  });

  it('giữ nguyên tài khoản .cs5; không sao học sinh hay tài khoản cơ sở khác', () => {
    expect(SEED_USERS.find((u) => u.key === 'gv.cs5')?.branch).toBe('CS5');
    expect(twins.some((u) => u.student)).toBe(false);
    expect(twins.some((u) => u.key.startsWith('truongcs.cs1') || u.key === 'mkt.cs3')).toBe(false);
  });

  it('tên đăng nhập không trùng với tài khoản có sẵn', () => {
    const existing = new Set(SEED_USERS.map((u) => u.key));
    expect(twins.some((u) => existing.has(u.key))).toBe(false);
    expect(new Set(twins.map((u) => u.key)).size).toBe(twins.length);
  });
});
