-- Migration 793 (D-1205-07, anh Trường chốt 05/12): nhận xét giáo viên hiện cho học sinh/phụ huynh khi buổi đã DONE là đủ; bỏ điều kiện parent_sent_at (cờ không còn ai ghi).
-- Đổi app.portal_reviews (chép từ migration 641) và app.ph_home (chép từ migration 653), chỉ bỏ điều kiện parent_sent_at. Không đổi bảng; không xoá cột parent_sent_at.
-- Ai gọi, đầu vào, kết quả, quyền: như hai migration gốc.

create or replace function app.portal_reviews(p_student_id uuid, p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_total bigint;
  v_rows jsonb;
begin
  -- Luật quyền riêng và công tắc Học tập.
  perform app.portal_require_student(p_student_id);

  select count(*) into v_total
    from app.session_student_review r
    join app.session_attendance a on a.id = r.attendance_id
   where a.student_id = p_student_id and a.is_active and a.teacher_status_code in ('CO_MAT', 'DI_MUON')
     and nullif(btrim(coalesce(r.teacher_comment, '')), '') is not null
     and exists (select 1 from app.class_session s0 where s0.id = r.session_id and s0.status_code = 'DONE');

  select coalesce(jsonb_agg(x.j order by x.session_date desc, x.session_no desc), '[]'::jsonb) into v_rows
    from (
      select cs.session_date, cs.session_no,
             jsonb_build_object('session_id', cs.id, 'session_no', cs.session_no, 'session_date', cs.session_date,
                                'class_code', c.code, 'subject_name', sub.name, 'comment', r.teacher_comment) as j
        from app.session_student_review r
        join app.session_attendance a on a.id = r.attendance_id
        join app.class_session cs on cs.id = r.session_id
        join app.class c on c.id = cs.class_id
        left join app.catalog_item sub on sub.catalog_code = c.subject_catalog and sub.code = c.subject_code
       where a.student_id = p_student_id and a.is_active and a.teacher_status_code in ('CO_MAT', 'DI_MUON')
         and nullif(btrim(coalesce(r.teacher_comment, '')), '') is not null
         and cs.status_code = 'DONE'
       order by cs.session_date desc, cs.session_no desc
       limit v_limit offset v_offset
    ) x;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end;
$$;
comment on function app.portal_reviews(uuid, integer, integer) is 'HT-08, PH-02: nhận xét của giáo viên theo buổi cho một học sinh; chỉ đọc; quyền theo app.portal_require_student.';

revoke execute on function app.portal_reviews(uuid, integer, integer) from public, anon;
grant execute on function app.portal_reviews(uuid, integer, integer) to authenticated;

create or replace function app.ph_home()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_children jsonb := '[]'::jsonb;
  v_attention jsonb := '[]'::jsonb;
  v_ticket jsonb;
  c record;
  v_h jsonb;
  v_last jsonb;
  v_new integer;
begin
  -- Không phải phụ huynh hoặc phiên không còn hiệu lực: không có gì để hiện.
  if (select count(*) from app.portal_parent_ids()) = 0 then
    return jsonb_build_object('children', v_children, 'attention', v_attention);
  end if;

  for c in
    select s.id, s.full_name, s.code
      from app.student s
     where s.id in (select app.portal_student_ids())
       and app.feature_enabled('HOC_TAP', s.branch_id)
     order by s.full_name, s.code
  loop
    -- Giờ còn (cùng công thức ph_hours_orders).
    v_h := app.ph_hours_orders(c.id);
    -- Buổi gần nhất đã Done có điểm danh.
    select jsonb_build_object('date', x.session_date, 'class_code', x.class_code, 'status_name', x.status_name) into v_last
      from (select cs.session_date, cl.code as class_code,
                   (select i.name from app.catalog_item i where i.catalog_code = 'ATTENDANCE_STATUS' and i.code = a.teacher_status_code) as status_name
              from app.session_attendance a
              join app.class_session cs on cs.id = a.session_id and cs.status_code = 'DONE'
              join app.class cl on cl.id = cs.class_id
             where a.student_id = c.id and a.is_active
             order by cs.session_date desc, cs.start_time desc limit 1) x;
    -- Nhận xét mới: nhận xét có nội dung trong 14 ngày gần đây.
    select count(*) into v_new
      from app.session_attendance a
      join app.class_session cs on cs.id = a.session_id and cs.status_code = 'DONE' and cs.session_date >= v_today - 14 -- allow-number: cửa sổ «mới» theo khung PH01
      join app.session_student_review r on r.attendance_id = a.id
     -- Anh Trường chốt 05/12 (D-1205-07): buổi Done là đủ, không cần cờ «đã gửi» (parent_sent_at) nữa; nháp (buổi chưa Done) không đếm.
     where a.student_id = c.id and a.is_active and nullif(btrim(coalesce(r.teacher_comment, '')), '') is not null;

    v_children := v_children || jsonb_build_object(
      'id', c.id, 'full_name', c.full_name,
      'classes', (select coalesce(jsonb_agg(cl.code order by cl.code), '[]'::jsonb)
                    from app.enrollment e
                    join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
                    join app.class cl on cl.id = ec.class_id
                   where e.student_id = c.id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')),
      'hours_left', v_h -> 'hours_left', 'is_low', v_h -> 'is_low', 'projected_end', v_h -> 'projected_end',
      'last_session', v_last, 'new_reviews', v_new);

    if (v_h ->> 'is_low')::boolean and (v_h ->> 'hours_left')::numeric > 0 then
      v_attention := v_attention || jsonb_build_object('kind', 'GIO_THAP', 'student_id', c.id, 'student_name', c.full_name,
                       'hours_left', v_h -> 'hours_left', 'projected_end', v_h -> 'projected_end');
    end if;
  end loop;

  -- Đề nghị, khiếu nại chưa đóng (bước 1 đến 3), mới cập nhật trước.
  for v_ticket in
    select jsonb_build_object('kind', 'DE_NGHI', 'ticket_id', t.id, 'title', t.title, 'student_id', t.student_id,
             'step', case t.status_code when 'DA_XU_LY' then 3 when 'MOI' then 1 else 2 end, -- allow-number: ba bước đầu của theo dõi 4 bước
             'updated_at', t.updated_at)
      from app.ticket t
     where t.parent_id in (select app.portal_parent_ids()) and t.ticket_type in ('DN', 'KN')
       and t.status_code not in ('DA_DONG', 'DA_HUY')
       and (t.student_id is null or t.student_id in (select app.portal_student_ids()))
     order by t.updated_at desc limit 5 -- allow-number: trần số việc hiện ở trang chủ
  loop
    v_attention := v_attention || v_ticket;
  end loop;

  return jsonb_build_object('children', v_children, 'attention', v_attention);
end;
$$;
comment on function app.ph_home() is 'PH-01: trang chủ phụ huynh (các con, việc cần chú ý). Chỉ xem.';

revoke execute on function app.ph_home() from public, anon;
grant execute on function app.ph_home() to authenticated;

select set_config('hmt.migration', '', false);
