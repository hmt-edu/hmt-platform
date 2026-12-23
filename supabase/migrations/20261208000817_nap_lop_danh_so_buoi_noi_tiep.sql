-- Code C (08/12/2026, KHO 3.3b, migration 817): lớp nạp từ hệ thống cũ đánh số buổi nối tiếp (anh chốt 08/12 16:43, câu 2; Chat 17:20).
-- class.legacy_sessions_done = số buổi đã học ở hệ thống cũ trước ngày chốt (lớp tạo mới: 0, không đổi gì).
-- total_sessions vẫn là TỔNG số buổi của khoá; sinh buổi chỉ sinh phần còn lại; số buổi chính = legacy_sessions_done + thứ tự;
-- số buổi đã học (cổng Giáo viên) cộng phần đã học ở hệ thống cũ.
select set_config('hmt.migration', 'on', false);

-- Không sửa được ở màn Lớp (save_class_info không nhận trường này); chỉ nạp dữ liệu ghi. Không cần chỉ mục: chỉ đọc theo id lớp.
alter table app.class add column legacy_sessions_done integer not null default 0;
alter table app.class add constraint class_legacy_sessions_done_check check (legacy_sessions_done >= 0);
comment on column app.class.legacy_sessions_done is 'Số buổi đã học ở hệ thống cũ (lớp nạp); buổi trong hệ thống đánh số tiếp từ số này.';

create or replace function app.generate_class_sessions(p_class_id uuid, p_from date)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  c app.class;
  v_slots jsonb;
  v_kept integer;
  v_made integer;
begin
  select * into c from app.class where id = p_class_id;
  -- Mig 817: lớp nạp từ hệ thống cũ đã học legacy_sessions_done buổi trước ngày chốt; chỉ sinh phần còn lại của tổng số buổi.
  -- Luật R-LOP-10: buổi Nháp từ ngày áp dụng, chưa chỉnh lẻ tay, bị thay.
  update app.class_session set status_code = 'DA_THAY'
   where class_id = p_class_id and status_code = 'NHAP' and not is_manual and session_date >= p_from;
  select count(*) into v_kept from app.class_session
   where class_id = p_class_id and status_code in ('NHAP', 'DA_CHOT', 'DONE', 'HUY_CO_PHI')
     and app.session_type_numbered(type_code); -- học bù, bổ trợ không chiếm số buổi chính (A-23-18)
  select coalesce(jsonb_agg(jsonb_build_object('start_time', s.start_time, 'end_time', s.end_time,
                                               'repeat_weeks', s.repeat_weeks, 'first_date', s.first_date, 'id', s.id)), '[]'::jsonb)
    into v_slots from app.class_slot s where s.class_id = p_class_id and s.is_active;
  -- Sinh mới: mỗi dòng lịch trỏ về khung (slot_no là thứ tự trong mảng); lấy giáo viên, trợ giảng, phòng từ khung.
  with sched as (
    select * from app.compute_class_schedule(c.branch_id, greatest(p_from, c.start_date), greatest(c.total_sessions - c.legacy_sessions_done - v_kept, 0), v_slots)
  ), ins as (
    insert into app.class_session (class_id, branch_id, slot_id, session_date, start_time, end_time, teacher_id, assistant_id, room_id)
    select c.id, c.branch_id, (v_slots -> sc.slot_no ->> 'id')::uuid, sc.session_date, sc.start_time, sc.end_time,
           sl.teacher_id, sl.assistant_id, sl.room_id
      from sched sc join app.class_slot sl on sl.id = (v_slots -> sc.slot_no ->> 'id')::uuid
    returning 1
  )
  select count(*) into v_made from ins;
  -- Đánh lại số buổi chính theo ngày, giờ (A-23-18: học bù, bổ trợ không chiếm số).
  perform app.renumber_class_sessions(p_class_id);
  update app.class set expected_end_date = (select max(session_date) from app.class_session
                                             where class_id = p_class_id and status_code in ('NHAP', 'DA_CHOT', 'DONE', 'HUY_CO_PHI')
                                               and app.session_type_numbered(type_code))
   where id = p_class_id;
  return v_made;
end;
$$;

create or replace function app.renumber_class_sessions(p_class_id uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  -- Buổi chính: số theo ngày, giờ. Buổi bù, bổ trợ: không số.
  -- Mig 817: lớp nạp đánh số nối tiếp sau số buổi đã học ở hệ thống cũ (anh chốt 08/12); lớp thường legacy_sessions_done = 0.
  update app.class_session x set session_no = n.rn
    from (select id, (select c.legacy_sessions_done from app.class c where c.id = p_class_id)
                     + row_number() over (order by session_date, start_time, id) as rn
            from app.class_session
           where class_id = p_class_id and status_code in ('NHAP', 'DA_CHOT', 'DONE', 'HUY_CO_PHI') and app.session_type_numbered(type_code)) n
   where x.id = n.id and x.session_no is distinct from n.rn;
  update app.class_session x set session_no = null
   where x.class_id = p_class_id and x.session_no is not null
     and not app.session_type_numbered(x.type_code);
$$;

create or replace function app.teacher_class_progress(p_class_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  c app.class;
begin
  select * into c from app.class where id = p_class_id;
  -- Luật R-GV-08: chỉ lớp được phân công cho người gọi (lớp không tồn tại cũng trả cùng một lỗi).
  if c.id is null or app.permission_scope('CLASS', 'XEM') is null or not app.is_assigned_to_class(c.id) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lớp này hoặc lớp không tồn tại.');
  end if;
  return jsonb_build_object(
    -- Mig 817: cộng số buổi đã học ở hệ thống cũ (lớp nạp).
    'done_sessions', c.legacy_sessions_done + (select count(*)::int from app.class_session s where s.class_id = c.id and s.status_code in ('DA_CHOT', 'DONE')),
    'planned_sessions', c.total_sessions);
end;
$$;

create or replace function app.teacher_my_classes(p_include_ended boolean default false, p_limit integer default null, p_offset integer default 0,
                                                  p_search text default null, p_subject_code text default null, p_grade_code text default null,
                                                  p_state text default null, p_branch_id uuid default null, p_group_by text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_limit integer;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_search text := nullif(app.fold_text(btrim(coalesce(p_search, ''))), '');
begin
  if app.permission_scope('CLASS', 'XEM') is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lớp.');
  end if;
  -- 761: giá trị lọc, nhóm hợp lệ.
  if p_state is not null and p_state not in ('CHUA_KHAI_GIANG', 'DANG_HOC', 'DA_KET_THUC') then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Trạng thái lớp không hợp lệ.');
  end if;
  if p_group_by is not null and p_group_by not in ('SUBJECT', 'GRADE', 'STATE', 'BRANCH') then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Cách nhóm lớp không hợp lệ.');
  end if;
  v_limit := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  return (
    with mine as (
      select sl.class_id from app.class_slot sl where sl.is_active and (sl.teacher_id = v_uid or sl.assistant_id = v_uid)
      union
      select s.class_id from app.class_session s where s.teacher_id = v_uid or s.assistant_id = v_uid
    ), k as (
      select c.*, case when c.status_code = 'DA_DONG' then 'DA_KET_THUC'
                       when c.start_date > v_today then 'CHUA_KHAI_GIANG' else 'DANG_HOC' end as state
        from mine join app.class c on c.id = mine.class_id
       where c.status_code not in ('HUY', 'TU_CHOI')
    ), f as (
      -- 761: lọc trạng thái lớp: có p_state thì đúng trạng thái đó (kể cả Đã kết thúc); không có thì như cũ (ẩn Đã kết thúc trừ khi p_include_ended).
      select k.*, case p_group_by when 'SUBJECT' then k.subject_code when 'GRADE' then k.grade_code
                                  when 'STATE' then k.state when 'BRANCH' then k.branch_id::text end as group_key
        from k
       where (case when p_state is not null then k.state = p_state else coalesce(p_include_ended, false) or k.state <> 'DA_KET_THUC' end)
         and (p_subject_code is null or k.subject_code = p_subject_code)
         and (p_grade_code is null or k.grade_code = p_grade_code)
         and (p_branch_id is null or k.branch_id = p_branch_id)
         -- 761: tìm theo mã lớp và tên lớp (môn + khối, như «Toán K08»), không dấu.
         and (v_search is null or k.search_text like '%' || v_search || '%'
              or app.fold_text(concat_ws(' ', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = k.subject_code),
                                              (select ci.name from app.catalog_item ci where ci.catalog_code = 'GRADE' and ci.code = k.grade_code)))
                 like '%' || v_search || '%')
    ), page as (
      -- 761: có nhóm thì xếp theo nhóm rồi mã lớp (danh sách nhóm và Kanban cùng thứ tự).
      select * from f order by f.group_key nulls last, f.code, f.id limit v_limit offset greatest(coalesce(p_offset, 0), 0)
    )
    select jsonb_build_object(
      'total', (select count(*) from f),
      -- 761: số lớp mỗi nhóm trên toàn tập đã lọc (không theo trang), cho Kanban và tiêu đề nhóm. Không nhóm thì mảng rỗng.
      'groups', coalesce((select jsonb_agg(jsonb_build_object('key', g.group_key, 'name', g.name, 'count', g.n) order by g.group_key nulls last)
                            from (select f.group_key, count(*) as n,
                                         case p_group_by
                                           when 'SUBJECT' then (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = f.group_key)
                                           when 'GRADE' then (select ci.name from app.catalog_item ci where ci.catalog_code = 'GRADE' and ci.code = f.group_key)
                                           when 'BRANCH' then (select b.name from app.branch b where b.id::text = f.group_key)
                                         end as name
                                    from f where p_group_by is not null group by f.group_key) g), '[]'::jsonb),
      'rows', coalesce((select jsonb_agg(jsonb_build_object(
                  'class_id', p.id, 'class_code', p.code,
                  -- 761: mã để giao diện nhóm, lọc (không tiền, SĐT, phụ huynh: R-GV-13).
                  'subject_code', p.subject_code, 'grade_code', p.grade_code, 'branch_id', p.branch_id, 'group_key', p.group_key,
                  'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = p.subject_code),
                  'grade_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'GRADE' and ci.code = p.grade_code),
                  'branch_name', (select b.name from app.branch b where b.id = p.branch_id),
                  'slots', coalesce((select jsonb_agg(jsonb_build_object('weekday', sl.weekday, 'start_time', sl.start_time, 'end_time', sl.end_time)
                                       order by sl.weekday, sl.start_time)
                                       from app.class_slot sl where sl.class_id = p.id and sl.is_active), '[]'::jsonb),
                  -- Mig 817: cộng số buổi đã học ở hệ thống cũ (lớp nạp).
        'done_sessions', p.legacy_sessions_done + (select count(*) from app.class_session s where s.class_id = p.id and s.status_code = 'DONE'),
                  'total_sessions', p.total_sessions,
                  'student_count', (select count(distinct e.student_id) from app.enrollment_class ec
                                      join app.enrollment e on e.id = ec.enrollment_id where ec.class_id = p.id and ec.end_date is null),
                  'attendance', (select jsonb_build_object('present', count(*) filter (where x.present), 'total', count(*) filter (where x.marked),
                                   'rate', round(100.0 * count(*) filter (where x.present) / nullif(count(*) filter (where x.marked), 0), 1)) -- allow-number: phần trăm
                                   from app.session_student_facts(app.teacher_class_scope_sessions(p.id)) x),
                  'my_role', case
                     when exists (select from app.class_slot sl where sl.class_id = p.id and sl.is_active and sl.teacher_id = v_uid) then 'GIAO_VIEN'
                     when exists (select from app.class_slot sl where sl.class_id = p.id and sl.is_active and sl.assistant_id = v_uid) then 'TRO_GIANG'
                     when exists (select from app.class_session s where s.class_id = p.id and s.teacher_id = v_uid) then 'DAY_THAY'
                     else 'TRO_GIANG' end,
                  'state', p.state)
                  order by p.group_key nulls last, p.code, p.id) from page p), '[]'::jsonb)));
end;
$$;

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
    'start_date', coalesce(app.import_date(p_row, 'ngay_khai_giang', false), v_cutover), 'total_sessions', v_done + v_total,
    'legacy_ref', v_legacy, 'slots', v_slots, 'delivery_mode_code', v_mode, 'private_type_code', v_private));
  -- Ghi số buổi đã học trước khi duyệt (lúc duyệt mới sinh buổi).
  update app.class set legacy_sessions_done = v_done where id = (v_created ->> 'id')::uuid;
  perform app.transition_class((v_created ->> 'id')::uuid, 'DA_TRINH');
  perform app.transition_class((v_created ->> 'id')::uuid, 'DA_XAC_NHAN');
  perform app.transition_class((v_created ->> 'id')::uuid, 'DA_DUYET');
  return jsonb_build_object('status', 'HOP_LE', 'code', v_created ->> 'code', 'message', null, 'warnings', v_warnings,
                            'no_teacher', v_no_teacher, 'legacy_ref', v_legacy);
end;
$$;

select set_config('hmt.migration', '', false);
