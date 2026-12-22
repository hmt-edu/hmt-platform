-- Mig 931 (Chat 08:13 22/12, GẤP: chặn xếp lớp dữ liệu nạp): hộp «Xếp lớp» (GD-03) với ghi danh NẠP đầu kỳ không có gói.
-- Trước: app.enrollment_assign_options trả danh sách lớp rỗng khi ghi danh không có gói, nên không xếp lớp được ghi danh nạp nào;
-- em có cả ghi danh có gói lẫn ghi danh không gói thì hộp báo lỗi «Không tìm thấy gói» (vòng nhóm lớp gọi hàm lấy lớp với gói rỗng).
-- Nay:
--   (1) app.enrollment_matching_classes nhận thêm p_subject_code (mặc định null, chỗ gọi cũ không đổi). Không có gói thì lọc lớp
--       Đã duyệt, đúng cơ sở, còn chỗ, đúng MÔN của ghi danh (cùng luật so môn của gói), không lọc khối. Có gói: y như cũ.
--   (2) app.enrollment_assign_options: trả lớp cho ghi danh không gói, vòng nhóm lớp truyền môn của từng ghi danh,
--       thêm subject_code và student_grade_code (khối hiện tại của học sinh) vào khối «enrollment» để giao diện điền sẵn ô Khối.
-- Luật xếp lớp KHÔNG đổi: app.assign_enrollment_class vẫn kiểm lớp Đã duyệt, đúng cơ sở, còn chỗ (app.assert_class_fits, có gói thì
-- kiểm môn, khối của gói), ngày vào lớp, trùng lịch, quyền Ghi danh · Sửa. Thân hai hàm lấy từ bản đang chạy (mig 865), chỉ sửa chỗ ghi «Mig 931».
-- Chỉ mục: không thêm (truy vấn như cũ: class theo cơ sở, trạng thái; class_slot, class_session theo lớp).

drop function app.enrollment_matching_classes(uuid, uuid, uuid);

-- app.enrollment_matching_classes(p_package_id, p_branch_id, p_student_id, p_subject_code): lớp xếp được cho một gói, hoặc cho một môn khi không có gói.
CREATE OR REPLACE FUNCTION app.enrollment_matching_classes(p_package_id uuid, p_branch_id uuid DEFAULT NULL::uuid, p_student_id uuid DEFAULT NULL::uuid,
                                                           p_subject_code text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text;
  v_branch uuid;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  p app.sales_package;
  v_result jsonb;
begin
  v_scope := coalesce(app.permission_scope('ENROLLMENT', 'SUA'), app.permission_scope('SALES_ORDER', 'SUA'));
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền chọn lớp.');
  end if;
  v_branch := case when v_scope = 'TOAN_HE_THONG' then coalesce(p_branch_id, app.current_branch_id()) else case when p_branch_id is not null and app.in_my_branches(p_branch_id) then p_branch_id else app.current_branch_id() end end;
  -- Mig 931: ghi danh NẠP đầu kỳ không có gói (p_package_id null) thì lọc theo môn của ghi danh (p_subject_code), không lọc khối;
  -- có truyền mã gói mà không thấy gói thì vẫn báo lỗi như cũ.
  if p_package_id is not null then
    select * into p from app.sales_package where id = p_package_id;
    if p.id is null then
      perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy gói.');
    end if;
  end if;

  select coalesce(jsonb_agg(x.j order by x.code), '[]'::jsonb) into v_result
    from (
      select c.code,
             jsonb_build_object(
               'id', c.id, 'code', c.code, 'subject_name', sub.name, 'class_type_name', ct.name, 'level_name', lv.name, 'grade_code', c.grade_code,
               'group_id', c.group_id, 'group_name', g.display_name, 'delivery_mode_code', c.delivery_mode_code,
               'schedule_text', (select string_agg(format('%s %s–%s', app.weekday_label(s.weekday::integer), to_char(s.start_time, 'HH24:MI'), to_char(s.end_time, 'HH24:MI')),
                                                         '; ' order by s.weekday, s.start_time)
                                   from app.class_slot s where s.class_id = c.id and s.is_active),
               'teacher_name', (select ua.display_name from app.class_slot s join app.user_account ua on ua.id = s.teacher_id
                                 where s.class_id = c.id and s.is_active order by s.weekday, s.start_time limit 1),
               'seats_left', app.class_seats_left(c.id),
               'has_sessions', exists (select from app.class_session x where x.class_id = c.id and x.status_code in ('NHAP', 'DA_CHOT', 'DONE')),
               'class_start_date', c.start_date,
               'weekdays', coalesce((select jsonb_agg(distinct s.weekday) from app.class_slot s where s.class_id = c.id and s.is_active), '[]'::jsonb),
               'upcoming', coalesce((select jsonb_agg(jsonb_build_object('date', u.session_date, 'session_no', u.session_no) order by u.session_date, u.start_time)
                                       from (select x.session_date, x.session_no, x.start_time,
                                                    row_number() over (order by x.session_date, x.start_time) as rn
                                               from app.class_session x where x.class_id = c.id and x.status_code in ('NHAP', 'DA_CHOT')
                                                and x.session_date >= v_today) u
                                      where u.rn <= 8 -- allow-number: ít nhất số buổi gợi ý như trước
                                         or u.session_date <= (v_today + interval '1 month')::date), '[]'::jsonb), -- allow-number: lịch chọn ngày vào lớp phủ một tháng
               'clash_sessions', case when p_student_id is null then 0 else (
                 select count(*) from app.enrollment e
                   join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null and ec.class_id <> c.id
                   join app.class_session b on b.class_id = ec.class_id and b.status_code in ('NHAP', 'DA_CHOT')
                   join app.class_session a on a.class_id = c.id and a.status_code in ('NHAP', 'DA_CHOT') and a.session_date = b.session_date
                        and b.start_time < a.end_time and a.start_time < b.end_time
                  where e.student_id = p_student_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC') and a.session_date >= v_today) end
               ,
               -- GD-03 (canvas GD03_trung_gio): buổi trùng đầu tiên (ngày, giờ, lớp em đang học) để hiện câu «Trùng buổi …».
               'clash_first', case when p_student_id is null then null else (
                 select jsonb_build_object('date', a.session_date, 'start_time', a.start_time, 'end_time', a.end_time, 'class_code', bc.code)
                   from app.enrollment e
                   join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null and ec.class_id <> c.id
                   join app.class bc on bc.id = ec.class_id
                   join app.class_session b on b.class_id = ec.class_id and b.status_code in ('NHAP', 'DA_CHOT')
                   join app.class_session a on a.class_id = c.id and a.status_code in ('NHAP', 'DA_CHOT') and a.session_date = b.session_date
                        and b.start_time < a.end_time and a.start_time < b.end_time
                  where e.student_id = p_student_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC') and a.session_date >= v_today
                  order by a.session_date, a.start_time limit 1) end
             ) as j
        from app.class c
        join app.catalog_item sub on sub.catalog_code = c.subject_catalog and sub.code = c.subject_code
        join app.catalog_item ct on ct.catalog_code = c.class_type_catalog and ct.code = c.class_type_code
        left join app.catalog_item lv on lv.catalog_code = c.level_catalog and lv.code = c.level_code
        left join app.class_group g on g.id = c.group_id
       -- Luật R-GD-08: lớp đã duyệt, đúng cơ sở, còn chỗ; R-GD-06: đúng môn và khối của gói.
       -- Mig 931: không có gói thì môn lấy của ghi danh (cùng luật so môn: TOAN xếp được DAI, HINH); khối để người xếp tự lọc.
       where c.status_code = 'DA_DUYET' and c.branch_id = v_branch
         and app.package_matches_class_subject(case when p_package_id is null then p_subject_code else p.subject_code end, c.subject_code)
         and (p.grade_from_code is null or (c.grade_code >= p.grade_from_code and c.grade_code <= coalesce(p.grade_to_code, p.grade_from_code)))
         and coalesce(app.class_seats_left(c.id), 1) > 0
    ) x;
  return v_result;
end;
$function$;

-- app.enrollment_assign_options(p_enrollment_id): dữ liệu hộp Xếp lớp (GD-03).
CREATE OR REPLACE FUNCTION app.enrollment_assign_options(p_enrollment_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('ENROLLMENT', 'SUA');
  e app.enrollment;
  v_siblings jsonb;
  v_groups jsonb := '[]'::jsonb;
  v_pairs jsonb;
  g record;
  s record;
  v_pick jsonb;
begin
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xếp lớp.');
  end if;
  select * into e from app.enrollment where id = p_enrollment_id;
  if e.id is null or (v_scope = 'CO_SO' and not app.in_my_branches(e.branch_id)) then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ghi danh.');
  end if;

  select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'code', x.code, 'package_id', x.package_id, 'package_code', pk.code, 'package_name', pk.name,
           'delivery_mode_code', x.delivery_mode_code) order by x.created_at, x.code), '[]'::jsonb) into v_siblings
    from app.enrollment x left join app.sales_package pk on pk.id = x.package_id
   where x.student_id = e.student_id and x.branch_id = e.branch_id and x.status_code = 'CHO_XEP_LOP';

  -- Nhóm lớp: với từng nhóm, mỗi ghi danh chờ chọn lớp phù hợp đầu tiên thuộc nhóm.
  for g in select distinct c ->> 'group_id' as group_id, c ->> 'group_name' as group_name
             from app.enrollment x
             cross join lateral jsonb_array_elements(app.enrollment_matching_classes(x.package_id, x.branch_id, x.student_id, x.subject_code)) c
            where x.student_id = e.student_id and x.branch_id = e.branch_id and x.status_code = 'CHO_XEP_LOP'
              and c ->> 'group_id' is not null
            order by group_name, group_id
  loop
    v_pairs := '[]'::jsonb;
    for s in select x.id, x.code, x.package_id, x.subject_code from app.enrollment x
              where x.student_id = e.student_id and x.branch_id = e.branch_id and x.status_code = 'CHO_XEP_LOP' order by x.created_at, x.code loop
      select c into v_pick from jsonb_array_elements(app.enrollment_matching_classes(s.package_id, e.branch_id, e.student_id, s.subject_code)) c
       where c ->> 'group_id' = g.group_id and (c ->> 'clash_sessions')::integer = 0 limit 1;
      if v_pick is not null then
        v_pairs := v_pairs || jsonb_build_array(jsonb_build_object('enrollment_id', s.id, 'enrollment_code', s.code, 'class', v_pick));
      end if;
    end loop;
    if jsonb_array_length(v_pairs) > 0 then
      v_groups := v_groups || jsonb_build_array(jsonb_build_object('group_id', g.group_id, 'group_name', g.group_name, 'pairs', v_pairs));
    end if;
  end loop;

  return jsonb_build_object(
    'enrollment', jsonb_build_object('id', e.id, 'code', e.code, 'status_code', e.status_code, 'student_id', e.student_id,
                    'student_name', (select full_name from app.student where id = e.student_id), 'package_id', e.package_id,
                    'delivery_mode_code', e.delivery_mode_code, 'subject_code', e.subject_code,
                    -- Mig 931: khối hiện tại của học sinh (mã K02..K12) để hộp Xếp lớp điền sẵn ô Khối; null khi chưa biết khối.
                    'student_grade_code', (select 'K' || lpad(st.grade::text, 2, '0') from app.student st where st.id = e.student_id and st.grade is not null)), -- allow-number: mã khối hai chữ số như mig 920
    'siblings', v_siblings,
    -- GD-03 (canvas GD03_nhac_mem): nhắc mềm, KHÔNG chặn: em chỉ có ghi danh một trong hai môn Đại, Hình (Toán 7+) mà chưa có môn kia.
    'sibling_hint', (select jsonb_build_object('have_subject_code', e.subject_code, 'missing_subject_code', m.code,
                                               'have_subject_name', hv.name, 'missing_subject_name', m.name)
                       from (select case e.subject_code when 'DAI' then 'HINH' when 'HINH' then 'DAI' end as code) o
                       join app.catalog_item m on m.catalog_code = 'SUBJECT' and m.code = o.code
                       join app.catalog_item hv on hv.catalog_code = 'SUBJECT' and hv.code = e.subject_code
                      where o.code is not null
                        and not exists (select from app.enrollment x
                                         where x.student_id = e.student_id and x.branch_id = e.branch_id and x.id <> e.id and x.subject_code = o.code
                                           and x.status_code not in ('DUNG', 'HOAN_PHI', 'CHUYEN_LOP', 'HOAN_THANH'))),
    -- G20 (anh OK 23/11): mỗi lớp thêm `same_class_enrollments`: mã các ghi danh KHÁC của chính em đang còn trong lớp đó (Đã xếp lớp, Đang học). Giao diện chỉ NHẮC, không chặn (R-GIO-04: một em hai ghi danh cùng lớp vẫn hợp lệ).
    -- Mig 931: ghi danh không có gói (nạp đầu kỳ) vẫn có danh sách lớp: lọc theo cơ sở và môn của ghi danh.
    'classes',
      (select coalesce(jsonb_agg(c || jsonb_build_object('same_class_enrollments', coalesce((
                select jsonb_agg(x.code order by x.code)
                  from app.enrollment_class ec join app.enrollment x on x.id = ec.enrollment_id
                 where ec.class_id = (c ->> 'id')::uuid and ec.end_date is null and x.student_id = e.student_id and x.id <> e.id
                   and x.status_code in ('DA_XEP_LOP', 'DANG_HOC')), '[]'::jsonb)) order by ord), '[]'::jsonb)
         from jsonb_array_elements(app.enrollment_matching_classes(e.package_id, e.branch_id, e.student_id, e.subject_code)) with ordinality as t (c, ord)),
    'groups', v_groups);
end;
$function$;

revoke all on function app.enrollment_matching_classes(uuid, uuid, uuid, text), app.enrollment_assign_options(uuid) from public, anon;
grant execute on function app.enrollment_matching_classes(uuid, uuid, uuid, text), app.enrollment_assign_options(uuid) to authenticated;
