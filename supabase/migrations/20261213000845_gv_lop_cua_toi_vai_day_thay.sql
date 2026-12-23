-- Migration 845 (Code E, 14/12/2026): vai «Dạy thay» sai ở màn Lớp của tôi (Ra soát lỗi VỪA V4, Chat 03:24 duyệt).
-- app.teacher_my_classes (817) ghi «Dạy thay» cho mọi lớp mà người gọi dạy buổi nhưng không có tên ở khung giờ cố định, kể cả khi khung giờ
-- KHÔNG có giáo viên nào. Sửa chỉ nhánh `my_role`: GIAO_VIEN (tên ở khung giờ) > TRO_GIANG (trợ giảng khung giờ) > DAY_THAY (dạy buổi và khung
-- giờ có giáo viên KHÁC mình) > GIAO_VIEN (dạy buổi, khung giờ không có giáo viên) > TRO_GIANG (chỉ trợ giảng buổi).
-- create or replace nguyên hàm của 817; chữ ký, cột trả về, quyền gọi không đổi. Không thêm chỉ mục (cùng truy vấn khung giờ đã có).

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
                     -- 845 (Ra soát V4, Chat 14/12): «Dạy thay» chỉ khi khung giờ của lớp CÓ giáo viên khác mình; mình dạy buổi mà khung giờ
                     -- không có giáo viên nào (lớp chưa gán giáo viên chính) thì mình là giáo viên của lớp, như báo cáo (my_role của buổi).
                     when exists (select from app.class_session s where s.class_id = p.id and s.teacher_id = v_uid)
                          and exists (select from app.class_slot sl where sl.class_id = p.id and sl.is_active and sl.teacher_id is not null and sl.teacher_id <> v_uid) then 'DAY_THAY'
                     when exists (select from app.class_session s where s.class_id = p.id and s.teacher_id = v_uid) then 'GIAO_VIEN'
                     else 'TRO_GIANG' end,
                  'state', p.state)
                  order by p.group_key nulls last, p.code, p.id) from page p), '[]'::jsonb)));
end;
$$;
