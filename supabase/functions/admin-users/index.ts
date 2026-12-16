// Edge Function quản trị tài khoản (chỉ ADMIN đã xác thực hai bước): tạo tài khoản, đổi vai trò,
// đổi cơ sở, khoá/mở khoá, đặt lại mật khẩu, đặt tên đăng nhập, sửa email. Khoá secret chỉ nằm trong secrets của Supabase.
// Kiểm quyền: gọi hàm DB bằng chính token của người gọi (app.assert_account_admin).
import { createClient } from 'npm:@supabase/supabase-js@2.117.3';
import { corsHeaders, fail, HTTP, json, publishableKey, secretKey } from '../_shared/http.ts';
import { DEFAULT_PASSWORD_MISSING, usableDefaultPassword } from '../_shared/default-password.ts';
import { checkPassword, isInternalStudentEmail, PARENT_EMAIL_DOMAIN, STUDENT_EMAIL_DOMAIN, toAuthEmail } from '../_shared/login-rules.ts';
import { generateTempPassword } from '../_shared/temp-password.ts';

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

  const passwordProblem = async (password: string) => {
    const [{ data: minLength }, { data: requireLetterDigit }] = await Promise.all([
      asCaller.rpc('get_setting_int', { p_key: 'password_min_length' }),
      asCaller.rpc('get_setting_bool', { p_key: 'password_require_letter_digit' }),
    ]);
    return checkPassword(password, { minLength: Number(minLength), requireLetterDigit: Boolean(requireLetterDigit) });
  };
  // Mật khẩu tạm ngẫu nhiên (cùng độ dài, chính sách như lúc nạp người dùng); trả MỘT lần cho Admin, không lưu, không ghi nhật ký.
  const makeTempPassword = async () => {
    const [{ data: lengthSetting }, { data: minLength }] = await Promise.all([
      asCaller.rpc('get_setting_int', { p_key: 'import_temp_password_length' }),
      asCaller.rpc('get_setting_int', { p_key: 'password_min_length' }),
    ]);
    return generateTempPassword(Math.max(Number(lengthSetting), Number(minLength)), (buffer) => crypto.getRandomValues(buffer));
  };
  // Mật khẩu mặc định của HS/PH (tham số default_password, chỉ Admin đọc; người gọi đã qua assert_account_admin). null = chưa đặt (còn chuỗi giữ chỗ): không cấp.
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
      // HS/PH: tên đăng nhập tính sau khi biết số điện thoại (bên dưới); nhân viên: email nhập vào.
      let loginEmail = isStudent || isParent ? '' : String(body.email ?? '').trim().toLowerCase();
      let phone = '';
      // Không gửi sẵn mật khẩu thì máy chủ sinh mật khẩu tạm và trả một lần (form Tạo người dùng QT-03).
      // Học sinh, phụ huynh (anh Trường chốt 15/12): mật khẩu ban đầu = tham số default_password, bắt đổi lần đầu (DB đánh dấu lúc cấp).
      const external = isStudent || isParent;
      let password = String(body.password ?? '');
      let generated = password === '';
      if (external) {
        const defaultPassword = await readDefaultPassword();
        if (!defaultPassword) return fail(req, HTTP.BAD_REQUEST, DEFAULT_PASSWORD_MISSING.code, DEFAULT_PASSWORD_MISSING.message);
        password = defaultPassword;
        generated = true;
      } else {
        // Nhân viên nhận LIÊN KẾT đặt mật khẩu qua hàng chờ thư, không có mật khẩu tạm nào để trả: Auth nhận mật khẩu ngẫu nhiên bỏ đi, không ai biết.
        password = await makeTempPassword();
        generated = true;
      }
      const viaLink = !external;
      if ((!external && !loginEmail) || (isStudent && !studentCode) || (isParent && !parentCode)) {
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
        phone = String((info as { phone: string }).phone);
      }
      // QT-17: cấp cho phụ huynh thì kiểm trước phụ huynh có thật và chưa có tài khoản, lấy tên và cơ sở từ hồ sơ (không tin dữ liệu gửi lên).
      if (isParent) {
        const { data: info, error: checkError } = await asCaller.rpc('admin_check_parent_account', { p_parent_code: parentCode });
        if (checkError) return rpcFail(checkError);
        studentName = String((info as { display_name: string }).display_name);
        studentBranch = String((info as { branch_code: string }).branch_code);
        phone = String((info as { phone: string }).phone);
      }
      // Tên đăng nhập HS/PH = HS/PH + số điện thoại phụ huynh liên hệ chính (hậu tố -2, -3 khi trùng số); mã cũ vẫn đăng nhập song song ở hàm login.
      // Mật khẩu mặc định KHÔNG qua chính sách chữ+số của Edge (ngoại lệ có chủ đích cho HS/PH theo quyết định của anh 15/12); nhân viên vẫn kiểm.
      let issuedLoginName = '';
      if (external) {
        const { data: loginName, error: nameError } = await asCaller.rpc('next_external_login', {
          p_prefix: isStudent ? 'HS' : 'PH',
          p_phone: phone,
          p_domain: isStudent ? STUDENT_EMAIL_DOMAIN : PARENT_EMAIL_DOMAIN,
        });
        if (nameError) return rpcFail(nameError);
        issuedLoginName = String(loginName);
        loginEmail = toAuthEmail(issuedLoginName);
      } else {
        const problem = await passwordProblem(password);
        if (problem) return fail(req, HTTP.BAD_REQUEST, 'HMT_MAT_KHAU_YEU', problem);
      }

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
      if (viaLink) {
        // Xếp thư MOI vào hàng chờ. Trượt (kể cả công tắc gửi thư tắt) thì tài khoản vẫn đã tạo: báo rõ kèm câu tiếng Việt để Admin bấm Gửi lại, không gỡ tài khoản.
        const { error: queueError } = await asCaller.rpc('queue_account_email', { p_user_id: created.user.id, p_kind: 'MOI' });
        const linkResponse = json(req, HTTP.OK, {
          userId: created.user.id,
          mailQueued: !queueError,
          ...(queueError
            ? { mailError: queueError.hint?.startsWith('HMT_') ? queueError.hint : 'HMT_LOI', mailMessage: queueError.message }
            : {}),
        });
        linkResponse.headers.set('Cache-Control', 'no-store');
        return linkResponse;
      }
      const response = json(req, HTTP.OK, generated ? { userId: created.user.id, password, ...(external ? { loginName: issuedLoginName } : {}) } : { userId: created.user.id });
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
    case 'set_password': {
      // Đặt mật khẩu tay (Admin, QT-02; Chat duyệt 16/12): dành cho nhân viên không có email nhận thư (tài khoản giả, email không dùng được).
      // Luật: chỉ Admin (assert_account_admin ở đầu hàm); mật khẩu do Admin gõ qua kiểm chính sách như mọi mật khẩu; KHÔNG xếp thư, KHÔNG trả
      // mật khẩu lại; bắt đổi ở lần đăng nhập đầu và thu hồi mọi phiên cũ (admin_mark_password_reset); nhật ký ghi qua trigger của user_account (không ghi mật khẩu).
      const password = typeof body.password === 'string' ? body.password : '';
      if (userId === '' || password === '') return fail(req, HTTP.BAD_REQUEST, 'HMT_THIEU_THONG_TIN', 'Thiếu người dùng hoặc mật khẩu.');
      const { data: target, error: targetError } = await admin.auth.admin.getUserById(userId);
      if (targetError || !target?.user) return fail(req, HTTP.NOT_FOUND, 'HMT_KHONG_TIM_THAY', 'Không tìm thấy người dùng.');
      // Học sinh, phụ huynh đã có đường mật khẩu mặc định (Đặt lại); không đặt tay ở đây.
      if (isInternalStudentEmail(String(target.user.email ?? ''))) {
        return fail(req, HTTP.BAD_REQUEST, 'HMT_KHONG_AP_DUNG', 'Học sinh, phụ huynh dùng Đặt lại mật khẩu (mật khẩu mặc định).');
      }
      const problem = await passwordProblem(password);
      if (problem) return fail(req, HTTP.BAD_REQUEST, 'HMT_MAT_KHAU_YEU', problem);
      const { error: authError } = await admin.auth.admin.updateUserById(userId, { password });
      if (authError) return fail(req, HTTP.BAD_REQUEST, 'HMT_LOI', authError.message);
      const { error } = await asCaller.rpc('admin_mark_password_reset', { p_user_id: userId });
      if (error) return rpcFail(error);
      const response = json(req, HTTP.OK, { ok: true });
      response.headers.set('Cache-Control', 'no-store');
      return response;
    }
    case 'reset_password': {
      // Soát E2: kiểm người dùng đích tồn tại TRƯỚC khi đổi mật khẩu ở Auth (đổi rồi mới thấy không có đích thì mật khẩu đã đổi mà không đánh dấu bắt đổi lại).
      const { data: target, error: targetError } = await admin.auth.admin.getUserById(userId);
      if (targetError || !target?.user) return fail(req, HTTP.NOT_FOUND, 'HMT_KHONG_TIM_THAY', 'Không tìm thấy người dùng.');
      // Học sinh, phụ huynh (email nội bộ): Đặt lại về mật khẩu mặc định (default_password), bắt đổi lần đầu (anh Trường chốt 15/12).
      // Nhân viên: như cũ, máy chủ sinh mật khẩu tạm ngẫu nhiên và trả MỘT lần cho Admin (không lưu, không ghi nhật ký); có gửi `password` thì kiểm chính sách.
      const external = isInternalStudentEmail(String(target.user.email ?? ''));
      const viaLink = !external;
      let password = viaLink ? '' : String(body.password ?? '');
      let generated = false;
      if (external) {
        const defaultPassword = await readDefaultPassword();
        if (!defaultPassword) return fail(req, HTTP.BAD_REQUEST, DEFAULT_PASSWORD_MISSING.code, DEFAULT_PASSWORD_MISSING.message);
        password = defaultPassword;
        generated = true;
      } else {
        if (password === '') {
          password = await makeTempPassword();
          generated = true;
        }
        const problem = await passwordProblem(password);
        if (problem) return fail(req, HTTP.BAD_REQUEST, 'HMT_MAT_KHAU_YEU', problem);
      }
      // Nhân viên: xếp thư ĐAT_LAI TRƯỚC, thành công rồi mới đổi mật khẩu Auth. Công tắc gửi thư tắt hoặc xếp lỗi thì KHÔNG đổi gì
      // (nếu đổi trước, người đang dùng bị khoá ngoài mà không có thư nào đến; Ra soát 04:24, Chat 04:30).
      if (viaLink) {
        const { error: queueError } = await asCaller.rpc('queue_account_email', { p_user_id: userId, p_kind: 'DAT_LAI' });
        if (queueError) return rpcFail(queueError);
      }
      const { error: authError } = await admin.auth.admin.updateUserById(userId, { password });
      if (authError) return fail(req, HTTP.BAD_REQUEST, 'HMT_LOI', authError.message);
      const { error } = await asCaller.rpc('admin_mark_password_reset', { p_user_id: userId });
      if (error) return rpcFail(error);
      if (viaLink) {
        const linkResponse = json(req, HTTP.OK, { ok: true, mailQueued: true });
        linkResponse.headers.set('Cache-Control', 'no-store');
        return linkResponse;
      }
      // HS/PH: trả thêm tên đăng nhập (phần trước @, viết hoa) để hộp mật khẩu hiện cho Admin.
      const loginName = external ? String(target.user.email ?? '').split('@')[0].toUpperCase() : undefined;
      const response = json(req, HTTP.OK, generated ? { ok: true, password, ...(loginName ? { loginName } : {}) } : { ok: true });
      response.headers.set('Cache-Control', 'no-store');
      return response;
    }
    default:
      return fail(req, HTTP.BAD_REQUEST, 'HMT_YEU_CAU_SAI', 'Không có thao tác này.');
  }
});
