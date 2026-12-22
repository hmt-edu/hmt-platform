-- Migration 966 (Code A, 22/12/2026, mức CAO; Chat giao 17:42, OK a–d lúc 17:5x): nạp LỚP RIÊNG đã kết thúc để đối từng dòng.
-- Lý do: anh yêu cầu đối từng dòng; 221 lớp riêng «Kết thúc» (CS1 34, CS2 122, CS4 52, CS5 13) đang bị bỏ qua (HMT_NAP_LOP_DONG). Mọi ghi danh ở đó
-- là Dừng hoặc Hoàn thành (Chat đã đếm).
-- Luật mới:
--   a. Lớp riêng «Kết thúc», «Đã kết thúc», «Đã đóng» nạp ở Đã đóng: đặt thẳng trạng thái (không Duyệt → không sinh buổi; không qua chặn R-LOP-04),
--      sự kiện Đóng có lý do, không cần lich_hoc, so_buoi được 0 (so_buoi_da_hoc phải > 0), ngay_ket_thuc (không bắt buộc) vào expected_end_date.
--   b. Ghi danh của lớp đã đóng: chỉ Dừng hoặc Hoàn thành (khác thì HMT_NAP_LOP_DA_DONG). Sổ giờ 0, không đơn đầu kỳ; số giờ, tiền của file giữ ở
--      dòng đối chiếu; còn giờ hoặc tiền thì «Cần xem» (Migrate lập danh sách cho cơ sở).
--   c. Dòng xếp lớp đã đóng: Dừng ra lớp ngày dừng (lý do DUNG); Hoàn thành ra lớp ngày dừng hoặc ngày kết thúc lớp (KET_THUC). Thiếu ngày thì không
--      tạo dòng xếp lớp, không lấy ngày chốt: [DUNG_THIEU_NGAY] (mig 947) hoặc [HOAN_THANH_THIEU_NGAY].
--   d. Lớp chung đã đóng / kết thúc và lớp Huỷ vẫn không nạp. Lớp chung «Đóng» = ngừng tuyển (Q-127) như cũ.
--   Nit Tester (#1628): app.import_enrollment_reattach đặt lại môn của ghi danh theo lớp được gắn.
-- Thay app.import_one_class (bản mig 959), app.import_one_enrollment_one và app.import_enrollment_reattach (bản mig 961). Không đổi bảng, quyền.
select set_config('hmt.migration', 'on', false);

create or replace function app.import_enrollment_reattach(p_enrollment_id uuid, p_class_id uuid, p_status text, p_row jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  c app.class;
  v_start date := app.import_date(p_row, 'ngay_vao_lop', p_status in ('DANG_HOC', 'BAO_LUU'));
  v_warnings jsonb := '[]'::jsonb;
begin
  select * into c from app.class where id = p_class_id;
  update app.enrollment set status_code = p_status, start_date = coalesce(v_start, start_date), delivery_mode_code = c.delivery_mode_code,
         subject_code = c.subject_code -- mig 966 (nit Tester): môn theo lớp được gắn
   where id = p_enrollment_id;
  insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
  values (p_enrollment_id, c.id, c.branch_id, coalesce(v_start, app.get_setting('opening_balance_date', c.branch_id)::date));
  if p_status = 'BAO_LUU' then
    v_warnings := app.import_enrollment_hold(p_enrollment_id, p_row);
  end if;
  update app.legacy_enrollment_check set class_id = c.id where enrollment_id = p_enrollment_id and class_id is null;
  return v_warnings;
end;
$$;
revoke execute on function app.import_enrollment_reattach(uuid, uuid, text, jsonb) from public, anon, authenticated;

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
  v_done integer;
  v_created jsonb;
  v_warnings jsonb := '[]'::jsonb;
  v_no_teacher boolean := false;
  v_loai text := app.import_txt(p_row, 'loai_lop');
  v_no_schedule boolean := false;
  v_group_name text := app.import_txt(p_row, 'ten_nhom');
  v_group uuid;
  v_ended boolean := false;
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
  -- Luật mig 966 (Chat 17:42, OK 17:5x 22/12; anh yêu cầu đối từng dòng): LỚP RIÊNG «Kết thúc», «Đã kết thúc», «Đã đóng» nay NẠP, ở Đã đóng.
  -- Lớp chung đã đóng / kết thúc và mọi lớp Huỷ vẫn không nạp như cũ (lớp chung «Đóng» = ngừng tuyển, đã quy đổi Đang chạy ở bộ gom, Q-127).
  if v_fold in ('ket thuc', 'da ket thuc', 'da dong') and v_loai is not null and app.fold_text(v_loai) like '%rieng%' then
    v_ended := true;
  elsif v_fold in ('da dong', 'dong', 'dong lop', 'ket thuc', 'da ket thuc', 'huy', 'da huy') then
    perform app.raise_error('HMT_NAP_LOP_DONG', 'Lớp đã đóng: không nạp (ghi danh còn giờ của lớp này nạp ở trạng thái Chờ xếp lớp).');
  end if;
  if not v_ended and v_fold not in ('dang chay', 'dang hoc', 'hoat dong', 'dang hoat dong', 'sap khai giang', 'chua khai giang') then -- mig 966: lớp riêng đã kết thúc qua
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
  -- Luật mig 959 (R-LOP-14, Q-130): cột ten_nhom gắn lớp vào nhóm lớp (tạo nếu chưa có, cùng cơ sở + khối); chỉ lớp Đại số, Hình học.
  if v_group_name is not null then
    if v_subject not in ('DAI', 'HINH') then
      perform app.raise_error('HMT_NAP_NHOM_SAI', 'Cột ten_nhom chỉ dùng cho lớp Đại số hoặc Hình học.');
    end if;
    v_group := app.import_class_group(v_branch, v_grade, v_group_name);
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
  -- Mig 966: lớp đã kết thúc được ghi so_buoi = 0 (không còn buổi); tổng số buổi (đã học + còn lại) vẫn phải lớn hơn 0 ở dưới.
  if v_total < 0 or (v_total = 0 and not v_ended) then
    perform app.raise_error('HMT_NAP_SO_SAI', 'Cột so_buoi phải lớn hơn 0 (số buổi còn lại kể từ ngày chốt).');
  end if;
  -- Mig 817 (anh chốt 08/12, 3.1 câu 2): cột so_buoi_da_hoc (không bắt buộc) là số buổi đã học ở hệ thống cũ; buổi sinh mới đánh số nối tiếp.
  -- Trống thì 0 (đánh số từ 1). Cột tong_so_buoi (không bắt buộc) phải bằng so_buoi_da_hoc + so_buoi; tổng số buổi của lớp là tổng này.
  v_done := coalesce(app.import_num(p_row, 'so_buoi_da_hoc', false), 0)::integer;
  if v_done < 0 then
    perform app.raise_error('HMT_NAP_SO_SAI', 'Cột so_buoi_da_hoc không được âm.');
  end if;
  if v_ended and v_done + v_total <= 0 then
    perform app.raise_error('HMT_NAP_SO_SAI', 'Lớp đã kết thúc: cần so_buoi_da_hoc (số buổi đã học) lớn hơn 0.');
  end if;
  if app.import_num(p_row, 'tong_so_buoi', false) is not null and app.import_num(p_row, 'tong_so_buoi', false)::integer <> v_done + v_total then
    perform app.raise_error('HMT_NAP_SO_SAI', 'Cột tong_so_buoi phải bằng so_buoi_da_hoc cộng so_buoi (số buổi còn lại).');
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
  -- Mig 927 (Chat 01:49 22/12): LỚP RIÊNG được để trống lich_hoc: vẫn tạo lớp, không sinh buổi, cảnh báo «Cần xem» để xếp lịch tay.
  -- Lớp chung vẫn bắt buộc lịch (import_parse_schedule báo HMT_NAP_LICH_SAI như cũ). Lịch có ghi mà sai dạng thì vẫn lỗi, kể cả lớp riêng.
  -- Mig 966: lớp đã kết thúc không sinh buổi nên không đọc lịch (không cần lich_hoc, có ghi cũng bỏ qua).
  if v_ended then
    v_slots := '[]'::jsonb;
  elsif v_type = 'LR' and app.import_txt(p_row, 'lich_hoc') is null then
    v_no_schedule := true;
    v_slots := '[]'::jsonb;
    v_warnings := v_warnings || to_jsonb('Cần xem: lớp riêng chưa có lịch, xếp lịch tay.'::text);
  else
    v_slots := app.import_parse_schedule(app.import_txt(p_row, 'lich_hoc'), v_first);
  end if;
  -- Giáo viên (Q-187, sửa 08/12): ghép theo mã nhân viên cũ lưu khi nạp Người dùng (legacy_staff_code); không thấy thì theo mã nhân sự 'GV' + ma_gv
  -- hoặc đúng ma_gv như cũ. Không thấy thì cảnh báo và để trống.
  if v_gv is not null then
    select id into v_teacher from app.user_account where legacy_staff_code = v_gv and student_code is null and parent_code is null order by created_at limit 1;
    if v_teacher is null then
      select id into v_teacher from app.user_account where staff_code in ('GV' || v_gv, upper(v_gv)) order by created_at limit 1;
    end if;
  end if;
  if v_teacher is null and not v_ended then
    v_no_teacher := true;
    v_warnings := v_warnings || to_jsonb('Chưa ghép được giáo viên (ma_gv) cho lớp này.'::text);
  else
    -- Mig 927: khung giờ rỗng thì jsonb_agg trả null; giữ mảng rỗng.
    select coalesce(jsonb_agg(s || jsonb_build_object('teacher_id', v_teacher)), '[]'::jsonb) into v_slots from jsonb_array_elements(v_slots) s;
  end if;
  v_created := app.create_class(jsonb_build_object('branch_id', v_branch, 'year_code', app.import_txt(p_row, 'nam_hoc'), 'subject_code', v_subject,
    'grade_code', v_grade, 'class_type_code', v_type, 'level_code', v_level,
    'max_students', coalesce(app.import_num(p_row, 'si_so_toi_da', false), 0)::integer,
    'start_date', coalesce(app.import_date(p_row, 'ngay_khai_giang', false), v_cutover), 'total_sessions', v_done + v_total,
    'legacy_ref', v_legacy, 'slots', v_slots, 'delivery_mode_code', v_mode, 'private_type_code', v_private,
    'group_id', v_group)); -- mig 959: nhóm lớp (null = không nhóm)
  -- Ghi số buổi đã học trước khi duyệt (lúc duyệt mới sinh buổi).
  update app.class set legacy_sessions_done = v_done where id = (v_created ->> 'id')::uuid;
  if v_ended then
    -- Mig 966: không đi đường Duyệt → Đóng (Duyệt sinh buổi từ ngày chốt; Đóng chặn khi còn em còn giờ, R-LOP-04, mà ghi danh nạp sau lớp).
    -- Đặt thẳng Đã đóng như mig 927 đặt thẳng Đã duyệt; ghi sự kiện Đóng kèm lý do; ngày kết thúc lớp (ngay_ket_thuc, không bắt buộc) vào
    -- expected_end_date để ghi danh Hoàn thành lấy làm ngày ra lớp. Không sinh buổi; lớp Đã đóng không vào lớp đang chạy, sắp hết giờ, tái tục.
    update app.class set status_code = 'DA_DONG', expected_end_date = coalesce(app.import_date(p_row, 'ngay_ket_thuc', false), expected_end_date)
     where id = (v_created ->> 'id')::uuid;
    perform app.class_add_event((v_created ->> 'id')::uuid, 'DONG', 'NHAP', 'DA_DONG', 'Nạp dữ liệu cũ: lớp riêng đã kết thúc.');
    v_warnings := v_warnings || to_jsonb('Lớp riêng đã kết thúc: nạp ở Đã đóng, không sinh buổi [LOP_KET_THUC].'::text);
  elsif v_no_schedule then
    -- Mig 927: không đi đường Trình → Xác nhận → Duyệt vì R-LOP-03 bắt trình lớp phải có khung giờ. Lớp nạp là lớp đang chạy ở hệ thống cũ:
    -- đặt thẳng Đã duyệt, ghi sự kiện Duyệt kèm lý do, KHÔNG sinh buổi. Xếp lịch tay sau ở màn Lớp (save_class_timetable với lớp Đã duyệt
    -- tự sinh buổi từ ngày áp dụng, đánh số nối tiếp legacy_sessions_done).
    update app.class set status_code = 'DA_DUYET' where id = (v_created ->> 'id')::uuid;
    perform app.class_add_event((v_created ->> 'id')::uuid, 'DUYET', 'NHAP', 'DA_DUYET', 'Nạp dữ liệu cũ: lớp riêng chưa có lịch, xếp lịch tay.');
  else
    perform app.transition_class((v_created ->> 'id')::uuid, 'DA_TRINH');
    perform app.transition_class((v_created ->> 'id')::uuid, 'DA_XAC_NHAN');
    perform app.transition_class((v_created ->> 'id')::uuid, 'DA_DUYET');
  end if;
  return jsonb_build_object('status', 'HOP_LE', 'code', v_created ->> 'code', 'message', null, 'warnings', v_warnings,
                            'no_teacher', v_no_teacher, 'legacy_ref', v_legacy);
end;
$$;
revoke execute on function app.import_one_class(jsonb) from public, anon, authenticated;

create or replace function app.import_one_enrollment_one(p_row jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_student_ref text := app.import_txt(p_row, 'hoc_sinh_ma_cu');
  v_class_ref text := app.import_txt(p_row, 'ma_lop_cu');
  v_legacy text;
  v_existing text;
  st app.student;
  c app.class;
  v_closed boolean := false;
  v_status text;
  v_start date;
  v_planned numeric;
  v_studied numeric;
  v_remaining numeric;
  v_hours numeric;
  v_id uuid;
  v_code text;
  v_warnings jsonb := '[]'::jsonb;
  v_amount bigint;
  v_money numeric;
  v_stop jsonb;
  v_block text;
  v_branch uuid;
  v_file_status text;
  v_more jsonb;
  v_end date;
begin
  if v_student_ref is null or v_class_ref is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu cột hoc_sinh_ma_cu hoặc ma_lop_cu.');
  end if;
  -- Luật R-GIO-04 (3.1): mã ghi danh cũ phân biệt hai ghi danh cùng em cùng lớp; trùng mã cũ thì bỏ qua (R-V2-30).
  v_legacy := coalesce(app.import_txt(p_row, 'ma_ghi_danh_cu'), v_student_ref || '|' || v_class_ref);
  select id, code into v_id, v_existing from app.enrollment where legacy_ref = v_legacy limit 1;
  if v_existing is not null then
    -- Mig 928: dòng trùng mà file là Dừng: sửa ghi danh đã nạp nhầm Chờ xếp lớp (đủ điều kiện), không thì «Cần xem».
    if app.import_enrollment_status(app.import_txt(p_row, 'tinh_trang_moi')) = 'DUNG' then
      select status_code into v_status from app.enrollment where id = v_id;
      if v_status = 'CHO_XEP_LOP' then
        v_block := app.import_enrollment_fix_stop_block(v_id);
        if v_block is null then
          begin
            v_stop := app.import_enrollment_stop_check(p_row);
          exception when others then
            v_block := 'dòng file sai ngày dừng hoặc lý do dừng'; -- mig 947: thiếu ngày dừng không còn chặn
          end;
        end if;
        if v_block is null then
          perform app.import_enrollment_fix_stop(v_id, v_stop);
          v_warnings := to_jsonb('Đã sửa: Chờ xếp lớp → Dừng (mig 928): giờ còn lại về 0, huỷ đơn đầu kỳ nếu có, tạo phiếu dừng.'::text);
        else
          v_warnings := to_jsonb('Cần xem: file là Dừng nhưng ghi danh đang Chờ xếp lớp, chưa sửa (' || v_block || ').');
        end if;
        v_warnings := jsonb_build_array(v_warnings);
        -- Mig 947: dòng sửa thiếu ngày dừng thì kèm cảnh báo [DUNG_THIEU_NGAY] (và thiếu lý do) của bước kiểm.
        if v_block is null then
          v_warnings := v_warnings || (v_stop -> 'warnings');
        end if;
      end if;
    -- Mig 961 (Chat 16:00 22/12, Q-127): dòng trùng mà file là Đang học / Bảo lưu / Đã xếp lớp, ghi danh trên máy Chờ xếp lớp vì lớp từng báo
    -- HMT_NAP_LOP_DONG, nay lớp đã nạp: gắn vào lớp với ngày vào lớp và tình trạng như file (đủ điều kiện), không thì «Cần xem».
    else
      v_file_status := app.import_enrollment_status(app.import_txt(p_row, 'tinh_trang_moi'));
      select status_code into v_status from app.enrollment where id = v_id;
      select * into c from app.class where legacy_ref = v_class_ref and status_code <> 'HUY' limit 1;
      if v_file_status in ('DANG_HOC', 'BAO_LUU', 'DA_XEP_LOP') and v_status = 'CHO_XEP_LOP' and c.id is not null
         and exists (select 1 from app.import_row_result x where x.kind = 'LOP' and x.legacy_ref = v_class_ref and x.error_code = 'HMT_NAP_LOP_DONG') then
        v_block := app.import_enrollment_reattach_block(v_id, c.id);
        if v_block is null then
          begin
            v_more := app.import_enrollment_reattach(v_id, c.id, v_file_status, p_row);
          exception when others then
            v_block := 'dòng file thiếu hoặc sai ngày vào lớp, ngày bảo lưu';
          end;
        end if;
        if v_block is null then
          v_warnings := jsonb_build_array('Đã sửa: Chờ xếp lớp → gắn vào lớp đã nạp (mig 961), tình trạng và ngày vào lớp như file.'::text) || v_more;
        else
          v_warnings := jsonb_build_array('Cần xem: lớp nay đã nạp, ghi danh đang Chờ xếp lớp, chưa gắn lại (' || v_block || ').');
        end if;
      end if;
    end if;
    return jsonb_build_object('status', 'TRUNG', 'code', v_existing, 'message', null, 'warnings', v_warnings);
  end if;
  select * into st from app.student where legacy_ref = v_student_ref order by created_at, id limit 1;
  if st.id is null then
    perform app.raise_error('HMT_NAP_HOC_SINH_CHUA_CO', 'Không tìm thấy học sinh theo hoc_sinh_ma_cu. Nạp tab Học sinh trước.');
  end if;
  -- Mig 928: đọc tình trạng trước khi tìm lớp (ghi danh Dừng không cần lớp).
  v_status := app.import_enrollment_status(app.import_txt(p_row, 'tinh_trang_moi'));
  select * into c from app.class where legacy_ref = v_class_ref limit 1;
  if c.id is null then
    -- Lớp đóng không nạp (mig 812): lần nạp Lớp gần nhất của mã này báo HMT_NAP_LOP_DONG thì ghi danh về Chờ xếp lớp.
    select coalesce(x.error_code = 'HMT_NAP_LOP_DONG', false) into v_closed from app.import_row_result x
     where x.kind = 'LOP' and x.legacy_ref = v_class_ref order by x.created_at desc limit 1;
    -- Luật mig 928 (Chat 03:15 22/12): ghi danh Dừng không cần lớp (lớp cũ đã đóng hoặc không nạp): nạp Dừng 0 giờ, không báo thiếu lớp.
    if not coalesce(v_closed, false) and v_status <> 'DUNG' then
      perform app.raise_error('HMT_NAP_LOP_CHUA_CO', 'Không tìm thấy lớp theo ma_lop_cu. Nạp tab Lớp trước.');
    end if;
  end if;
  -- Luật mig 966: lớp đã đóng (lớp riêng đã kết thúc) chỉ nhận ghi danh Dừng hoặc Hoàn thành.
  if c.status_code = 'DA_DONG' and v_status not in ('DUNG', 'HOAN_THANH') then
    perform app.raise_error('HMT_NAP_LOP_DA_DONG', 'Lớp đã kết thúc: ghi danh chỉ được là Dừng hoặc Hoàn thành.');
  end if;
  -- Luật mig 947 (Chat OK 15:25 22/12; R-CRM-28, R-GD-10): học sinh học ở lớp của cơ sở khác cơ sở tiếp nhận vẫn nạp.
  -- Ghi danh theo cơ sở LỚP (như app.move_enrollment_class khi chuyển cơ sở), hồ sơ học sinh giữ cơ sở tiếp nhận.
  -- Không có lớp (Dừng, lớp đóng không nạp) thì ghi danh theo cơ sở học sinh như cũ.
  v_branch := coalesce(c.branch_id, st.branch_id);
  if c.id is not null and st.branch_id is distinct from c.branch_id then
    v_warnings := v_warnings || to_jsonb('Học sinh thuộc cơ sở khác cơ sở lớp: ghi danh theo cơ sở lớp, hồ sơ học sinh giữ cơ sở tiếp nhận [HS_KHAC_CO_SO_LOP].'::text);
  end if;
  -- Luật phạm vi (mig 947): quản trị chỉ có quyền ở cơ sở của mình thì chỉ nạp ghi danh vào cơ sở đó (cơ sở của ghi danh).
  if app.permission_scope('ADMIN', 'TAO') = 'CO_SO' and not (v_branch = any (app.my_branch_ids()::uuid[])) then
    perform app.raise_error('HMT_NAP_NGOAI_CO_SO', 'Chỉ nạp được ghi danh vào lớp của cơ sở mình.');
  end if;
  -- 922: ghi danh «Dừng»: kiểm ngày dừng, lý do trước khi ghi gì (app.import_enrollment_stop_check).
  if v_status = 'DUNG' then
    v_stop := app.import_enrollment_stop_check(p_row);
    v_warnings := v_warnings || (v_stop -> 'warnings');
  end if;
  if v_status = 'CHO_XEP_LOP' and app.import_txt(p_row, 'tinh_trang_moi') is null then
    v_warnings := v_warnings || to_jsonb('Tình trạng trống: đặt Chờ xếp lớp.'::text);
  end if;
  -- Luật mig 928: lớp cũ đã đóng chỉ chuyển Chờ xếp lớp với ghi danh KHÔNG phải Dừng (Dừng giữ Dừng, 0 giờ, có phiếu dừng như 922).
  if coalesce(v_closed, false) and v_status <> 'DUNG' then
    v_status := 'CHO_XEP_LOP';
    v_warnings := v_warnings || to_jsonb('Lớp cũ đã đóng (không nạp): ghi danh nạp ở Chờ xếp lớp.'::text);
  end if;
  v_planned := app.import_num(p_row, 'gio_du_kien');
  v_studied := app.import_num(p_row, 'gio_da_hoc');
  v_remaining := app.import_num(p_row, 'gio_con_lai');
  -- Luật Q-253 (H6 mặc định): giờ còn lại không âm; học vượt giờ đã mua phải xử lý ở file nguồn trước khi nạp.
  if v_remaining < 0 then
    perform app.raise_error('HMT_NAP_GIO_AM', 'Giờ còn lại không được âm. Sửa số dư trong file nguồn rồi nạp lại.');
  end if;
  -- Luật R-V2-32: số dư giờ phải khớp dự kiến trừ đã học (sai lệch tối đa 0,01 giờ do làm tròn).
  if abs(v_remaining - (v_planned - v_studied)) > 0.01 then -- allow-number: sai số làm tròn của giờ học
    perform app.raise_error('HMT_NAP_GIO_LECH', 'Giờ còn lại phải bằng giờ dự kiến trừ giờ đã học.');
  end if;
  -- Luật đơn đầu kỳ (anh chốt 23:49): cột học phí còn dư BẮT BUỘC, số đồng không âm; thiếu thì dòng Lỗi (không có đường nhập tay).
  -- Tiền còn lại không gộp vào thu thừa của Số dư.
  if app.import_txt(p_row, 'hoc_phi_con_du_dong') is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu giá trị cột hoc_phi_con_du_dong (học phí còn dư của ghi danh, đồng; không còn thì ghi 0).');
  end if;
  v_money := app.import_num(p_row, 'hoc_phi_con_du_dong');
  -- 821: tiền có phần lẻ (giá trị sau khi app.import_num đọc ô) không ép bigint im lặng (làm tròn); báo lỗi như app.import_money (mig 217),
  -- cùng câu, chỉ nêu tên cột, không in giá trị, tên, SĐT, mã cũ.
  if v_money <> trunc(v_money) then
    perform app.raise_error('HMT_NAP_TIEN_SAI', 'Cột hoc_phi_con_du_dong phải là số tiền đồng nguyên, từ 0 trở lên.');
  end if;
  v_amount := v_money::bigint;
  if v_amount < 0 then
    perform app.raise_error('HMT_NAP_TIEN_AM', 'Học phí còn dư không được âm.');
  end if;
  -- 922 (Chat chốt 21/12 22:11): ghi danh Dừng không giữ giờ, không sinh đơn đầu kỳ, không tự xử tiền. Giờ còn lại ghi sổ là 0;
  -- file còn giờ hoặc còn học phí dư thì dòng vẫn nạp, kèm cảnh báo «Cần xem» để người phụ trách xử lý tay.
  -- Mig 966 (Chat OK b 22/12): ghi danh Hoàn thành của lớp đã đóng theo cùng luật như Dừng: sổ giờ 0, không đơn đầu kỳ, số file ở dòng đối chiếu.
  if v_status = 'HOAN_THANH' and c.status_code = 'DA_DONG' then
    if v_remaining > 0 then
      v_warnings := v_warnings || to_jsonb('Cần xem: ghi danh Hoàn thành của lớp đã kết thúc còn giờ ở file; hệ thống ghi giờ còn lại 0.'::text);
    end if;
    if v_amount > 0 then
      v_warnings := v_warnings || to_jsonb('Cần xem: ghi danh Hoàn thành của lớp đã kết thúc còn học phí dư ở file; không tạo đơn đầu kỳ, không tự xử tiền.'::text);
    end if;
  elsif v_status = 'DUNG' then
    if v_remaining > 0 then
      v_warnings := v_warnings || to_jsonb('Cần xem: ghi danh Dừng còn giờ ở file; hệ thống ghi giờ còn lại 0.'::text);
    end if;
    if v_amount > 0 then
      v_warnings := v_warnings || to_jsonb('Cần xem: ghi danh Dừng còn học phí dư ở file; hệ thống không tạo đơn đầu kỳ, không tự xử tiền.'::text);
    end if;
  -- Còn tiền mà hết giờ thì không tính được đơn giá đầu kỳ: sửa ở file nguồn.
  elsif v_amount > 0 and v_remaining = 0 then
    perform app.raise_error('HMT_NAP_TIEN_KHONG_GIO', 'Còn học phí dư nhưng giờ còn lại bằng 0. Sửa file nguồn rồi nạp lại.');
  end if;
  v_hours := app.import_num(p_row, 'thoi_luong_buoi');
  v_start := app.import_date(p_row, 'ngay_vao_lop', v_status in ('DANG_HOC', 'BAO_LUU'));
  v_code := app.issue_enrollment_code();
  insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code, status_code, start_date, legacy_ref, delivery_mode_code)
  values (v_code, st.id, st.parent_id, v_branch, coalesce(c.subject_code, app.import_match_catalog('SUBJECT', coalesce(app.import_txt(p_row, 'mon'), ''))),
          v_status, v_start, v_legacy, c.delivery_mode_code)
  returning id into v_id;
  -- Đã xếp lớp, đang học, bảo lưu: có dòng xếp lớp đang mở. Đã xếp lớp chưa có ngày vào lớp thì lấy ngày chốt của cơ sở.
  if c.id is not null and v_status in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU') then
    insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
    values (v_id, c.id, c.branch_id, coalesce(v_start, app.get_setting('opening_balance_date', c.branch_id)::date));
  end if;
  if v_status = 'BAO_LUU' then
    v_warnings := v_warnings || app.import_enrollment_hold(v_id, p_row);
  end if;
  -- Mig 966 (Chat OK c 22/12): ghi danh của lớp đã đóng có dòng xếp lớp ĐÃ ĐÓNG khi biết ngày ra lớp; không đoán ngày.
  --   Dừng: ra lớp ngày dừng, lý do DUNG; thiếu ngày dừng thì không có dòng xếp lớp (cảnh báo [DUNG_THIEU_NGAY] của bước kiểm).
  --   Hoàn thành: ra lớp ngày dừng (nếu file có), không thì ngày kết thúc lớp; thiếu cả hai thì không có dòng xếp lớp, [HOAN_THANH_THIEU_NGAY].
  --   Ngày vào lớp: ngay_vao_lop, trống thì ngày khai giảng của lớp. Ghi danh vẫn trỏ lớp qua dòng đối chiếu (class_id) trong mọi trường hợp.
  if c.status_code = 'DA_DONG' then
    v_end := case when v_status = 'DUNG' then (v_stop ->> 'stop_date')::date
                  else coalesce(app.import_date(p_row, 'ngay_dung', false), c.expected_end_date) end;
    if v_end is not null then
      if v_end < coalesce(v_start, c.start_date) then
        perform app.raise_error('HMT_NAP_NGAY_SAI', 'Ngày ra lớp (ngày dừng hoặc ngày kết thúc lớp) không được trước ngày vào lớp.');
      end if;
      insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date, end_date, end_reason)
      values (v_id, c.id, c.branch_id, coalesce(v_start, c.start_date), v_end, case when v_status = 'DUNG' then 'DUNG' else 'KET_THUC' end);
    elsif v_status = 'HOAN_THANH' then
      v_warnings := v_warnings || to_jsonb('Cần xem: ghi danh Hoàn thành thiếu ngày dừng và lớp thiếu ngày kết thúc, chưa ghi ngày ra lớp [HOAN_THANH_THIEU_NGAY].'::text);
    end if;
  end if;
  -- Dòng Số dư đầu kỳ, mỗi ghi danh một dòng (R-V2-33).
  -- 922: ghi danh Dừng ghi 0 giờ (dòng đối chiếu giữ số của file).
  perform app.add_opening_hours(v_id, case when v_status = 'DUNG' or c.status_code = 'DA_DONG' then 0 else v_remaining end, 'NAP-' || to_char(now(), 'YYYYMMDD'));
  if v_status = 'DUNG' then
    perform app.import_enrollment_stop_create(v_id, v_stop);
  end if;
  insert into app.legacy_enrollment_check (enrollment_id, branch_id, class_id, student_id, student_legacy_ref, class_legacy_ref, session_hours,
                                           studied_before_hours, planned_hours, studied_hours, remaining_hours, source_tab, source_row)
  values (v_id, v_branch, c.id, st.id, v_student_ref, v_class_ref, v_hours, coalesce(app.import_num(p_row, 'gio_da_hoc_cu', false), 0),
          v_planned, v_studied, v_remaining, app.import_txt(p_row, 'nguon_tab'), nullif(app.import_txt(p_row, 'nguon_dong'), '')::integer);
  -- Đơn đầu kỳ: chỉ khi còn giờ (đơn giá đầu kỳ = tiền còn lại ÷ giờ còn lại).
  if v_remaining > 0 and v_status <> 'DUNG' and c.status_code is distinct from 'DA_DONG' then
    perform app.create_opening_order(v_id, v_remaining, v_amount);
  end if;
  return jsonb_build_object('status', 'HOP_LE', 'code', v_code, 'message', null, 'warnings', v_warnings, 'enrollment_id', v_id);
end;
$$;
revoke execute on function app.import_one_enrollment_one(jsonb) from public, anon, authenticated;

select set_config('hmt.migration', '', false);
