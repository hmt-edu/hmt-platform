-- Migration 834 (Code A, 13/12/2026, Chat giao 23:35 «ưu tiên 1»): dữ liệu mẫu CS5 đủ để rà màn cổng Giáo viên.
-- Vấn đề (Ra soát 23:05): bộ «Dữ liệu mẫu của tôi» có lớp mẫu khai giảng sau một tuần nên thiếu: (a) buổi đang trong giờ điểm danh (S03 «đến giờ»),
--   (b) buổi gần hạn hoàn tất (S03a «sắp hết hạn»), (c) buổi KIỂM TRA đã chốt có em chờ chấm (S08), (d) thông báo cho người tạo bộ (GV19).
-- Làm gì: CHỈ khi người tạo bộ là Giáo viên hoặc Trợ giảng, app.demo_make_teacher_portal(bộ, cơ sở) dùng lại ba buổi chưa dạy của lớp mẫu (đã có cờ mẫu và demo_data_item nên «Xoá bộ» gỡ được, mig 833):
--   (a) buổi hôm nay (mig 668) dời giờ bắt đầu về trước lúc tạo bộ một nửa mốc nhắc (teacher_attendance_remind_minutes), Đã chốt, chưa điểm danh em nào;
--   (b) buổi kế đã KẾT THÚC từ nửa hạn hoàn tất (teacher_session_complete_hours), Đã chốt, đã điểm danh, CHƯA nội dung, nhận xét, BTVN;
--   (c) buổi kế nữa thành buổi KIỂM TRA hai ngày trước, Đã chốt, 3 em mẫu có mặt, chưa chấm điểm;
--   (d) bốn thông báo [MẪU] cho người tạo bộ (loại có sẵn: Nhắc hoàn tất buổi, Được nhắc tên), một cái đã đọc.
-- Không viết cứng phút, giờ: mọi mốc đọc từ tham số cài đặt theo cơ sở. Không gọi hàm trừ giờ, không đổi giờ của học sinh.
-- Luật an toàn: như mig 666, 668 (khoá STAGING và công tắc qua app.demo_assert_caller_set; hàm con không cấp cho giao diện). Bản chạy thật không có dòng STAGING nên bị chặn.
-- Chỉ mục: không thêm (đọc theo class_id, session_id đã có chỉ mục). Hàm tạo bộ giữ nguyên bản 666, thêm một khối bọc lỗi gọi hàm mới.
select set_config('hmt.migration', 'on', false);

-- app.demo_mark_attendance(buổi, lớp, cơ sở, em, trạng thái): nội bộ, thêm dòng điểm danh mẫu cho một em (trạng thái null = chưa điểm danh).
create or replace function app.demo_add_attendance(p_session uuid, p_class uuid, p_branch uuid, p_student uuid, p_status text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
begin
  insert into app.session_attendance (session_id, class_id, branch_id, student_id, enrollment_id, teacher_status_code, teacher_marked_by, teacher_marked_at, created_by, updated_by)
  select p_session, p_class, p_branch, p_student, e.id, p_status, case when p_status is null then null else v_user end,
         case when p_status is null then null else now() end, v_user, v_user
    from app.enrollment e where e.student_id = p_student and e.is_demo
   order by e.created_at limit 1
  on conflict (session_id, student_id) do nothing;
end;
$$;
revoke all on function app.demo_add_attendance(uuid, uuid, uuid, uuid, text) from public, anon, authenticated;

-- Đặt ngày giờ một buổi mẫu: kết thúc lúc p_end (giờ Việt Nam), dài p_len; không vượt qua nửa đêm (cắt về 00:00 / 23:59).
create or replace function app.demo_place_session(p_session uuid, p_end timestamp, p_len interval)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_end_t time := p_end::time;
  v_start_t time;
begin
  if v_end_t < time '00:01' then
    v_end_t := time '00:01';
  end if;
  v_start_t := case when v_end_t - p_len >= time '00:00' and v_end_t >= (time '00:00' + p_len) then v_end_t - p_len else time '00:00' end;
  update app.class_session set session_date = p_end::date, start_time = v_start_t, end_time = v_end_t, is_manual = true where id = p_session;
end;
$$;
revoke all on function app.demo_place_session(uuid, timestamp, interval) from public, anon, authenticated;

create or replace function app.demo_make_teacher_portal(p_set_id uuid, p_branch_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_class app.class;
  v_now timestamp := now() at time zone 'Asia/Ho_Chi_Minh';
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_remind integer := app.get_setting_int('teacher_attendance_remind_minutes', p_branch_id)::integer;
  v_hours integer := app.get_setting_int('teacher_session_complete_hours', p_branch_id)::integer;
  v_len constant interval := interval '90 minutes'; -- allow-number: độ dài buổi mẫu theo lịch lớp mẫu
  v_students uuid[];
  v_later uuid[];
  v_a uuid;
  v_b uuid;
  v_c uuid;
  v_k integer;
  v_start timestamp;
begin
  perform app.demo_assert_caller_set(p_set_id, p_branch_id, null);
  -- Chỉ khi người tạo bộ là Giáo viên hoặc Trợ giảng (Chat 23:35): bộ của vai khác giữ nguyên như mig 660, 668 (bài kiểm cũ không đổi).
  if not exists (select 1 from app.user_role r where r.user_id = v_user and r.is_active and r.role_code in ('TEACHER', 'TA')) then
    return;
  end if;
  -- Lớp mẫu đã duyệt của bộ; không có thì bỏ qua, không báo lỗi cả bộ.
  select c.* into v_class from app.class c
    join app.demo_data_item i on i.entity_type = 'CLASS' and i.entity_id = c.id and i.set_id = p_set_id
   where c.is_demo and c.status_code = 'DA_DUYET' order by c.created_at limit 1;
  if v_class.id is null then
    return;
  end if;
  select array_agg(e.student_id order by e.created_at, e.id) into v_students
    from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.class_id = v_class.id
   where e.is_demo;
  if coalesce(array_length(v_students, 1), 0) < 1 then
    return;
  end if;
  -- (a) buổi hôm nay còn Nháp (mig 668); (b), (c) hai buổi Nháp kế tiếp ở tương lai.
  select s0.id into v_a from app.class_session s0
   where s0.class_id = v_class.id and s0.is_demo and s0.session_date = v_today and s0.status_code = 'NHAP' order by s0.start_time limit 1;
  select array_agg(x.id order by x.session_date, x.start_time) into v_later
    from (select s1.id, s1.session_date, s1.start_time from app.class_session s1
           where s1.class_id = v_class.id and s1.is_demo and s1.status_code = 'NHAP' and s1.session_date > v_today
           order by s1.session_date, s1.start_time limit 2) x; -- allow-number: hai buổi cho (b) và (c)
  v_b := v_later[1];
  v_c := v_later[2]; -- allow-number: chỉ số buổi (c) trong mảng

  -- (a) Đang trong giờ điểm danh (S03 «Đến giờ»): bắt đầu cách đây nửa mốc nhắc, Đã chốt, chưa điểm danh em nào.
  if v_a is not null then
    v_start := v_now - make_interval(mins => v_remind / 2); -- allow-number: nửa mốc nhắc, để còn trước mốc «sắp hết hạn»
    -- Giờ bắt đầu trong ngày hôm nay (sát nửa đêm thì cắt về 00:00 hoặc 23:59 cho khỏi sang ngày khác).
    update app.class_session set session_date = v_today, is_manual = true,
           start_time = case when v_start::date = v_today then v_start::time else time '00:00' end,
           end_time = case when v_start::date = v_today and v_start::time < time '23:59' - v_len then v_start::time + v_len else time '23:59' end
     where id = v_a;
    for v_k in 1 .. array_length(v_students, 1) loop
      perform app.demo_add_attendance(v_a, v_class.id, p_branch_id, v_students[v_k], null);
    end loop;
    update app.class_session set status_code = 'DA_CHOT', closed_at = now() - make_interval(mins => v_remind / 2) where id = v_a; -- allow-number: như trên
  end if;

  -- (b) Gần hạn hoàn tất (S03a «Sắp quá hạn»): đã kết thúc từ nửa hạn hoàn tất; đã điểm danh, chưa nội dung, nhận xét, BTVN.
  if v_b is not null then
    perform app.demo_place_session(v_b, v_now - make_interval(hours => greatest(v_hours / 2, 1)), v_len); -- allow-number: nửa hạn, tối thiểu 1 giờ
    for v_k in 1 .. array_length(v_students, 1) loop
      perform app.demo_add_attendance(v_b, v_class.id, p_branch_id, v_students[v_k], 'CO_MAT');
    end loop;
    update app.class_session set status_code = 'DA_CHOT', closed_at = now() - make_interval(hours => v_hours), attendance_done_at = now() where id = v_b;
  end if;

  -- (c) Buổi KIỂM TRA đã chốt, 3 em mẫu có mặt, chờ chấm (S08): hai ngày trước, giờ như lịch lớp.
  if v_c is not null then
    update app.class_session set type_code = 'KIEM_TRA', session_date = v_today - 2, is_manual = true where id = v_c; -- allow-number: hai ngày trước
    insert into app.session_exam (session_id, branch_id, scope_text, max_score, entry_mode, created_by, updated_by)
    values (v_c, p_branch_id, '[MẪU] Kiểm tra giữa kỳ', app.get_setting_int('exam_default_max_score', p_branch_id), 'TONG', v_user, v_user)
    on conflict (session_id) do nothing;
    for v_k in 1 .. least(array_length(v_students, 1), 3) loop -- allow-number: ba em mẫu
      perform app.demo_add_attendance(v_c, v_class.id, p_branch_id, v_students[v_k], 'CO_MAT');
    end loop;
    update app.class_session set status_code = 'DA_CHOT', closed_at = now() - make_interval(hours => v_hours), attendance_done_at = now() where id = v_c;
  end if;

  -- Đánh lại số buổi theo ngày, giờ để «Buổi n» khớp thứ tự thật (cùng cách app.generate_class_sessions).
  update app.class_session x set session_no = n.rn
    from (select id, row_number() over (order by session_date, start_time, id) as rn
            from app.class_session
           where class_id = v_class.id and status_code in ('NHAP', 'DA_CHOT', 'DONE', 'HUY_CO_PHI')) n
   where x.id = n.id and x.session_no is distinct from n.rn;

  -- (d) Thông báo [MẪU] cho người tạo bộ (GV19: chuông và danh sách). Loại có sẵn; một thông báo đã đọc.
  if v_user is not null then
    if v_b is not null then
      insert into app.notification (user_id, kind, title, entity_type, entity_id)
      values (v_user, 'NHAC_HOAN_TAT_BUOI', '[MẪU] Buổi học đã kết thúc, còn thiếu nội dung, nhận xét, BTVN', 'CLASS_SESSION', v_b);
    end if;
    if v_c is not null then
      insert into app.notification (user_id, kind, title, entity_type, entity_id)
      values (v_user, 'NHAC_HOAN_TAT_BUOI', '[MẪU] Buổi kiểm tra còn em chờ chấm điểm', 'CLASS_SESSION', v_c);
    end if;
    insert into app.notification (user_id, kind, title, entity_type, entity_id)
    values (v_user, 'MENTION', '[MẪU] Bạn được nhắc tên ở lớp mẫu', 'CLASS', v_class.id);
    insert into app.notification (user_id, kind, title, entity_type, entity_id, read_at)
    values (v_user, 'MENTION', '[MẪU] Bạn được nhắc tên ở hồ sơ một học sinh mẫu', 'STUDENT', v_students[1], now());
  end if;
end;
$$;
revoke all on function app.demo_make_teacher_portal(uuid, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Hàm tạo bộ: giữ nguyên bản 666, thêm một khối bọc lỗi gọi app.demo_make_teacher_portal (sau mảnh p1).
-- Lỗi ở mảnh mới không làm hỏng cả bộ: ghi chú vào notice của bộ.
-- ---------------------------------------------------------------------------
create or replace function app.create_demo_data_set()
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_branch uuid := app.current_branch_id();
  v_id uuid;
begin
  -- Luật (1): khoá môi trường và công tắc.
  perform app.assert_demo_data_allowed();
  if v_user is null or not app.current_user_active() then
    perform app.raise_error('HMT_DEMO_CHUA_DANG_NHAP', 'Cần đăng nhập để tạo dữ liệu mẫu.');
  end if;
  if v_branch is null then
    perform app.raise_error('HMT_DEMO_THIEU_CO_SO', 'Chọn cơ sở trước khi tạo dữ liệu mẫu.');
  end if;
  -- Luật (5): hạn mức theo người và theo cơ sở (chỉ tính bộ chưa xoá).
  if (select count(*) from app.demo_data_set where created_by = v_user and status_code = 'DANG_DUNG')
       >= app.get_setting_int('demo_data_max_per_user') then
    perform app.raise_error('HMT_DEMO_QUA_HAN_MUC_NGUOI', 'Bạn đã có đủ số bộ dữ liệu mẫu cho phép. Xoá bớt một bộ trước.');
  end if;
  if (select count(*) from app.demo_data_set where branch_id = v_branch and status_code = 'DANG_DUNG')
       >= app.get_setting_int('demo_data_max_per_branch') then
    perform app.raise_error('HMT_DEMO_QUA_HAN_MUC_CO_SO', 'Cơ sở này đã có đủ số bộ dữ liệu mẫu cho phép. Xoá bớt một bộ trước.');
  end if;
  insert into app.demo_data_set (branch_id, created_by, updated_by)
  values (v_branch, v_user, v_user)
  returning id into v_id;
  -- Đợt 2: đổ chuỗi dữ liệu cố định vào bộ v_id tại đây (mỗi mảnh một hàm con).
  perform app.demo_make_leads(v_id, v_branch);
  perform app.demo_make_sales(v_id, v_branch);
  perform app.demo_make_education(v_id, v_branch);
  perform app.demo_make_sessions(v_id, v_branch);
  perform app.demo_make_p1(v_id, v_branch);
  -- Mig 834: dữ liệu cho cổng Giáo viên.
  begin
    perform app.demo_make_teacher_portal(v_id, v_branch);
  exception when others then
    update app.demo_data_set set notice = concat_ws(' ', notice, 'Đã bỏ qua: dữ liệu cho cổng Giáo viên (thiếu danh mục, quyền hoặc công tắc).') where id = v_id;
  end;
  return v_id;
end;
$$;

select set_config('hmt.migration', '', false);
