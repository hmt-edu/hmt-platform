-- Migration 927 (Code A, 22/12/2026, mức CAO, Chat giao 01:49 22/12, chặn Migrate nạp CS1/CS5): nạp LỚP RIÊNG không có lịch học.
-- Trước: app.import_one_class (mig 817) bắt mọi lớp có cột lich_hoc; lớp riêng ở hệ thống cũ nhiều lớp chưa có lịch cố định nên cả dòng lớp hỏng,
-- kéo theo ghi danh của lớp đó báo «Không tìm thấy lớp».
-- Luật mới (Chat chốt):
--   - Lớp riêng (loai_lop có chữ «riêng») để trống lich_hoc: tạo lớp ở Đã duyệt, KHÔNG sinh buổi, cảnh báo «Cần xem: lớp riêng chưa có lịch, xếp lịch tay.».
--   - Lớp chung để trống lich_hoc: vẫn lỗi HMT_NAP_LICH_SAI như cũ. Lịch ghi sai dạng: vẫn lỗi với mọi loại lớp.
--   - Ghi danh vào lớp đó nạp bình thường (app.import_one_enrollment không đổi; giờ còn lại giữ theo file).
-- Chỉ thay app.import_one_class (chép nguyên bản mig 817, đổi các chỗ có ghi «Mig 927»). Không đổi bảng, không đổi quyền, không thêm chỉ mục.
select set_config('hmt.migration', 'on', false);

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
  -- Mig 817 (anh chốt 08/12, 3.1 câu 2): cột so_buoi_da_hoc (không bắt buộc) là số buổi đã học ở hệ thống cũ; buổi sinh mới đánh số nối tiếp.
  -- Trống thì 0 (đánh số từ 1). Cột tong_so_buoi (không bắt buộc) phải bằng so_buoi_da_hoc + so_buoi; tổng số buổi của lớp là tổng này.
  v_done := coalesce(app.import_num(p_row, 'so_buoi_da_hoc', false), 0)::integer;
  if v_done < 0 then
    perform app.raise_error('HMT_NAP_SO_SAI', 'Cột so_buoi_da_hoc không được âm.');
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
  if v_type = 'LR' and app.import_txt(p_row, 'lich_hoc') is null then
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
  if v_teacher is null then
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
    'legacy_ref', v_legacy, 'slots', v_slots, 'delivery_mode_code', v_mode, 'private_type_code', v_private));
  -- Ghi số buổi đã học trước khi duyệt (lúc duyệt mới sinh buổi).
  update app.class set legacy_sessions_done = v_done where id = (v_created ->> 'id')::uuid;
  if v_no_schedule then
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

select set_config('hmt.migration', '', false);
