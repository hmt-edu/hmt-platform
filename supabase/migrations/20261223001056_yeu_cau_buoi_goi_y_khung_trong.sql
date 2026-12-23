-- Migration 1056 (Code E, 23/12/2026, Soi UX 2 khung SOI2_YC02_form, SOI2_YC02_xung_dot_gv; Chat cấp số và đồng ý cách gợi ý 16:04):
-- hàm CHỈ ĐỌC cho biểu mẫu tạo yêu cầu buổi (Học bù, Củng cố, Bổ trợ): lịch lớp trong tháng, cảnh báo trùng giờ giáo viên ngay khi
-- chọn ngày giờ (trước khi lưu), và gợi ý khung trống kèm phòng trống. Không ghi gì. Luật chặn trùng giáo viên khi DUYỆT giữ nguyên
-- (R-LOP-08, approve_session_request); cảnh báo ở đây chỉ báo sớm.
-- Chỉ mục dùng lại (không thêm): class_session_class_idx (class_id, session_date, start_time) cho lịch lớp; class_session_teacher_idx,
-- class_session_assistant_idx (…, session_date) cho giờ giáo viên; class_session_room_idx (room_id, session_date) cho phòng; holiday_date_idx.

-- Tham số: số gợi ý khung trống tối đa (không viết cứng).
select set_config('hmt.migration', 'on', false);
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values ('request_slot_suggest_max', 'Số gợi ý khung trống khi tạo yêu cầu buổi', 'INT', 'khung', 1, 10, '3', false, 'VAN_HANH_LOP', 'R-BUOI-10',
        'Biểu mẫu tạo yêu cầu học bù, củng cố, bổ trợ hiện tối đa bấy nhiêu khung trống (ngày, giờ, phòng) để bấm điền.')
on conflict (key) do nothing;
select set_config('hmt.migration', '', false);

-- app.request_teacher_busy(giáo viên, ngày, từ, đến): các buổi giáo viên đã có (dạy chính hoặc trợ giảng) chồng giờ, tình trạng Nháp,
-- Đã chốt, Done (như session_request_clash_check). Nội bộ.
create or replace function app.request_teacher_busy(p_teacher uuid, p_date date, p_start time, p_end time)
returns setof app.class_session
language sql
stable
security definer
set search_path = ''
as $$
  select b.* from app.class_session b
   where p_teacher is not null
     and (b.teacher_id = p_teacher or b.assistant_id = p_teacher)
     and b.session_date = p_date and b.start_time < p_end and p_start < b.end_time
     and b.status_code in ('NHAP', 'DA_CHOT', 'DONE');
$$;

-- app.request_free_room(cơ sở, ngày, từ, đến, phòng ưu tiên): phòng đang dùng của cơ sở không có buổi chồng giờ; phòng ưu tiên
-- (phòng của ca lớp) trước, rồi theo thứ tự danh mục. Rỗng nếu hết phòng. Nội bộ.
create or replace function app.request_free_room(p_branch uuid, p_date date, p_start time, p_end time, p_prefer uuid)
returns app.room
language sql
stable
security definer
set search_path = ''
as $$
  select rm.* from app.room rm
   where rm.branch_id = p_branch and rm.is_active
     and not exists (select from app.class_session b
                      where b.room_id = rm.id and b.session_date = p_date and b.start_time < p_end and p_start < b.end_time
                        and b.status_code in ('NHAP', 'DA_CHOT', 'DONE'))
   order by (rm.id = p_prefer) desc nulls last, rm.sort_order, rm.code
   limit 1;
$$;

-- app.session_request_planner(lớp, tháng, giáo viên, ngày, giờ bắt đầu, giờ kết thúc): dữ liệu cho biểu mẫu tạo yêu cầu buổi.
-- Ai gọi: SESSION · Tạo trong cơ sở của lớp (như tạo yêu cầu). Đầu vào: tháng là một ngày bất kỳ trong tháng (rỗng = tháng này);
-- giáo viên rỗng = giáo viên theo Time Table của lớp (ca đúng thứ của ngày chọn, không có thì ca đầu); ngày giờ rỗng thì không kiểm trùng.
-- Kết quả: {teacher_id, teacher_name, sessions [buổi của lớp trong tháng], teacher_clash [câu cảnh báo], suggestions [khung trống]}.
-- Luật: R-LOP-08 (giáo viên không hai buổi chồng giờ: ở đây chỉ báo), R-LOP-12 (bỏ ngày nghỉ), R-BUOI-10.
create or replace function app.session_request_planner(p_class_id uuid, p_month date, p_teacher_id uuid, p_date date, p_start time, p_end time)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  c app.class;
  -- Mốc hôm nay chung của hệ thống (app.vn_today, mig 999); giờ hiện tại cùng múi giờ Việt Nam.
  v_today date := app.vn_today();
  v_now time := (now() at time zone 'Asia/Ho_Chi_Minh')::time;
  v_from date := date_trunc('month', coalesce(p_month, v_today))::date;
  v_to date := (date_trunc('month', coalesce(p_month, v_today)) + interval '1 month - 1 day')::date;
  v_teacher uuid := p_teacher_id;
begin
  -- Luật quyền: như tạo yêu cầu buổi, trong cơ sở của lớp.
  select * into c from app.class where id = p_class_id;
  if c.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy lớp.');
  end if;
  perform app.assert_can('SESSION', 'TAO', c.branch_id);

  -- Giáo viên: chọn tay, không thì theo Time Table của lớp (ca đúng thứ của ngày chọn trước).
  if v_teacher is null then
    select sl.teacher_id into v_teacher
      from app.class_slot sl
     where sl.class_id = c.id and sl.is_active and sl.teacher_id is not null
     order by (sl.weekday = extract(isodow from coalesce(p_date, v_today))::integer) desc, sl.weekday, sl.start_time
     limit 1;
  end if;

  return jsonb_build_object(
    'teacher_id', v_teacher,
    'teacher_name', (select display_name from app.user_account where id = v_teacher),
    'sessions', app.request_planner_sessions(c.id, v_from, v_to),
    'teacher_clash', case when p_date is null or p_start is null or p_end is null or p_end <= p_start then '[]'::jsonb
                          else app.request_planner_clash(v_teacher, p_date, p_start, p_end) end,
    'suggestions', app.request_planner_suggestions(c, v_teacher, greatest(v_from, v_today), v_to, v_today, v_now));
end;
$$;

-- Buổi của lớp trong khoảng ngày (cho lịch tháng). Nội bộ.
create or replace function app.request_planner_sessions(p_class uuid, p_from date, p_to date)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object('date', s.session_date, 'start_time', to_char(s.start_time, 'HH24:MI'),
           'end_time', to_char(s.end_time, 'HH24:MI'), 'status_code', s.status_code, 'session_no', s.session_no)
           order by s.session_date, s.start_time), '[]'::jsonb)
    from app.class_session s
   where s.class_id = p_class and s.session_date between p_from and p_to and s.status_code in ('NHAP', 'DA_CHOT', 'DONE');
$$;

-- Câu cảnh báo trùng giờ giáo viên (cùng câu với session_request_clash_check). Nội bộ.
create or replace function app.request_planner_clash(p_teacher uuid, p_date date, p_start time, p_end time)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(jsonb_agg(format('Giáo viên %s đã có buổi %s–%s ngày %s (%s).', coalesce(t.display_name, ''),
           to_char(b.start_time, 'HH24:MI'), to_char(b.end_time, 'HH24:MI'), to_char(b.session_date, 'DD/MM/YYYY'), cl.code)
           order by b.start_time), '[]'::jsonb)
    from app.request_teacher_busy(p_teacher, p_date, p_start, p_end) b
    join app.class cl on cl.id = b.class_id
    left join app.user_account t on t.id = p_teacher;
$$;

-- Gợi ý khung trống. Luật (Chat 16:04):
-- 1. Khung giờ lấy từ Time Table của chính lớp (giờ các ca đang dùng), không viết cứng giờ.
-- 2. Ngày từ hôm nay tới hết tháng; bỏ ngày lớp đã có buổi và ngày nghỉ (app.is_holiday); hôm nay thì bỏ giờ đã qua.
-- 3. Giữ khung giáo viên rảnh (không dạy, không trợ giảng buổi chồng giờ) và còn phòng của cơ sở rảnh (phòng của ca ưu tiên).
-- 4. Tối đa request_slot_suggest_max khung, sớm nhất trước. Nội bộ.
create or replace function app.request_planner_suggestions(c app.class, p_teacher uuid, p_from date, p_to date, p_today date, p_now time)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with slots as (
    select distinct on (sl.start_time, sl.end_time) sl.start_time, sl.end_time, sl.room_id
      from app.class_slot sl
     where sl.class_id = c.id and sl.is_active
     order by sl.start_time, sl.end_time, sl.weekday
  ),
  days as (
    select g::date as d from generate_series(p_from, p_to, interval '1 day') g
     where not app.is_holiday(g::date, c.branch_id)
       and not exists (select from app.class_session s where s.class_id = c.id and s.session_date = g::date
                        and s.status_code in ('NHAP', 'DA_CHOT', 'DONE'))
  ),
  cand as (
    select d.d, sl.start_time, sl.end_time, sl.room_id
      from days d cross join slots sl
     where not (d.d = p_today and sl.start_time <= p_now)
       and not exists (select from app.request_teacher_busy(p_teacher, d.d, sl.start_time, sl.end_time))
     order by d.d, sl.start_time
  ),
  pick as (
    select x.d, x.start_time, x.end_time, rm.id as room_id, rm.code as room_code, rm.name as room_name
      from cand x
      cross join lateral (select * from app.request_free_room(c.branch_id, x.d, x.start_time, x.end_time, x.room_id)) rm
     where rm.id is not null
     order by x.d, x.start_time
     limit app.get_setting_int('request_slot_suggest_max', null)
  )
  select coalesce(jsonb_agg(jsonb_build_object('date', p.d, 'start_time', to_char(p.start_time, 'HH24:MI'), 'end_time', to_char(p.end_time, 'HH24:MI'),
           'room_id', p.room_id, 'room_code', p.room_code, 'room_name', p.room_name) order by p.d, p.start_time), '[]'::jsonb)
    from pick p;
$$;

-- Quyền gọi: chỉ session_request_planner (kiểm SESSION · Tạo bên trong). Năm hàm con là security definer, không tự kiểm quyền, nên
-- thu cả của authenticated (mặc định hệ thống cấp execute cho authenticated, xem mig 577, 978), như write_attendance_ops (685), user_in_branch (861).
revoke execute on function app.request_teacher_busy(uuid, date, time, time), app.request_free_room(uuid, date, time, time, uuid),
  app.request_planner_sessions(uuid, date, date), app.request_planner_clash(uuid, date, time, time),
  app.request_planner_suggestions(app.class, uuid, date, date, date, time) from public, anon, authenticated;
revoke execute on function app.session_request_planner(uuid, date, uuid, date, time, time) from public, anon;
grant execute on function app.session_request_planner(uuid, date, uuid, date, time, time) to authenticated;
