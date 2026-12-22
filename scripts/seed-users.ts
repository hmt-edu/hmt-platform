// Tạo tài khoản giả cho local, CI và hmt-staging (KHÔNG BAO GIỜ chạy trên bản chạy thật).
// Mỗi vai trò ít nhất một tài khoản, nhân viên ở CS1 và CS5. Chạy lại nhiều lần không nhân đôi.
// Biến môi trường: API_URL, SECRET_KEY (khoá secret của project), DB_URL, SEED_PASSWORD.
// Mật khẩu giả không nằm trong repo: đọc từ SEED_PASSWORD (local: .env.local; staging: GitHub secret).
// SEED_PRACTICE=1 thêm tài khoản TẬP (mật khẩu riêng SEED_PRACTICE_PASSWORD, khác SEED_PASSWORD; thiếu biến này thì KHÔNG tạo tài khoản tập).
// Tài khoản tập chỉ được đặt mật khẩu khi TẠO MỚI (kèm buộc đổi mật khẩu lần đầu để tập bài CH1); các lần deploy sau không đặt lại mật khẩu,
// không bật lại cờ đổi mật khẩu. Muốn đặt lại tất cả trước buổi học: chạy với SEED_PRACTICE_RESET=1.
// SEED_ASSIGN_MANAGERS=1 (chỉ bước triển khai staging đặt): gán sẵn Quản lý trực tiếp (R-HT-06) cho Sale, CSKH giả = Trưởng cơ sở cùng cơ sở, CHỈ khi
// đang để trống (không ghi đè quản lý đã gán tay ở màn Người dùng). Local, CI không đặt biến này vì bài Playwright cần Sale chưa có quản lý.
import pg from 'pg';
import { taiKhoanNguoiDayRieng } from '../e2e/nguoi-day-rieng.ts';

export const SEED_DOMAIN = 'thu.hoamatoan.invalid';

export type SeedUser = {
  key: string;
  name: string;
  branch: string;
  roles: string[];
  locked?: boolean;
  student?: boolean;
  /** Tài khoản TẬP cho đào tạo: mật khẩu riêng (SEED_PRACTICE_PASSWORD), không dùng chung với tài khoản thử của Tester. */
  practice?: boolean;
};

/** Danh sách tài khoản giả: key = phần trước @ (học sinh: mã HS). */
export const SEED_USERS: SeedUser[] = [
  { key: 'admin.cs1', name: 'Quản trị (giả)', branch: 'CS1', roles: ['ADMIN'] },
  // Admin thứ hai cho bài Playwright màn Người dùng (tránh tranh thiết bị hai bước của admin.cs1 với bài đăng nhập).
  { key: 'quantri.cs5', name: 'Quản trị CS5 (giả)', branch: 'CS5', roles: ['ADMIN'] },
  { key: 'truongcs.cs1', name: 'Trưởng CS1 (giả)', branch: 'CS1', roles: ['BRANCH_MANAGER'] },
  { key: 'truongcs.cs5', name: 'Trưởng CS5 (giả)', branch: 'CS5', roles: ['BRANCH_MANAGER'] },
  // Trưởng cơ sở CS2 cho chạy thử nạp CS2 trên thử nghiệm (quản lý cơ sở của dữ liệu nạp, Migrate gom CS2).
  { key: 'truongcs.cs2', name: 'Trưởng CS2 (giả)', branch: 'CS2', roles: ['BRANCH_MANAGER'] },
  { key: 'sale.cs1', name: 'Sale CS1 (giả)', branch: 'CS1', roles: ['SALES'] },
  { key: 'sale.cs5', name: 'Sale CS5 (giả)', branch: 'CS5', roles: ['SALES'] },
  { key: 'cskh.cs1', name: 'CSKH CS1 (giả)', branch: 'CS1', roles: ['CSKH'] },
  { key: 'cskh.cs5', name: 'CSKH CS5 (giả)', branch: 'CS5', roles: ['CSKH'] },
  { key: 'ketoan', name: 'Kế toán (giả)', branch: 'CS1', roles: ['ACCOUNTANT'] },
  // Marketing ở Hội sở: bài Báo cáo Kinh doanh theo vai trò (14.5, R-V2-09 Marketing xem mọi cơ sở).
  { key: 'mkt.cs3', name: 'Marketing (giả)', branch: 'CS3', roles: ['MARKETING'] },
  // Hai tài khoản riêng cho bài Kế toán duyệt phiếu thu (hai bước thiết lập ngay trong bài; không dùng chung với file bài khác để khỏi tranh thiết bị).
  { key: 'ketoan.cs5', name: 'Kế toán CS5 (giả)', branch: 'CS5', roles: ['ACCOUNTANT'] },
  // Kế toán thứ hai CS5 riêng cho bài đường học sinh mới (T4): hai file bài không dùng chung một tài khoản hai bước (tránh tranh thiết bị).
  { key: 'ketoan2.cs5', name: 'Kế toán thứ hai CS5 (giả)', branch: 'CS5', roles: ['ACCOUNTANT'] },
  // Kế toán CS5 thứ ba riêng cho bài đường Sale tích hợp (duong-sale): thiết lập hai bước trong bài xoá thiết bị cũ của CHÍNH tài khoản đó, nên hai file bài chạy song song (hai worker) dùng chung một tài khoản sẽ làm hỏng phiên của nhau.
  { key: 'ketoan3.cs5', name: 'Kế toán thứ ba CS5 (giả)', branch: 'CS5', roles: ['ACCOUNTANT'] },
  // Kế toán CS5 thứ tư riêng cho bài đường Kế toán tích hợp (duong-ke-toan), cùng lý do như ketoan3.cs5.
  { key: 'ketoan4.cs5', name: 'Kế toán thứ tư CS5 (giả)', branch: 'CS5', roles: ['ACCOUNTANT'] },
  { key: 'quantri.cs1', name: 'Quản trị CS1 (giả)', branch: 'CS1', roles: ['ADMIN'] },
  { key: 'gv.cs5', name: 'Giáo viên CS5 (giả)', branch: 'CS5', roles: ['TEACHER'] },
  // Giáo viên thứ hai: giáo viên của buổi "người khác" ở bài Playwright (buổi phải có giáo viên đủ vai trò, F5).
  { key: 'gv2.cs5', name: 'Giáo viên thứ hai CS5 (giả)', branch: 'CS5', roles: ['TEACHER'] },
  { key: 'tg.cs5', name: 'Trợ giảng CS5 (giả)', branch: 'CS5', roles: ['TA'] },
  {
    key: 'kiem.cs5',
    name: 'Trưởng kiêm Sale CS5 (giả)',
    branch: 'CS5',
    roles: ['BRANCH_MANAGER', 'SALES'],
  },
  { key: 'khoa.cs5', name: 'Đã nghỉ việc (giả)', branch: 'CS5', roles: ['SALES'], locked: true },
  { key: 'HS900001', name: 'Học sinh (giả)', branch: 'CS5', roles: ['STUDENT'], student: true },
  // Học sinh thứ hai chỉ cho bài e2e đổi mật khẩu lần đầu đến hết (đổi thật nên không dùng chung với HS900001; seed lại mỗi lần chạy).
];

export type PracticeBranch = { code: string; is_office: boolean };

/** Cơ sở thử nghiệm trên staging (16.3, Chat duyệt 21:14 21/12/2026): CS5 staging nhận dữ liệu THẬT HMT5, tài khoản thử làm ở CS9. */
export const TEST_BRANCH = 'CS9';
const TWIN_SOURCE_BRANCH = 'CS5';

/**
 * Bộ tài khoản thử .cs9 gắn CS9, sao từ các tài khoản thử .cs5 (giữ nguyên .cs5; Chat chốt 21:14 21/12): gv.cs5 → gv.cs9, cùng vai trò,
 * tên đổi CS5 → CS9. Bỏ học sinh (mã HS cấp theo cơ sở). Chỉ dùng khi DB có CS9 (staging), nên local và CI không đổi.
 */
export function buildTestBranchTwins(users: SeedUser[]): SeedUser[] {
  const suffix = `.${TWIN_SOURCE_BRANCH.toLowerCase()}`;
  return users
    .filter((u) => !u.student && u.branch === TWIN_SOURCE_BRANCH && u.key.endsWith(suffix))
    .map((u) => ({
      ...u,
      key: `${u.key.slice(0, -suffix.length)}.${TEST_BRANCH.toLowerCase()}`,
      name: u.name.replaceAll(TWIN_SOURCE_BRANCH, TEST_BRANCH),
      branch: TEST_BRANCH,
    }));
}

/** Số tài khoản tập mỗi cơ sở dạy học: tư vấn tuyển sinh và CSKH (E-23-39). */
const PRACTICE_PER_BRANCH = 3;

/**
 * Tài khoản TẬP cho buổi đào tạo (E-23-39): theo từng cơ sở dạy học (không phải văn phòng) lấy từ DB, không viết cứng danh sách cơ sở.
 * Mỗi cơ sở: 1 Quản lý cơ sở, 3 Tư vấn tuyển sinh, 3 CSKH, 3 Vận hành (tạm vai CSKH), 3 Giáo viên (gvtap1..3; không dùng gv1..gv3 vì gv2.cs5 đã là tài khoản e2e). Toàn hệ thống: 1 Kế toán, 1 Trưởng nhóm Marketing, 1 Ban Giám Đốc (Admin).
 *  * Tên đăng nhập: ql.cs5, tvts1.cs5..tvts3.cs5, cskh1.cs5..cskh3.cs5, vh1.cs5..vh3.cs5, gvtap1.cs5..gvtap3.cs5, ketoan.tap, mkt.tap, bgd.tap. Chạy lại không nhân đôi (khoá theo tên).
 */
export function buildPracticeUsers(branches: PracticeBranch[]): SeedUser[] {
  const teaching = branches.filter((b) => !b.is_office);
  const office = branches.find((b) => b.is_office) ?? branches[0];
  const users: SeedUser[] = [];
  for (const b of teaching) {
    const low = b.code.toLowerCase();
    users.push({
      key: `ql.${low}`,
      name: `Quản lý ${b.code} (giả)`,
      branch: b.code,
      roles: ['BRANCH_MANAGER'],
    });
    for (let i = 1; i <= PRACTICE_PER_BRANCH; i += 1) {
      users.push({
        key: `tvts${i}.${low}`,
        name: `TVTS ${i} ${b.code} (giả)`,
        branch: b.code,
        roles: ['SALES'],
      });
    }
    for (let i = 1; i <= PRACTICE_PER_BRANCH; i += 1) {
      users.push({
        key: `cskh${i}.${low}`,
        name: `CSKH ${i} ${b.code} (giả)`,
        branch: b.code,
        roles: ['CSKH'],
      });
    }
    // Vận hành: chưa có vai riêng, Chat quyết tạm gán vai CSKH («chăm sóc, vận hành lớp») cho đến khi anh quyết tạo vai mới.
    for (let i = 1; i <= PRACTICE_PER_BRANCH; i += 1) {
      users.push({
        key: `vh${i}.${low}`,
        name: `Vận hành ${i} ${b.code} (giả)`,
        branch: b.code,
        roles: ['CSKH'],
      });
    }
    for (let i = 1; i <= PRACTICE_PER_BRANCH; i += 1) {
      users.push({
        key: `gvtap${i}.${low}`,
        name: `Giáo viên tập ${i} ${b.code} (giả)`,
        branch: b.code,
        roles: ['TEACHER'],
      });
    }
  }
  if (office) {
    users.push(
      { key: 'ketoan.tap', name: 'Kế toán tập (giả)', branch: office.code, roles: ['ACCOUNTANT'] },
      {
        key: 'mkt.tap',
        name: 'Trưởng nhóm Marketing tập (giả)',
        branch: office.code,
        roles: ['MARKETING_MANAGER'],
      },
      { key: 'bgd.tap', name: 'Ban Giám Đốc tập (giả)', branch: office.code, roles: ['ADMIN'] },
    );
  }
  return users.map((u) => ({ ...u, practice: true }));
}

/** Quản lý trực tiếp mặc định của Sale, CSKH giả (người → quản lý), theo cơ sở. Dùng khi SEED_ASSIGN_MANAGERS=1. */
export const SEED_MANAGERS: Record<string, string> = {
  'sale.cs1': 'truongcs.cs1',
  'cskh.cs1': 'truongcs.cs1',
  'sale.cs5': 'truongcs.cs5',
  'cskh.cs5': 'truongcs.cs5',
};

/**
 * Có đặt mật khẩu cho tài khoản này ở lượt chạy này không.
 * Tài khoản đã có thì KHÔNG đặt lại (23/12/2026, Chat): đặt mật khẩu qua API quản trị làm Supabase Auth thu hồi mọi phiên của tài khoản,
 * nên mỗi lần deploy staging, ai đang đăng nhập tài khoản thử đều bị thoát (Migrate mất phiên 3 lần đêm 22/12).
 * Đặt lại khi chạy tay: SEED_PASSWORD_RESET=1 (tài khoản thử, học sinh) hoặc SEED_PRACTICE_RESET=1 (tài khoản tập).
 */
export function shouldSetPassword(
  user: SeedUser,
  exists: boolean,
  opts: { resetSeed: boolean; resetPractice: boolean },
): boolean {
  if (!exists) return true;
  return user.practice === true ? opts.resetPractice : opts.resetSeed;
}

export function seedEmail(user: SeedUser): string {
  return user.student
    ? `${user.key.toLowerCase()}@hocsinh.hoamatoan.edu.vn`
    : `${user.key}@${SEED_DOMAIN}`;
}

type AuthBody = {
  id?: string;
  users?: { id: string; email: string }[];
  msg?: string;
  message?: string;
};

async function authAdmin(
  apiUrl: string,
  secretKey: string,
  path: string,
  init: RequestInit = {},
): Promise<AuthBody> {
  const response = await fetch(`${apiUrl}/auth/v1/admin${path}`, {
    ...init,
    headers: {
      apikey: secretKey,
      Authorization: `Bearer ${secretKey}`,
      'Content-Type': 'application/json',
    },
  });
  const body = (await response.json().catch(() => ({}))) as AuthBody;
  if (!response.ok)
    throw new Error(`Supabase Auth ${path}: ${response.status} ${body.msg ?? body.message ?? ''}`);
  return body;
}

async function main() {
  const {
    API_URL,
    SECRET_KEY,
    DB_URL,
    SEED_PASSWORD,
    SEED_PRACTICE_PASSWORD: PRACTICE_PASSWORD,
  } = process.env;
  if (!API_URL || !SECRET_KEY || !DB_URL || !SEED_PASSWORD) {
    throw new Error('Thiếu API_URL, SECRET_KEY, DB_URL hoặc SEED_PASSWORD.');
  }
  if (!(SEED_PASSWORD.length >= 8 && /\p{L}/u.test(SEED_PASSWORD) && /\d/.test(SEED_PASSWORD))) {
    throw new Error('SEED_PASSWORD phải đủ 8 ký tự, có chữ và số.');
  }
  // Chặn chạy nhầm vào bản chạy thật.
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  const marker = await db.query<{ staging: boolean }>(
    "select exists (select from app.holiday where name like '%(thử nghiệm)') as staging",
  );
  if (!marker.rows[0]?.staging) {
    await db.end();
    throw new Error(
      'Không thấy dữ liệu giả (seed.sql) trong DB này: dừng, để không tạo tài khoản giả trên bản chạy thật.',
    );
  }

  const existing = await authAdmin(API_URL, SECRET_KEY, '/users?per_page=1000');
  const byEmail = new Map((existing.users ?? []).map((u) => [u.email, u.id]));

  // Tài khoản tập cho đào tạo: chỉ khi đặt SEED_PRACTICE=1 (mật khẩu vẫn chỉ từ biến môi trường).
  // Người dạy giả riêng cho từng bài e2e có dựng buổi (luật 808: một người không dạy hai buổi chồng giờ). SEED_E2E_TEACHERS=0 thì bỏ qua.
  let users: SeedUser[] =
    process.env.SEED_E2E_TEACHERS === '0'
      ? SEED_USERS
      : [...SEED_USERS, ...taiKhoanNguoiDayRieng()];
  // Có cơ sở thử nghiệm CS9 (chỉ staging) thì thêm bộ tài khoản thử .cs9.
  const testBranch = await db.query<{ ok: boolean }>(
    'select exists (select from app.branch where code = $1 and is_active) as ok',
    [TEST_BRANCH],
  );
  if (testBranch.rows[0]?.ok) users = [...users, ...buildTestBranchTwins(SEED_USERS)];
  if (process.env.SEED_PRACTICE === '1') {
    const branches = await db.query<PracticeBranch>(
      'select code, is_office from app.branch where is_active order by sort_order, code',
    );
    // Tài khoản tập cần mật khẩu RIÊNG, khác mật khẩu tài khoản thử của Tester; thiếu thì không tạo (không đụng mật khẩu Tester).
    if (!PRACTICE_PASSWORD) {
      console.warn('Chưa có SEED_PRACTICE_PASSWORD: bỏ qua tài khoản tập.');
    } else if (PRACTICE_PASSWORD === SEED_PASSWORD) {
      throw new Error('SEED_PRACTICE_PASSWORD phải khác SEED_PASSWORD.');
    } else if (!(
      PRACTICE_PASSWORD.length >= 8 &&
      /\p{L}/u.test(PRACTICE_PASSWORD) &&
      /\d/.test(PRACTICE_PASSWORD)
    )) {
      throw new Error('SEED_PRACTICE_PASSWORD phải đủ 8 ký tự, có chữ và số.');
    } else {
      users = [...users, ...buildPracticeUsers(branches.rows)];
    }
  }
  const resetPractice = process.env.SEED_PRACTICE_RESET === '1';
  const resetSeed = process.env.SEED_PASSWORD_RESET === '1';

  for (const user of users) {
    const email = seedEmail(user);
    let id = byEmail.get(email);
    const password = user.practice ? (PRACTICE_PASSWORD ?? '') : SEED_PASSWORD;
    // Tài khoản đã có: KHÔNG đặt lại mật khẩu mỗi lần deploy (làm thoát mọi phiên; tài khoản tập: người học đổi rồi bị trả mật khẩu cũ).
    const keepPassword = !shouldSetPassword(user, Boolean(id), { resetSeed, resetPractice });
    if (id) {
      if (!keepPassword) {
        await authAdmin(API_URL, SECRET_KEY, `/users/${id}`, {
          method: 'PUT',
          body: JSON.stringify({ password }),
        });
      }
    } else {
      const created = await authAdmin(API_URL, SECRET_KEY, '/users', {
        method: 'POST',
        body: JSON.stringify({ email, password, email_confirm: true }),
      });
      id = created.id;
      if (!id) throw new Error(`Không tạo được tài khoản ${email}.`);
    }
    await db.query(
      `insert into app.user_account (id, display_name, login_name, branch_id, student_code, is_locked, lock_reason, must_change_password)
       values ($1, $2, $3, (select id from app.branch where code = $4), $5, $6, $7, $8)
       on conflict (id) do update set display_name = excluded.display_name, branch_id = excluded.branch_id,
         is_locked = excluded.is_locked, lock_reason = excluded.lock_reason,
         must_change_password = case when $9::boolean then app.user_account.must_change_password else excluded.must_change_password end,
         failed_login_count = 0, temp_locked_until = null`,
      [
        id,
        user.name,
        email,
        user.branch,
        user.student ? user.key : null,
        Boolean(user.locked),
        user.locked ? 'Tài khoản giả để thử khoá' : null,
        // Học sinh, tài khoản tập: tạo mới hoặc đặt lại thì buộc đổi mật khẩu lần đầu (tập bài CH1); giữ mật khẩu thì giữ nguyên trạng thái.
        Boolean(user.student) || Boolean(user.practice),
        keepPassword,
      ],
    );
    // Học sinh, tài khoản tập vừa tạo/đặt lại: chụp mã băm mật khẩu tạm để buộc đổi mật khẩu lần đầu.
    // Giữ mật khẩu thì không chụp lại (em đã đổi mật khẩu sẽ không bị coi là mật khẩu tạm).
    if ((user.student || user.practice) && !keepPassword) {
      await db.query('select app.remember_temp_password($1)', [id]);
    }
    await db.query(
      'update app.user_role set is_active = (role_code = any ($2)) where user_id = $1',
      [id, user.roles],
    );
    await db.query(
      `insert into app.user_role (user_id, role_code) select $1, unnest($2::text[])
       on conflict (user_id, role_code) do update set is_active = true`,
      [id, user.roles],
    );
    await authAdmin(API_URL, SECRET_KEY, `/users/${id}`, {
      method: 'PUT',
      body: JSON.stringify({ ban_duration: user.locked ? '876000h' : 'none' }),
    });
  }
  if (process.env.SEED_ASSIGN_MANAGERS === '1') {
    // Cờ cục bộ của hàm set_manager cho phép đổi quản lý ngoài màn Người dùng; chỉ gán khi đang trống.
    await db.query('begin');
    await db.query("select set_config('hmt.manager', 'on', true)");
    for (const [user, manager] of Object.entries(SEED_MANAGERS)) {
      await db.query(
        `update app.user_account set manager_id = (select id from app.user_account where login_name = $2)
          where login_name = $1 and manager_id is null`,
        [`${user}@${SEED_DOMAIN}`, `${manager}@${SEED_DOMAIN}`],
      );
    }
    await db.query('commit');
    console.log('Đã gán sẵn quản lý trực tiếp cho Sale, CSKH giả (chỉ chỗ đang trống).');
  }
  await db.end();
  console.log(`Đã tạo/cập nhật ${users.length} tài khoản giả.`);
}

if (import.meta.url === `file://${process.argv[1]}`) {
  main().catch((error: unknown) => {
    console.error(error instanceof Error ? error.message : error);
    process.exit(1);
  });
}
