-- Migration 998 (Chat 00:10 23/12): buổi mẫu «đến giờ điểm danh» của bộ dữ liệu mẫu giáo viên bị bỏ khi tạo bộ sát nửa đêm.
-- Gốc: app.demo_make_teacher_portal (mig 835) tính giờ bắt đầu buổi (a) = bây giờ trừ nửa mốc nhắc. Từ 00:00 tới khoảng 00:20 giờ VN
-- giờ đó lùi sang hôm qua, hàm cắt khung thành 00:00–23:59 (cả ngày), luôn trùng buổi khác của người dạy, demo_place_slot từ chối,
-- buổi (a) bị bỏ: giáo viên chỉ nhận 2 buổi Đã chốt thay vì 3 (bài 835 ca 2). Staging tạo bộ mẫu lúc đó cũng thiếu buổi.
-- Sửa: tách phép tính khung ra app.demo_attendance_window; sát nửa đêm khung là 00:00 tới 00:00 + độ dài buổi. Không đổi gì khác.
select set_config('hmt.migration', 'on', false);

-- app.demo_attendance_window(bây giờ giờ VN, mốc nhắc phút, độ dài buổi): khung giờ HÔM NAY của buổi mẫu (a) «đến giờ điểm danh».
-- Bắt đầu cách đây nửa mốc nhắc, dài một buổi, nằm gọn trong ngày.
-- Luật mig 998: giờ bắt đầu lùi sang hôm qua (sát nửa đêm) thì khung là 00:00 tới 00:00 + độ dài; sát cuối ngày thì cắt ở 23:59.
-- Nội bộ, không ai gọi thẳng; immutable để bài kiểm thử truyền giờ bất kỳ.
create function app.demo_attendance_window(p_now timestamp, p_remind_minutes integer, p_len interval, out start_time time, out end_time time)
language sql
immutable
set search_path = ''
as $$
  -- Giờ bắt đầu = bây giờ trừ nửa mốc nhắc (như mig 835), tính một lần ở w.
  select case when w.st::date = p_now::date then w.st::time else time '00:00' end,
         case when w.st::date <> p_now::date then time '00:00' + p_len
              when w.st::time < time '23:59' - p_len then w.st::time + p_len
              else time '23:59' end
    from (select p_now - make_interval(mins => p_remind_minutes / 2) as st) w; -- allow-number: nửa mốc nhắc
$$;
revoke all on function app.demo_attendance_window(timestamp, integer, interval) from public, anon, authenticated;

-- app.demo_make_teacher_portal: bản mig 835, chỉ đổi khung giờ buổi (a) khi sát nửa đêm (đoạn «Mig 998»).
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
  v_s time;
  v_e time;
  v_d date;
  v_as_teacher boolean;
  v_skip text[] := '{}';
  v_code constant text := 'HMT_TRUNG_GIO_NGUOI_DAY';
begin
  perform app.demo_assert_caller_set(p_set_id, p_branch_id, null);
  -- Chỉ khi người tạo bộ là Giáo viên hoặc Trợ giảng (Chat 23:35): bộ của vai khác giữ nguyên như mig 660, 668 (bài kiểm cũ không đổi).
  if not exists (select 1 from app.user_role r where r.user_id = v_user and r.is_active and r.role_code in ('TEACHER', 'TA')) then
    return;
  end if;
  -- Giáo viên đứng tên người dạy, trợ giảng đứng tên trợ giảng (mig 835).
  v_as_teacher := exists (select 1 from app.user_role r where r.user_id = v_user and r.is_active and r.role_code = 'TEACHER');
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
    -- Mig 998: khung giờ tính ở hàm riêng app.demo_attendance_window (kiểm thử được ở mọi giờ, kể cả sát nửa đêm).
    select w.start_time, w.end_time into v_s, v_e from app.demo_attendance_window(v_now, v_remind, v_len) w;
    -- Luật trùng giờ người dạy (mig 835): gán người tạo bộ làm người dạy; trùng giờ thì dời một độ dài buổi, không dời được thì bỏ buổi này.
    if app.demo_place_slot(v_a, v_today, v_s, v_e, v_user, v_as_teacher, v_len) then
      for v_k in 1 .. array_length(v_students, 1) loop
        perform app.demo_add_attendance(v_a, v_class.id, p_branch_id, v_students[v_k], null);
      end loop;
      update app.class_session set status_code = 'DA_CHOT', closed_at = now() - make_interval(mins => v_remind / 2) where id = v_a; -- allow-number: như trên
    else
      v_skip := array_append(v_skip, 'buổi đến giờ điểm danh');
      v_a := null;
    end if;
  end if;

  -- (b) Gần hạn hoàn tất (S03a «Sắp quá hạn»): đã kết thúc từ nửa hạn hoàn tất; đã điểm danh, chưa nội dung, nhận xét, BTVN.
  if v_b is not null then
    v_start := v_now - make_interval(hours => greatest(v_hours / 2, 1)); -- allow-number: nửa hạn, tối thiểu 1 giờ
    v_d := v_start::date;
    v_e := greatest(v_start::time, time '00:01');
    v_s := case when v_e >= time '00:00' + v_len then v_e - v_len else time '00:00' end;
    if app.demo_place_slot(v_b, v_d, v_s, v_e, v_user, v_as_teacher, v_len) then
      for v_k in 1 .. array_length(v_students, 1) loop
        perform app.demo_add_attendance(v_b, v_class.id, p_branch_id, v_students[v_k], 'CO_MAT');
      end loop;
      update app.class_session set status_code = 'DA_CHOT', closed_at = now() - make_interval(hours => v_hours), attendance_done_at = now() where id = v_b;
    else
      v_skip := array_append(v_skip, 'buổi gần hạn hoàn tất');
      v_b := null;
    end if;
  end if;

  -- (c) Buổi KIỂM TRA đã chốt, 3 em mẫu có mặt, chờ chấm (S08): hai ngày trước, giờ như lịch lớp.
  if v_c is not null then
    -- Giữ giờ như lịch lớp (null = giữ), dời về hai ngày trước.
    if app.demo_place_slot(v_c, v_today - 2, null, null, v_user, v_as_teacher, v_len) then -- allow-number: hai ngày trước
      update app.class_session set type_code = 'KIEM_TRA' where id = v_c;
      insert into app.session_exam (session_id, branch_id, scope_text, max_score, entry_mode, created_by, updated_by)
      values (v_c, p_branch_id, '[MẪU] Kiểm tra giữa kỳ', app.get_setting_int('exam_default_max_score', p_branch_id), 'TONG', v_user, v_user)
      on conflict (session_id) do nothing;
      for v_k in 1 .. least(array_length(v_students, 1), 3) loop -- allow-number: ba em mẫu
        perform app.demo_add_attendance(v_c, v_class.id, p_branch_id, v_students[v_k], 'CO_MAT');
      end loop;
      update app.class_session set status_code = 'DA_CHOT', closed_at = now() - make_interval(hours => v_hours), attendance_done_at = now() where id = v_c;
    else
      v_skip := array_append(v_skip, 'buổi kiểm tra chờ chấm');
      v_c := null;
    end if;
  end if;
  if array_length(v_skip, 1) is not null then
    update app.demo_data_set set notice = concat_ws(' ', notice, 'Đã bỏ qua vì trùng giờ người dạy (' || v_code || '): ' || array_to_string(v_skip, ', ') || '.') where id = p_set_id;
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
    -- Chỉ nhắc tên ở lớp, học sinh khi người nhận đang dạy ít nhất một buổi của lớp (mig 835, để bấm thông báo mở được).
    if exists (select 1 from app.class_session s where s.class_id = v_class.id and (s.teacher_id = v_user or s.assistant_id = v_user)) then
      insert into app.notification (user_id, kind, title, entity_type, entity_id)
      values (v_user, 'MENTION', '[MẪU] Bạn được nhắc tên ở lớp mẫu', 'CLASS', v_class.id);
      insert into app.notification (user_id, kind, title, entity_type, entity_id, read_at)
      values (v_user, 'MENTION', '[MẪU] Bạn được nhắc tên ở hồ sơ một học sinh mẫu', 'STUDENT', v_students[1], now());
    end if;
  end if;
end;
$$;
revoke all on function app.demo_make_teacher_portal(uuid, uuid) from public, anon, authenticated;

select set_config('hmt.migration', '', false);
