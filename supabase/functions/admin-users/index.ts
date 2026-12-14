// Edge Function quản trị tài khoản (chỉ ADMIN đã xác thực hai bước): tạo tài khoản, đổi vai trò,
// đổi cơ sở, khoá/mở khoá, đặt lại mật khẩu, đặt tên đăng nhập, sửa email. Khoá secret chỉ nằm trong secrets của Supabase.
// Kiểm quyền: gọi hàm DB bằng chính token của người gọi (app.assert_account_admin).
import { createClient } from 'npm:@supabase/supabase-js@2.117.3';
import { corsHeaders, fail, HTTP, json, publishableKey, secretKey } from '../_shared/http.ts';
import { toAuthEmail } from '../_shared/login-rules.ts';
import { DEFAULT_PASSWORD_MISSING, usableDefaultPassword } from '../_shared/default-password.ts';

const SUPABASE_URL = Deno.env.get('SUPABASE_URL') ?? '';
// Cấm đăng nhập ở Supabase Auth khi khoá: thời hạn rất dài (khoá đến khi Admin mở).
const BAN_FOREVER = '876000h';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { headers: corsHeaders(req) });
  if (req.method !== 'POST') return fail(req, HTTP.METHOD_NOT_ALLOWED, 'HMT_SAI_PHUONG_THUC', 'Chỉ nhận POST.');
  const authorization = req.headers.get('authorization') ?? '';
  if (!authorization.startsWith('Bearer ')) return fail(req, HTTP.UNAUTHORIZED, 'HMT_CHUA_DANG_NHAP', 'Chưa đăng nhập.');

  const asCaller = createClient(SUPABASE_URL, publishableKey(), {
    db: { schema: 'app' },
    auth: { persistSession: false },
    global: { headers: { Authorization: authorization } },
  });
  const admin = createClient(SUPABASE_URL, secretKey(), { auth: { persistSession: false } });

  const { error: notAdmin } = await asCaller.rpc('assert_account_admin');
  if (notAdmin) return fail(req, HTTP.FORBIDDEN, 'HMT_KHONG_CO_QUYEN', notAdmin.message);

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return fail(req, HTTP.BAD_REQUEST, 'HMT_YEU_CAU_SAI', 'Yêu cầu không hợp lệ.');
  }
  const action = String(body.action ?? '');
  const userId = typeof body.userId === 'string' ? body.userId : '';

  // Mật khẩu mặc định (tham số default_password, chỉ Admin đọc; người gọi đã qua assert_account_admin). KHÔNG bao giờ trả về trình duyệt, không ghi log.
  // null = chưa đặt (còn chuỗi giữ chỗ): không cấp tài khoản.
  const readDefaultPassword = async () => {
    const { data } = await asCaller.rpc('get_setting', { p_key: 'default_password' });
    return usableDefaultPassword(data);
  };
  const rpcFail = (error: { message: string; hint?: string }) =>
    fail(req, HTTP.BAD_REQUEST, error.hint?.startsWith('HMT_') ? error.hint : 'HMT_LOI', error.message);

  switch (action) {
    case 'create': {
      const isStudent = body.kind === 'student';
      const isParent = body.kind === 'parent';
      const studentCode = typeof body.studentCode === 'string' ? body.studentCode.trim().toUpperCase() : null;
      const parentCode = isParent && typeof body.parentCode === 'string' ? body.parentCode.trim().toUpperCase() : null;
      const loginEmail = isStudent
        ? toAuthEmail(studentCode ?? '')
        : isParent
          ? toAuthEmail(parentCode ?? '')
          : String(body.email ?? '').trim().toLowerCase();
      // Mọi tài khoản mới dùng mật khẩu mặc định, bắt đổi lần đầu (không nhận mật khẩu từ giao diện, không trả mật khẩu về).
      const password = await readDefaultPassword();
      if (!password) return fail(req, HTTP.BAD_REQUEST, DEFAULT_PASSWORD_MISSING.code, DEFAULT_PASSWORD_MISSING.message);
      if (!loginEmail || (isStudent && !studentCode) || (isParent && !parentCode)) {
        return fail(req, HTTP.BAD_REQUEST, 'HMT_THIEU_THONG_TIN', 'Thiếu email, mã học sinh hoặc mã phụ huynh.');
      }
      // QT-13: cấp cho học sinh thì kiểm trước học sinh có thật và chưa có tài khoản, lấy tên và cơ sở từ hồ sơ học sinh (không tin dữ liệu gửi lên).
      let studentName = String(body.displayName ?? '');
      let studentBranch = String(body.branchCode ?? '');
      if (isStudent) {
        const { data: info, error: checkError } = await asCaller.rpc('admin_check_student_account', { p_student_code: studentCode });
        if (checkError) return rpcFail(checkError);
        studentName = String((info as { display_name: string }).display_name);
        studentBranch = String((info as { branch_code: string }).branch_code);
      }
      // QT-17: cấp cho phụ huynh thì kiểm trước phụ huynh có thật và chưa có tài khoản, lấy tên và cơ sở từ hồ sơ (không tin dữ liệu gửi lên).
      if (isParent) {
        const { data: info, error: checkError } = await asCaller.rpc('admin_check_parent_account', { p_parent_code: parentCode });
        if (checkError) return rpcFail(checkError);
        studentName = String((info as { display_name: string }).display_name);
        studentBranch = String((info as { branch_code: string }).branch_code);
      }
      const external = isStudent || isParent;

      // Tài khoản tạo ở trạng thái đã xác nhận: không gửi thư xác nhận (học sinh không có email thật).
      const { data: created, error: createError } = await admin.auth.admin.createUser({
        email: loginEmail,
        password,
        email_confirm: true,
      });
      if (createError || !created.user) {
        return fail(req, HTTP.BAD_REQUEST, 'HMT_TAO_TAI_KHOAN_LOI', createError?.message ?? 'Không tạo được tài khoản.');
      }
      const { error } = await asCaller.rpc('admin_create_account', {
        p_user_id: created.user.id,
        p_display_name: external ? studentName : String(body.displayName ?? ''),
        p_login_name: loginEmail,
        p_branch_code: external ? studentBranch : String(body.branchCode ?? ''),
        p_roles: isStudent ? ['STUDENT'] : isParent ? ['PARENT'] : Array.isArray(body.roles) ? body.roles : [],
        p_staff_code: typeof body.staffCode === 'string' ? body.staffCode : null,
        p_staff_kind: typeof body.staffKind === 'string' ? body.staffKind : null,
        p_student_code: studentCode,
        p_parent_code: parentCode,
        p_username: typeof body.username === 'string' && body.username.trim() !== '' ? body.username : null,
      });
      if (error) {
        // Khai báo HMT lỗi thì gỡ tài khoản Auth vừa tạo (chưa có dữ liệu gì gắn vào).
        await admin.auth.admin.deleteUser(created.user.id);
        return rpcFail(error);
      }
      const response = json(req, HTTP.OK, { userId: created.user.id });
      response.headers.set('Cache-Control', 'no-store');
      return response;
    }
    case 'set_username': {
      // Đặt tên đăng nhập MỘT lần cho tài khoản chưa có (ví dụ Admin tạo bằng Bootstrap admin). Đã có thì DB chặn.
      const { error } = await asCaller.rpc('admin_set_username', { p_user_id: userId, p_username: String(body.username ?? '') });
      return error ? rpcFail(error) : json(req, HTTP.OK, { ok: true });
    }
    case 'set_email': {
      // Sửa email (R-HT-12): DB kiểm luật (chỉ Admin, người khác, không trùng) -> đổi ở Supabase Auth -> DB áp dụng, thu hồi phiên, ghi nhật ký.
      // Áp dụng ở DB trượt thì trả email cũ cho Auth để hai bên không lệch.
      const newEmail = String(body.email ?? '').trim().toLowerCase();
      const { data: oldEmail, error: checkError } = await asCaller.rpc('admin_change_email_check', { p_user_id: userId, p_new_email: newEmail });
      if (checkError) return rpcFail(checkError);
      const { error: authError } = await admin.auth.admin.updateUserById(userId, { email: newEmail, email_confirm: true });
      if (authError) return fail(req, HTTP.BAD_REQUEST, 'HMT_LOI', authError.message);
      const { error } = await asCaller.rpc('admin_change_email_apply', { p_user_id: userId, p_new_email: newEmail });
      if (error) {
        await admin.auth.admin.updateUserById(userId, { email: String(oldEmail), email_confirm: true });
        return rpcFail(error);
      }
      return json(req, HTTP.OK, { ok: true });
    }
    case 'set_roles': {
      const { error } = await asCaller.rpc('admin_set_roles', { p_user_id: userId, p_roles: body.roles });
      return error ? rpcFail(error) : json(req, HTTP.OK, { ok: true });
    }
    case 'set_branch': {
      const { error } = await asCaller.rpc('admin_set_branch', { p_user_id: userId, p_branch_code: body.branchCode });
      return error ? rpcFail(error) : json(req, HTTP.OK, { ok: true });
    }
    case 'lock':
    case 'unlock': {
      const locked = action === 'lock';
      const { error } = await asCaller.rpc('admin_set_locked', { p_user_id: userId, p_locked: locked, p_reason: body.reason ?? null });
      if (error) return rpcFail(error);
      const { error: banError } = await admin.auth.admin.updateUserById(userId, { ban_duration: locked ? BAN_FOREVER : 'none' });
      if (banError) return fail(req, HTTP.SERVER_ERROR, 'HMT_LOI_HE_THONG', 'Đã khoá trong HMT nhưng chưa cấm được ở Supabase Auth; thử lại.');
      return json(req, HTTP.OK, { ok: true });
    }
    case 'reset_password': {
      // Đặt lại về mật khẩu mặc định, bắt đổi lần đầu; không nhận mật khẩu từ giao diện và không trả mật khẩu về.
      const password = await readDefaultPassword();
      if (!password) return fail(req, HTTP.BAD_REQUEST, DEFAULT_PASSWORD_MISSING.code, DEFAULT_PASSWORD_MISSING.message);
      // Soát E2: kiểm người dùng đích tồn tại TRƯỚC khi đổi mật khẩu ở Auth (đổi rồi mới thấy không có đích thì mật khẩu đã đổi mà không đánh dấu bắt đổi lại).
      const { data: target, error: targetError } = await admin.auth.admin.getUserById(userId);
      if (targetError || !target?.user) return fail(req, HTTP.NOT_FOUND, 'HMT_KHONG_TIM_THAY', 'Không tìm thấy người dùng.');
      const { error: authError } = await admin.auth.admin.updateUserById(userId, { password });
      if (authError) return fail(req, HTTP.BAD_REQUEST, 'HMT_LOI', authError.message);
      const { error } = await asCaller.rpc('admin_mark_password_reset', { p_user_id: userId });
      if (error) return rpcFail(error);
      const response = json(req, HTTP.OK, { ok: true });
      response.headers.set('Cache-Control', 'no-store');
      return response;
    }
    default:
      return fail(req, HTTP.BAD_REQUEST, 'HMT_YEU_CAU_SAI', 'Không có thao tác này.');
  }
});
