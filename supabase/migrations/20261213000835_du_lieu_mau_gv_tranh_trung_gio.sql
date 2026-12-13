-- Migration 835 (Code A, 14/12/2026, Chat giao 01:38 sau Ra soát 00:49): bộ dữ liệu mẫu cho giáo viên không còn mất buổi khi người tạo đã có buổi thật trùng giờ.
-- Vấn đề: mig 668 gán người dạy cho MỌI buổi Nháp từ hôm nay; từ mig 808 trigger chặn giáo viên trùng giờ (HMT_TRUNG_GIO_NGUOI_DAY), nên
--   gv.cs5 đã có buổi thật cùng giờ thì cả câu trượt, mảnh bị nuốt lỗi, buổi mẫu không có giáo viên; mig 834 không kiểm người dạy nên vẫn tạo
--   thông báo trỏ tới buổi người nhận không có quyền (bấm vào đứng im).
-- Sửa (đúng 5 điểm Ra soát đề xuất):
--   (1) app.demo_place_slot: đặt ngày, giờ và người dạy (giáo viên hoặc trợ giảng theo vai người tạo) của một buổi mẫu CÙNG MỘT câu update, sau khi kiểm
--       app.person_session_clash; trùng thì thử dời lùi hoặc tiến một độ dài buổi trong cùng ngày; không dời được thì bỏ buổi đó (trả false) và ghi notice;
--   (2) app.demo_make_teaching_today (668): chỉ gán giáo viên cho buổi KHÔNG trùng, không để một buổi trùng làm hỏng cả mảnh;
--   (3) app.demo_make_teacher_portal (834): dùng demo_place_slot cho ba buổi; thông báo chỉ tạo cho buổi đã đặt xong; nhắc tên ở lớp, học sinh chỉ khi
--       người nhận đang dạy ít nhất một buổi của lớp;
--   (5) notice ghi mã lỗi (HMT_TRUNG_GIO_NGUOI_DAY hoặc mã của lỗi bị nuốt) ở hàm tạo bộ và mảnh p1.
-- Luật an toàn như mig 666, 668, 834 (khoá STAGING; hàm con không cấp cho giao diện). Chỉ mục: không thêm (tra theo chỉ mục class_session_teacher_idx, class_session_assistant_idx có sẵn).
select set_config('hmt.migration', 'on', false);

-- app.demo_place_slot(buổi, ngày, giờ đầu, giờ cuối, người, là giáo viên, độ dài buổi): nội bộ. Giờ null = giữ giờ hiện có của buổi.
-- Kết quả: true nếu đã đặt (kèm gán người dạy); false nếu mọi khung thử (nguyên, lùi, tiến một độ dài buổi) đều trùng buổi khác của người đó.
-- Luật: trùng giờ người dạy (R-LOP-08, mig 808) kiểm trước bằng app.person_session_clash để không phát sinh HMT_TRUNG_GIO_NGUOI_DAY.
create or replace function app.demo_place_slot(p_session uuid, p_date date, p_start time, p_end time, p_person uuid, p_as_teacher boolean, p_len interval)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_s time := p_start;
  v_e time := p_end;
  v_off interval;
  v_ts timestamp;
  v_te timestamp;
begin
  if v_s is null or v_e is null then
    select s.start_time, s.end_time into v_s, v_e from app.class_session s where s.id = p_session;
  end if;
  foreach v_off in array array[interval '0', p_len, -p_len] loop
    v_ts := p_date + v_s + v_off;
    v_te := p_date + v_e + v_off;
    -- Khung phải nằm trong cùng ngày.
    continue when v_ts::date <> p_date or v_te::date <> p_date or v_ts >= v_te;
    if app.person_session_clash(p_person, p_date, v_ts::time, v_te::time, p_session) is null then
      update app.class_session
         set session_date = p_date, start_time = v_ts::time, end_time = v_te::time, is_manual = true,
             teacher_id = case when p_as_teacher then p_person else teacher_id end,
             assistant_id = case when p_as_teacher then assistant_id else p_person end
       where id = p_session;
      return true;
    end if;
  end loop;
  return false;
end;
$$;
revoke all on function app.demo_place_slot(uuid, date, time, time, uuid, boolean, interval) from public, anon, authenticated;

-- app.demo_make_teaching_today(bộ, cơ sở): như mig 668 nhưng mỗi buổi kiểm trùng giờ riêng; buổi trùng giữ nguyên (không người dạy).
create or replace function app.demo_make_teaching_today(p_set_id uuid, p_branch_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_class uuid;
  v_teacher uuid;
  v_next uuid;
  s record;
begin
  select c.id into v_class from app.class c
   where c.is_demo and c.status_code = 'DA_DUYET'
     and c.id in (select entity_id from app.demo_data_item where set_id = p_set_id and entity_type = 'CLASS')
   order by c.created_at limit 1;
  if v_class is null then
    return;
  end if;
  -- Giáo viên: người bấm nếu có vai Giáo viên đang dùng; không thì giáo viên đang dùng đầu tiên của cơ sở.
  select u.id into v_teacher
    from app.user_account u join app.user_role r on r.user_id = u.id and r.role_code = 'TEACHER' and r.is_active
   where u.branch_id = p_branch_id and not u.is_locked
   order by (u.id = auth.uid()) desc, u.login_name limit 1;
  if v_teacher is null then
    perform app.raise_error('HMT_DEMO_THIEU_DANH_MUC', 'Cơ sở chưa có giáo viên đang dùng.');
  end if;
  -- Dời buổi kế tiếp (Nháp) về hôm nay, chỉ khi giáo viên không trùng giờ hôm nay (buổi chưa có người dạy nên dời không bị chặn).
  select x.id into v_next from app.class_session x
   where x.class_id = v_class and x.status_code = 'NHAP' and x.session_date > v_today
   order by x.session_date, x.session_no limit 1;
  if v_next is not null then
    update app.class_session m set session_date = v_today, is_manual = true where m.id = v_next;
  end if;
  -- Gán giáo viên từng buổi chưa dạy; buổi trùng giờ người dạy thì bỏ qua (luật R-LOP-08).
  for s in select x.id, x.session_date, x.start_time, x.end_time from app.class_session x
            where x.class_id = v_class and x.status_code = 'NHAP' and x.session_date >= v_today order by x.session_date, x.start_time loop
    if app.person_session_clash(v_teacher, s.session_date, s.start_time, s.end_time, s.id) is null then
      update app.class_session set teacher_id = v_teacher where id = s.id;
    end if;
  end loop;
end;
$$;
revoke all on function app.demo_make_teaching_today(uuid, uuid) from public, anon, authenticated;

-- app.demo_make_p1: như mig 668, mảnh «buổi dạy hôm nay» ghi mã lỗi vào notice.
create or replace function app.demo_make_p1(p_set_id uuid, p_branch_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_skipped text[] := '{}';
  v_hint text;
  v_state text;
begin
  perform app.demo_assert_caller_set(p_set_id, p_branch_id, null);
  perform set_config('hmt.demo_sales', 'on', true);
  begin
    perform app.demo_make_student_test(p_set_id, p_branch_id);
  exception when others then
    v_skipped := array_append(v_skipped, 'phiếu kiểm tra'::text);
  end;
  begin
    perform app.demo_submit_receipt(p_set_id);
  exception when others then
    v_skipped := array_append(v_skipped, 'phiếu thu chờ duyệt'::text);
  end;
  begin
    perform app.demo_make_waiting_enrollments(p_set_id, p_branch_id);
  exception when others then
    v_skipped := array_append(v_skipped, 'ghi danh chờ xếp lớp'::text);
  end;
  begin
    perform app.demo_make_hold_and_refund(p_set_id, p_branch_id);
  exception when others then
    v_skipped := array_append(v_skipped, 'bảo lưu và hoàn phí chờ duyệt'::text);
  end;
  begin
    perform app.demo_make_pending_review(p_set_id);
  exception when others then
    v_skipped := array_append(v_skipped, 'nhận xét chờ gửi'::text);
  end;
  begin
    perform app.demo_make_teaching_today(p_set_id, p_branch_id);
  exception when others then
    get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
    v_skipped := array_append(v_skipped, 'buổi dạy hôm nay cho giáo viên [' || coalesce(nullif(v_hint, ''), v_state) || ']');
  end;
  if array_length(v_skipped, 1) is not null then
    update app.demo_data_set set notice = concat_ws(' ', notice, 'Đã bỏ qua: ' || array_to_string(v_skipped, ', ') || ' (thiếu danh mục, quyền hoặc công tắc).')
     where id = p_set_id;
  end if;
  perform set_config('hmt.demo_sales', '', true);
exception when others then
  perform set_config('hmt.demo_sales', '', true);
  raise;
end;
$$;
revoke all on function app.demo_make_p1(uuid, uuid) from public, anon, authenticated;

-- app.demo_make_teacher_portal: như mig 834, dùng demo_place_slot (kiểm trùng giờ, gán người dạy) và chỉ thông báo cho buổi đã đặt.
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
    v_start := v_now - make_interval(mins => v_remind / 2); -- allow-number: nửa mốc nhắc, để còn trước mốc «sắp hết hạn»
    -- Giờ bắt đầu trong ngày hôm nay (sát nửa đêm thì cắt về 00:00 hoặc 23:59 cho khỏi sang ngày khác).
    v_s := case when v_start::date = v_today then v_start::time else time '00:00' end;
    v_e := case when v_start::date = v_today and v_start::time < time '23:59' - v_len then v_start::time + v_len else time '23:59' end;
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

-- Hàm tạo bộ: như mig 834, notice ghi mã lỗi của mảnh cổng Giáo viên.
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
  v_hint text;
  v_state text;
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
    get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
    update app.demo_data_set set notice = concat_ws(' ', notice, 'Đã bỏ qua: dữ liệu cho cổng Giáo viên [' || coalesce(nullif(v_hint, ''), v_state) || '] (thiếu danh mục, quyền hoặc công tắc).') where id = v_id;
  end;
  return v_id;
end;
$$;

select set_config('hmt.migration', '', false);
