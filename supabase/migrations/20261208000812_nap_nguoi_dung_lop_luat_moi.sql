-- Code C (08/12/2026, KHO 3.3, migration 812): nạp Người dùng và Lớp theo luật hiện hành (rà 3.1, anh chốt 08/12 16:43).
-- Người dùng: tên đăng nhập kiểm cùng dạng ràng buộc DB (mig 074); không nạp vai trò ADMIN; lưu mã nhân viên cũ (ma_nv) vào cột mới
--   user_account.legacy_staff_code (legacy_ref vẫn là tên đăng nhập cũ: nạp Cơ hội, quản lý trực tiếp đang tra theo nó); nhiều cơ sở: cảnh báo liệt kê
--   các cơ sở còn lại để Admin gán tay.
-- Lớp: ngày chốt số dư theo từng cơ sở (opening_balance_date cho ghi đè theo cơ sở); không nạp lớp đóng (HMT_NAP_LOP_DONG); tinh_trang chỉ nhận giá trị
--   chuẩn; lớp riêng nhận Cơ bản/Nâng cao (mig 771); cột hinh_thuc (mig 574); buổi đầu không trước ngày khai giảng (R-LOP-13); ghép giáo viên theo mã cũ.
select set_config('hmt.migration', 'on', false);

-- 1. Ngày chốt số dư cho ghi đè theo cơ sở (anh chốt 08/12, 3.1 câu 9): đặt ngay trước khi nạp từng cơ sở ở Cài đặt.
update app.setting_def set allow_branch_override = true,
  description = 'Dạng yyyy-mm-dd, ghi đè được theo cơ sở (đặt ngay trước khi nạp cơ sở đó). Dòng "Số dư đầu kỳ" của sổ giờ mang ngày này; lớp nạp từ hệ thống cũ chỉ sinh buổi từ ngày này trở đi (R-V2-33, Q-186).'
 where key = 'opening_balance_date';

-- 2. Mã nhân viên cũ của người dùng nạp từ file.
alter table app.user_account add column legacy_staff_code text;
comment on column app.user_account.legacy_staff_code is 'Mã nhân viên ở hệ thống cũ (cột ma_nv khi nạp Người dùng, mig 812). Nạp Lớp ghép giáo viên theo mã này.';
-- Nạp Lớp tra giáo viên theo mã cũ; nạp Người dùng kiểm trùng mã cũ.
create index user_account_legacy_staff_code_idx on app.user_account (legacy_staff_code) where legacy_staff_code is not null;

-- 3. Kiểm từng dòng Người dùng (thay bản 089).
create or replace function app.import_users_resolve(p_rows jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_max integer := app.get_setting_int('import_max_rows');
  v_domain text := lower(app.get_setting('import_user_email_domain'));
  v_total integer;
  v_i integer := 0;
  v_rown integer;
  v_row jsonb;
  v_result jsonb := '[]'::jsonb;
  v_ok integer := 0;
  v_dup integer := 0;
  v_err integer := 0;
  v_names text[];
  v_seen_users text[] := array[]::text[];
  v_seen_emails text[] := array[]::text[];
  v_username text;
  v_email text;
  v_name text;
  v_initial text;
  v_role text;
  v_raw_branch text;
  v_codes text[];
  v_code text;
  v_primary text;
  v_status text;
  v_state text;
  v_manager text;
  v_warnings text[];
  v_msg text;
  v_hint text;
  v_locked boolean;
  v_staff text;
  v_seen_staff text[] := array[]::text[];
begin
  perform app.assert_account_admin();
  if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) = 0 then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chưa có dòng nào để nạp.');
  end if;
  v_total := jsonb_array_length(p_rows);
  if v_total > v_max then
    perform app.raise_error('HMT_QUA_NHIEU_DONG', format('File có %s dòng, tối đa %s dòng mỗi lần nạp.', v_total, v_max));
  end if;
  if v_domain !~ '^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$' then
    perform app.raise_error('HMT_CAI_DAT_SAI_KIEU', 'Tên miền email quy ước trong Cài đặt không đúng dạng.');
  end if;
  -- Tên đăng nhập có trong file (để kiểm quản lý trực tiếp).
  select coalesce(array_agg(lower(app.import_text(r ->> 'username'))), array[]::text[]) into v_names
    from jsonb_array_elements(p_rows) r where jsonb_typeof(r) = 'object';

  for v_row in select value from jsonb_array_elements(p_rows) loop
    v_i := v_i + 1;
    v_rown := case when jsonb_typeof(v_row) = 'object' and (v_row ->> 'row') ~ '^[0-9]{1,9}$' then (v_row ->> 'row')::integer else v_i end;
    v_initial := case when jsonb_typeof(v_row) = 'object' then app.import_initial(v_row ->> 'ho_ten') end;
    v_warnings := array[]::text[];
    v_status := 'HOP_LE';
    v_msg := null;
    v_locked := false;
    v_primary := null;
    begin
      if jsonb_typeof(v_row) <> 'object' then
        perform app.raise_error('HMT_DONG_SAI', 'Dòng không đúng định dạng.');
      end if;
      -- Luật: tên đăng nhập đúng dạng.
      v_username := lower(app.import_text(v_row ->> 'username'));
      -- Cùng dạng với ràng buộc user_account_username_format (mig 074): bước kiểm không lỏng hơn chốt cuối (3.1: xem trước Hợp lệ mà nạp thật lỗi).
      if v_username is null or v_username !~ '^[a-z][a-z0-9._-]{1,39}$' then
        perform app.raise_error('HMT_TEN_DANG_NHAP_SAI', 'Tên đăng nhập gồm chữ thường không dấu, số, dấu chấm, gạch; bắt đầu bằng chữ; từ 2 đến 40 ký tự.');
      end if;
      v_name := app.import_text(v_row ->> 'ho_ten');
      if v_name is null then
        perform app.raise_error('HMT_THIEU_HO_TEN', 'Thiếu họ tên.');
      end if;
      -- Luật: vai trò có trong danh mục, không phải học sinh hay phụ huynh.
      v_role := upper(app.import_text(v_row ->> 'vai_tro'));
      if v_role is null or v_role in ('STUDENT', 'PARENT') or not exists (select from app.role where code = v_role) then
        perform app.raise_error('HMT_VAI_TRO_SAI', 'Vai trò không có trong danh mục.');
      end if;
      -- Mã nhân viên cũ (ma_nv): lưu để nạp Lớp ghép giáo viên; trùng trong file hoặc với người khác là lỗi.
      v_staff := app.import_text(v_row ->> 'ma_nv');
      if v_staff is not null then
        if v_staff = any (v_seen_staff) then
          perform app.raise_error('HMT_TRUNG_TRONG_FILE', 'Mã nhân viên cũ (ma_nv) trùng với một dòng trước trong file.');
        end if;
        v_seen_staff := array_append(v_seen_staff, v_staff);
      end if;
      -- Luật: cơ sở là mã có thật. Nhiều cơ sở hoặc ALL: lấy cơ sở đầu làm cơ sở chính, kèm cảnh báo (ghi nguyên văn vào nhật ký nạp).
      v_raw_branch := app.import_text(v_row ->> 'co_so_truy_cap');
      if v_raw_branch is null then
        perform app.raise_error('HMT_CO_SO_SAI', 'Thiếu cơ sở truy cập.');
      end if;
      if upper(v_raw_branch) = 'ALL' then
        select code into v_primary from app.branch where is_active and not is_office order by code limit 1;
        v_warnings := array_append(v_warnings, 'Cơ sở truy cập là ALL: cơ sở chính ' || coalesce(v_primary, '?') || '; Admin gán tay các cơ sở còn lại.');
      else
        v_codes := array(select upper(btrim(c)) from unnest(string_to_array(v_raw_branch, ',')) c where btrim(c) <> '');
        if cardinality(v_codes) = 0 then
          perform app.raise_error('HMT_CO_SO_SAI', 'Thiếu cơ sở truy cập.');
        end if;
        foreach v_code in array v_codes loop
          if not exists (select from app.branch where code = v_code and is_active) then
            perform app.raise_error('HMT_CO_SO_SAI', 'Mã cơ sở không có thật.');
          end if;
        end loop;
        v_primary := v_codes[1];
        if cardinality(v_codes) > 1 then
          -- Luật (anh chốt 08/12): cơ sở đầu là cơ sở chính; các cơ sở còn lại liệt kê để Admin gán tay.
          v_warnings := array_append(v_warnings, format('Có nhiều cơ sở (%s): cơ sở chính %s; Admin gán tay các cơ sở còn lại (%s).',
                                     array_to_string(v_codes, ', '), v_primary, array_to_string(v_codes[2:], ', '))); -- allow-number: phần tử thứ hai trở đi của mảng (các cơ sở còn lại)
        end if;
      end if;
      -- Luật: trạng thái Đang làm, Nghỉ phép, Đã nghỉ (người nghỉ vẫn nạp, tài khoản khoá).
      v_state := app.fold_text(coalesce(app.import_text(v_row ->> 'trang_thai'), 'dang lam'));
      if v_state not in ('dang lam', 'nghi phep', 'da nghi') then
        perform app.raise_error('HMT_TRANG_THAI_SAI', 'Trạng thái chỉ nhận Đang làm, Nghỉ phép hoặc Đã nghỉ.');
      end if;
      v_locked := v_state <> 'dang lam';
      -- Luật: email đúng dạng; trống thì tên đăng nhập@miền quy ước.
      v_email := lower(app.import_text(v_row ->> 'email'));
      if v_email is not null and v_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
        perform app.raise_error('HMT_EMAIL_SAI', 'Email sai định dạng.');
      end if;
      v_email := coalesce(v_email, v_username || '@' || v_domain);
      -- Luật: trùng tên đăng nhập hoặc email ngay trong file là LOI.
      if v_username = any (v_seen_users) then
        perform app.raise_error('HMT_TRUNG_TRONG_FILE', 'Tên đăng nhập trùng với một dòng trước trong file.');
      end if;
      if v_email = any (v_seen_emails) then
        perform app.raise_error('HMT_TRUNG_TRONG_FILE', 'Email trùng với một dòng trước trong file.');
      end if;
      v_seen_users := array_append(v_seen_users, v_username);
      v_seen_emails := array_append(v_seen_emails, v_email);
      -- Luật: quản lý trực tiếp là tên đăng nhập có trong file hoặc đã có trong hệ thống, không phải chính mình.
      v_manager := lower(app.import_text(v_row ->> 'quan_ly'));
      if v_manager is not null then
        if v_manager = v_username then
          perform app.raise_error('HMT_QUAN_LY_TU_THAN', 'Không đặt chính người đó làm quản lý trực tiếp.');
        end if;
        if not (v_manager = any (v_names)) and not exists (select from app.user_account where (legacy_ref = v_manager or lower(username) = v_manager) and student_code is null and parent_code is null) then
          perform app.raise_error('HMT_QUAN_LY_SAI', 'Quản lý trực tiếp không có trong file hay hệ thống.');
        end if;
      end if;
      -- Luật: đã có tài khoản cùng tên đăng nhập thì bỏ qua (TRUNG), không ghi đè. Email đã thuộc người khác là LOI.
      -- Chốt chặn (anh chốt 06/11, Q-24): tên đăng nhập đã có trên hệ thống (cột username, ví dụ Admin đầu tiên tạo bằng Bootstrap rồi đặt set_username,
      -- hoặc tài khoản đã nạp lần trước theo legacy_ref) thì BỎ QUA và báo, không tạo tài khoản thứ hai.
      if exists (select from app.user_account where (legacy_ref = v_username or lower(username) = v_username) and student_code is null and parent_code is null) then
        v_status := 'TRUNG';
        v_msg := 'Đã có tài khoản cùng tên đăng nhập, bỏ qua';
      elsif exists (select from app.user_account where login_name = v_email) then
        perform app.raise_error('HMT_EMAIL_TRUNG', 'Email đã dùng cho tài khoản khác.');
      elsif v_staff is not null and exists (select from app.user_account where legacy_staff_code = v_staff) then
        perform app.raise_error('HMT_NAP_MA_NV_TRUNG', 'Mã nhân viên cũ (ma_nv) đã gắn cho tài khoản khác.');
      end if;
      -- Luật (anh chốt 08/12, 3.1 câu 8): không nạp vai trò Quản trị từ file. Kiểm sau bước trùng: dòng Admin đã có tài khoản vẫn ra Trùng.
      if v_status = 'HOP_LE' and v_role = 'ADMIN' then
        perform app.raise_error('HMT_NAP_KHONG_NAP_ADMIN', 'Không nạp vai trò Quản trị từ file; Admin tạo tay ở màn Người dùng.');
      end if;
    exception when others then
      get stacked diagnostics v_hint = pg_exception_hint, v_msg = message_text, v_state = returned_sqlstate;
      v_status := 'LOI';
      if v_hint not like 'HMT\_%' then
        v_msg := format('Không kiểm được dòng này (lỗi hệ thống, mã %s).', v_state);
      end if;
    end;

    if v_status = 'HOP_LE' then
      v_ok := v_ok + 1;
    elsif v_status = 'TRUNG' then
      v_dup := v_dup + 1;
    else
      v_err := v_err + 1;
    end if;
    v_result := v_result || jsonb_build_object(
      'row', v_rown, 'label', format('Dòng %s (%s.)', v_rown, coalesce(v_initial, '?')), 'initial', v_initial,
      'status', v_status, 'code', null, 'message', v_msg, 'warnings', to_jsonb(v_warnings),
      'resolved', case when v_status = 'HOP_LE' then jsonb_build_object(
        'username', v_username, 'email', v_email, 'display_name', v_name, 'branch_code', v_primary, 'role', v_role,
        'raw_branches', v_raw_branch, 'multi_branch', (upper(v_raw_branch) = 'ALL' or position(',' in v_raw_branch) > 0),
        'locked', v_locked, 'manager_username', v_manager, 'legacy_staff_code', v_staff) end);
  end loop;
  return jsonb_build_object('total', v_total, 'imported', v_ok, 'duplicates', v_dup, 'errors', v_err, 'rows', v_result);
end;
$$;

-- 4. Tạo một người dùng đã kiểm (thay bản 074): thêm lưu mã nhân viên cũ.
create or replace function app.import_user_create(p_user_id uuid, p_resolved jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_kind text;
begin
  perform app.assert_account_admin();
  -- Luật (anh chốt 08/12): không nạp vai trò Quản trị từ file (chốt lại ở đây khi Edge Function gọi thẳng).
  if p_resolved ->> 'role' = 'ADMIN' then
    perform app.raise_error('HMT_NAP_KHONG_NAP_ADMIN', 'Không nạp vai trò Quản trị từ file; Admin tạo tay ở màn Người dùng.');
  end if;
  -- Luật: mã nhân viên cấp mới theo chuẩn mã, theo loại vai trò.
  v_kind := case p_resolved ->> 'role' when 'TEACHER' then 'GV' when 'TA' then 'TG' else 'NV' end;
  perform app.admin_create_account(p_user_id, p_resolved ->> 'display_name', p_resolved ->> 'email', p_resolved ->> 'branch_code',
                                   array[p_resolved ->> 'role'], null, v_kind, null, p_resolved ->> 'username');
  -- Luật R-V2-30: tên đăng nhập cũ lưu ở legacy_ref; mã nhân viên cũ ở legacy_staff_code (nạp Lớp ghép giáo viên).
  update app.user_account set legacy_ref = p_resolved ->> 'username', legacy_staff_code = nullif(p_resolved ->> 'legacy_staff_code', '')
   where id = p_user_id;
end;
$$;

-- 5. Một dòng Lớp (thay bản 105).
create or replace function app.import_one_class(p_row jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_legacy text := app.import_txt(p_row, 'ma_lop_cu');
  v_existing text;
  v_branch uuid;
  v_subject text;
  v_grade text;
  v_type text;
  v_level text;
  v_status text;
  v_teacher uuid;
  v_gv text := app.import_txt(p_row, 'ma_gv');
  v_cutover date;
  v_first date;
  v_private text;
  v_mode text;
  v_fold text;
  v_slots jsonb;
  v_total integer;
  v_created jsonb;
  v_warnings jsonb := '[]'::jsonb;
  v_no_teacher boolean := false;
  v_loai text := app.import_txt(p_row, 'loai_lop');
begin
  if v_legacy is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu giá trị cột ma_lop_cu.');
  end if;
  -- Luật R-V2-30: trùng mã cũ thì bỏ qua, không ghi đè.
  select code into v_existing from app.class where legacy_ref = v_legacy limit 1;
  if v_existing is not null then
    return jsonb_build_object('status', 'TRUNG', 'code', v_existing, 'message', null, 'warnings', '[]'::jsonb, 'no_teacher', false);
  end if;
  select id into v_branch from app.branch where code = upper(app.import_txt(p_row, 'co_so'));
  if v_branch is null then
    perform app.raise_error('HMT_NAP_CO_SO_SAI', 'Cột co_so không đúng mã cơ sở (ví dụ CS5).');
  end if;
  -- Luật (anh chốt 08/12, 3.1 câu 9): ngày chốt số dư theo TỪNG cơ sở (opening_balance_date cho ghi đè theo cơ sở).
  v_cutover := app.get_setting('opening_balance_date', v_branch)::date;
  -- Luật (anh chốt 08/12, 3.1 câu 3): KHÔNG nạp lớp đóng. tinh_trang chỉ nhận giá trị chuẩn (bỏ cách dò chữ «dong»: «Hoạt động» từng bị hiểu là đóng).
  v_status := app.import_txt(p_row, 'tinh_trang');
  if v_status is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu giá trị cột tinh_trang.');
  end if;
  v_fold := app.fold_text(v_status);
  if v_fold in ('da dong', 'dong', 'dong lop', 'ket thuc', 'da ket thuc', 'huy', 'da huy') then
    perform app.raise_error('HMT_NAP_LOP_DONG', 'Lớp đã đóng: không nạp (ghi danh còn giờ của lớp này nạp ở trạng thái Chờ xếp lớp).');
  end if;
  if v_fold not in ('dang chay', 'dang hoc', 'hoat dong', 'dang hoat dong', 'sap khai giang', 'chua khai giang') then
    perform app.raise_error('HMT_NAP_TINH_TRANG_SAI', 'Cột tinh_trang chỉ nhận: Đang chạy, Đang học, Hoạt động, Sắp khai giảng (lớp mở) hoặc Đã đóng, Kết thúc, Huỷ (không nạp).');
  end if;
  v_subject := app.import_match_catalog('SUBJECT', coalesce(app.import_txt(p_row, 'mon'), ''));
  if v_subject is null then
    perform app.raise_error('HMT_NAP_MON_SAI', 'Cột mon không có trong danh mục môn.');
  end if;
  if app.import_txt(p_row, 'khoi') !~ '^[0-9]{1,2}$' then
    perform app.raise_error('HMT_NAP_KHOI_SAI', 'Cột khoi phải là số khối, ví dụ 8.');
  end if;
  v_grade := 'K' || lpad(app.import_txt(p_row, 'khoi'), 2, '0'); -- allow-number: độ rộng 2 chữ số của mã khối
  if not exists (select from app.catalog_item where catalog_code = 'GRADE' and code = v_grade and is_active) then
    perform app.raise_error('HMT_NAP_KHOI_SAI', 'Khối không có trong danh mục khối.');
  end if;
  -- Bốn cột mới (Q-187): thiếu thì báo lỗi, không đoán.
  if app.import_txt(p_row, 'nam_hoc') is null or app.import_txt(p_row, 'so_buoi') is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu cột nam_hoc hoặc so_buoi.');
  end if;
  if v_loai is not null and app.fold_text(v_loai) like '%rieng%' then
    v_type := 'LR';
    -- Luật mig 771: lớp riêng cũng chia Cơ bản/Nâng cao (chỉ đặt lúc tạo). phan_loai trống thì Cơ bản như mig 771 làm với lớp riêng có sẵn.
    v_private := upper(coalesce(app.import_txt(p_row, 'phan_loai'), 'CB'));
    if v_private not in ('CB', 'NC') then
      perform app.raise_error('HMT_NAP_THIEU_COT', 'Lớp riêng: cột phan_loai là CB, NC hoặc để trống (Cơ bản).');
    end if;
    if app.import_txt(p_row, 'phan_loai') is null then
      v_warnings := v_warnings || to_jsonb('Lớp riêng chưa ghi phan_loai: đặt Cơ bản.'::text);
    end if;
  else
    v_type := upper(coalesce(app.import_txt(p_row, 'phan_loai'), ''));
    if v_type not in ('CB', 'NC') then
      perform app.raise_error('HMT_NAP_THIEU_COT', 'Lớp chung cần cột phan_loai là CB hoặc NC.');
    end if;
    v_level := upper(coalesce(app.import_txt(p_row, 'trinh_do'), ''));
    if not exists (select from app.catalog_item where catalog_code = 'LEVEL' and code = v_level and is_active) then
      perform app.raise_error('HMT_NAP_THIEU_COT', 'Lớp chung cần cột trinh_do có trong danh mục trình độ (ví dụ A).');
    end if;
  end if;
  v_total := app.import_num(p_row, 'so_buoi')::integer;
  if v_total <= 0 then
    perform app.raise_error('HMT_NAP_SO_SAI', 'Cột so_buoi phải lớn hơn 0 (số buổi còn lại kể từ ngày chốt).');
  end if;
  -- Hình thức học (mig 574, cột hinh_thuc không bắt buộc): theo danh mục STUDY_MODE; trống thì Offline.
  v_mode := 'OFF';
  if app.import_txt(p_row, 'hinh_thuc') is not null then
    v_mode := app.import_match_catalog('STUDY_MODE', app.import_txt(p_row, 'hinh_thuc'));
    if v_mode is null then
      perform app.raise_error('HMT_NAP_HINH_THUC_SAI', 'Cột hinh_thuc không có trong danh mục hình thức học (Offline, Online...).');
    end if;
  end if;
  -- Luật R-LOP-13 (3.1): buổi đầu không trước ngày khai giảng: sinh buổi từ ngày muộn hơn trong (ngày chốt, ngày khai giảng).
  v_first := greatest(v_cutover, coalesce(app.import_date(p_row, 'ngay_khai_giang', false), v_cutover));
  v_slots := app.import_parse_schedule(app.import_txt(p_row, 'lich_hoc'), v_first);
  -- Giáo viên (Q-187, sửa 08/12): ghép theo mã nhân viên cũ lưu khi nạp Người dùng (legacy_staff_code); không thấy thì theo mã nhân sự 'GV' + ma_gv
  -- hoặc đúng ma_gv như cũ. Không thấy thì cảnh báo và để trống.
  if v_gv is not null then
    select id into v_teacher from app.user_account where legacy_staff_code = v_gv and student_code is null and parent_code is null order by created_at limit 1;
    if v_teacher is null then
      select id into v_teacher from app.user_account where staff_code in ('GV' || v_gv, upper(v_gv)) order by created_at limit 1;
    end if;
  end if;
  if v_teacher is null then
    v_no_teacher := true;
    v_warnings := v_warnings || to_jsonb('Chưa ghép được giáo viên (ma_gv) cho lớp này.'::text);
  else
    select jsonb_agg(s || jsonb_build_object('teacher_id', v_teacher)) into v_slots from jsonb_array_elements(v_slots) s;
  end if;
  v_created := app.create_class(jsonb_build_object('branch_id', v_branch, 'year_code', app.import_txt(p_row, 'nam_hoc'), 'subject_code', v_subject,
    'grade_code', v_grade, 'class_type_code', v_type, 'level_code', v_level,
    'max_students', coalesce(app.import_num(p_row, 'si_so_toi_da', false), 0)::integer,
    'start_date', coalesce(app.import_date(p_row, 'ngay_khai_giang', false), v_cutover), 'total_sessions', v_total,
    'legacy_ref', v_legacy, 'slots', v_slots, 'delivery_mode_code', v_mode, 'private_type_code', v_private));
  perform app.transition_class((v_created ->> 'id')::uuid, 'DA_TRINH');
  perform app.transition_class((v_created ->> 'id')::uuid, 'DA_XAC_NHAN');
  perform app.transition_class((v_created ->> 'id')::uuid, 'DA_DUYET');
  return jsonb_build_object('status', 'HOP_LE', 'code', v_created ->> 'code', 'message', null, 'warnings', v_warnings,
                            'no_teacher', v_no_teacher, 'legacy_ref', v_legacy);
end;
$$;

select set_config('hmt.migration', '', false);
