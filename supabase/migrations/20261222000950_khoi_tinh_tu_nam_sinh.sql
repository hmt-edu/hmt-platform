-- Migration 950 (Q-124, anh Trường chốt 22/12 qua Chat 15:06, PR a/2): khối của học sinh TÍNH từ năm sinh, không lưu tay.
-- khối = năm bắt đầu năm học − năm sinh − tuổi vào lớp 1 + 1 (tham số school_entry_age, mặc định 6; năm học theo school_year_start_month,
-- ghi đè theo cơ sở được). Ngoài 1..12 (chưa vào lớp 1, đã hết lớp 12) thì không có khối (null).
-- Chấp nhận: em học sớm/muộn tuổi lệch khối (anh chốt, không thêm ô); năm sinh ước lúc nạp giữ như thường.
-- Làm gì:
--   (1) tham số school_entry_age; chỉ mục student(birth_year) cho lọc khối;
--   (2) app.student_grade(năm sinh, cơ sở); app.student_birth_year_for_grade(khối, cơ sở) (ngược lại, cho nạp dữ liệu ở PR b);
--       app.grade_birth_years(khối): các năm sinh ra khối đó ở mọi cơ sở, để lọc bằng chỉ mục;
--       app.grade_base_map() + app.grade_of(năm gốc, năm sinh): cho hàm trả nhiều dòng (danh sách, Group By), tính một lần mỗi cơ sở;
--   (3) các hàm đọc thay student.grade bằng khối tính (chép bản mới nhất, so bằng grep không phân biệt hoa thường; chỉ đổi chỗ khối;
--       tên khoá JSON giữ nguyên nên giao diện không đổi).
-- Không đổi ở PR này: cột student.grade còn đó (PR b ngừng ghi); khối của lớp, phiếu Test, dòng đơn, gói bán không phụ thuộc khối của em.
-- Màn Lên khối (KH-08): PR b ẩn khỏi menu, giữ bảng cũ.

select set_config('hmt.migration', 'on', false);

-- (1) Tham số và chỉ mục.
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values ('school_entry_age', 'Tuổi vào lớp 1', 'INT', 'tuổi', 4, 8, '6', false, 'ADMIN', null,
        'Khối của học sinh tính từ năm sinh: khối = năm bắt đầu năm học − năm sinh − tuổi này + 1 (Q-124).');
-- Chỉ mục: lọc danh sách học sinh theo khối (KH-04) nay là lọc theo năm sinh.
create index student_birth_year_idx on app.student (birth_year);

-- (2) Khối tính. Không cấp quyền gọi trực tiếp: chỉ dùng trong các hàm đọc (security definer).
create or replace function app.student_grade(p_birth_year integer, p_branch uuid)
returns smallint
language sql
stable
security definer
set search_path = ''
as $$
  select case when x.g between 1 and 12 then x.g::smallint end -- allow-number: khối 1..12 như ràng buộc cột student.grade
    from (select extract(year from app.school_year_start(p_branch))::int - p_birth_year
                 - app.get_setting_int('school_entry_age', p_branch)::int + 1 as g) x
$$;

-- Tester 16:07 (đo 10.000 em): gọi app.student_grade cho từng dòng mất 2–5 ms một lần (đọc tham số hai lần), lọc và Group By khối
-- chậm tới hàng chục giây. Hàm trả nhiều dòng dùng hai hàm dưới: tính «năm gốc» MỘT lần mỗi cơ sở, rồi khối = năm gốc − năm sinh.
-- app.grade_base_map(): {id cơ sở: năm gốc}, năm gốc = năm bắt đầu năm học − tuổi vào lớp 1 + 1 (cùng công thức app.student_grade).
create or replace function app.grade_base_map()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(jsonb_object_agg(b.id::text, extract(year from app.school_year_start(b.id))::int
                                               - app.get_setting_int('school_entry_age', b.id)::int + 1), '{}'::jsonb)
    from app.branch b
$$;

-- app.grade_of(năm gốc, năm sinh): khối 1..12 hoặc trống. Hàm sql thuần, không đặt search_path, không security definer để Postgres
-- gộp thẳng vào câu truy vấn (không tốn lời gọi hàm cho từng dòng).
create or replace function app.grade_of(p_base integer, p_birth_year integer)
returns smallint
language sql
immutable
as $$
  select case when p_base - p_birth_year between 1 and 12 then (p_base - p_birth_year)::smallint end -- allow-number: khối 1..12 như ràng buộc cột student.grade
$$;

-- Năm sinh ứng với một khối ở một cơ sở (ngược của app.student_grade).
create or replace function app.student_birth_year_for_grade(p_grade smallint, p_branch uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select extract(year from app.school_year_start(p_branch))::int - p_grade - app.get_setting_int('school_entry_age', p_branch)::int + 1
$$;

-- Mọi năm sinh có thể ra khối p_grade ở một cơ sở bất kỳ (tháng bắt đầu năm học ghi đè theo cơ sở được).
create or replace function app.grade_birth_years(p_grade smallint)
returns integer[]
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(array_agg(distinct app.student_birth_year_for_grade(p_grade, b.id)), '{}'::integer[])
    from (select id from app.branch union all select null::uuid) b
   where p_grade is not null
$$;

-- (3) app.enrollment_assign_options: bản 20261222000933_xep_lop_khoi_lop_gan_nhat.sql, chỉ đổi chỗ khối.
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
                    -- Mig 933 (Chat 10:21 22/12): học sinh chưa có khối thì lấy khối của lớp gần nhất của em (app.student_recent_class_grade).
                    'student_grade_code', coalesce(
                      (select 'K' || lpad(app.student_grade(st.birth_year, st.branch_id)::text, 2, '0') from app.student st where st.id = e.student_id and app.student_grade(st.birth_year, st.branch_id) is not null), -- allow-number: mã khối hai chữ số như mig 920
                      app.student_recent_class_grade(e.student_id))),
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

-- (3) app.get_parent_record: bản 20261128000709_tai_tuc_truong_co_so_email_phu_huynh.sql, chỉ đổi chỗ khối.
create or replace function app.get_parent_record(p_parent_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  p app.parent;
begin
  -- Luật R-CRM-26 và chính sách parent_read (migration 422): chỉ phạm vi Toàn hệ thống, Cơ sở đọc được hồ sơ phụ huynh.
  if coalesce(app.permission_scope('PARENT', 'XEM'), '') not in ('TOAN_HE_THONG', 'CO_SO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem phụ huynh.');
  end if;
  select * into p from app.parent where id = p_parent_id;
  if p.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phụ huynh.');
  end if;
  return jsonb_build_object(
    'id', p.id, 'code', p.code, 'full_name', p.full_name, 'phone', p.phone, 'phone_2', p.phone_2, 'relative_name', p.relative_name,
    'email', p.email,
    'address', p.address,
    'ward_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'WARD' and ci.code = p.ward_code),
    'province_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'PROVINCE' and ci.code = p.province_code),
    'branch_code', (select b.code from app.branch b where b.id = p.branch_id),
    'record_status', p.record_status, 'merged_into_id', p.merged_into_id,
    'created_at', p.created_at,
    'is_studying', exists (select from app.enrollment e where e.parent_id = p.id and e.status_code in ('CHO_XEP_LOP', 'DA_XEP_LOP', 'DANG_HOC')),
    'studying_at', coalesce((select jsonb_agg(distinct eb.code order by eb.code) from app.enrollment e join app.branch eb on eb.id = e.branch_id
                              where e.parent_id = p.id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')), '[]'::jsonb),
    'children', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'code', s.code, 'full_name', s.full_name, 'grade', app.student_grade(s.birth_year, s.branch_id), 'status', app.student_status(s.id)) order by s.full_name)
                            from app.student s where s.parent_id = p.id and s.record_status = 'DANG_DUNG'), '[]'::jsonb),
    'orders', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'code', o.code, 'status_code', o.status_code, 'total_amount', o.total_amount, 'created_at', o.created_at) order by o.created_at desc)
                          from (select * from app.sales_order x
                                 where x.parent_id = p.id and app.can_see_branch_wide('SALES_ORDER', 'XEM', x.branch_id) -- quyền Xem đơn hàng
                                 order by x.created_at desc limit 50) o), '[]'::jsonb), -- allow-number: 50 dòng mới nhất mỗi loại trên bản ghi
    'receipts', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'code', r.code, 'status_code', r.status_code, 'amount', r.amount, 'paid_on', r.paid_on) order by r.created_at desc)
                            from (select * from app.receipt x
                                   where x.parent_id = p.id and app.can_see_branch_wide('RECEIPT', 'XEM', x.branch_id) -- quyền Xem phiếu thu
                                   order by x.created_at desc limit 50) r), '[]'::jsonb), -- allow-number: 50 dòng mới nhất mỗi loại trên bản ghi
    'counts', jsonb_build_object(
      'children', (select count(*) from app.student s where s.parent_id = p.id and s.record_status = 'DANG_DUNG'),
      'opportunities', (select count(*) from app.opportunity o where o.parent_id = p.id and o.record_status = 'DANG_DUNG'),
      'tests', (select count(*) from app.student_test t join app.student s on s.id = t.student_id where s.parent_id = p.id),
      'enrollments', (select count(*) from app.enrollment e where e.parent_id = p.id),
      'orders', (select count(*) from app.sales_order o where o.parent_id = p.id and app.can_see_branch_wide('SALES_ORDER', 'XEM', o.branch_id)),
      'receipts', (select count(*) from app.receipt r where r.parent_id = p.id and app.can_see_branch_wide('RECEIPT', 'XEM', r.branch_id))));
end;
$$;

-- (3) app.get_student_record: bản 20261220000906_ho_so_hs_diem_kiem_tra_vang.sql, chỉ đổi chỗ khối.
CREATE OR REPLACE FUNCTION app.get_student_record(p_student_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('STUDENT', 'XEM');
  s app.student;
begin
  select * into s from app.student where id = p_student_id;
  if s.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy học sinh.');
  end if;
  if v_scope is null
     or (v_scope = 'DUOC_PHAN_CONG' and not exists (select from app.enrollment e2 join app.enrollment_class ec2 on ec2.enrollment_id = e2.id
                                                     where e2.student_id = s.id and ec2.end_date is null and app.is_assigned_to_class(ec2.class_id)))
     or (v_scope not in ('TOAN_HE_THONG', 'DUOC_PHAN_CONG') and not app.in_my_branches(s.branch_id)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem học sinh này.');
  end if;
  return jsonb_build_object(
    'id', s.id, 'code', s.code, 'legacy_ref', s.legacy_ref, 'full_name', s.full_name, 'birth_date', s.birth_date, 'birth_year', s.birth_year,
    'grade', app.student_grade(s.birth_year, s.branch_id), 'school', s.school, 'goal', s.goal, 'gender', s.gender,
    'branch_code', (select b.code from app.branch b where b.id = s.branch_id),
    'status', app.student_status(s.id), 'record_status', s.record_status, 'merged_into_id', s.merged_into_id,
    'created_at', s.created_at, 'updated_at', s.updated_at,
    'parent', (select jsonb_build_object('id', p.id, 'code', p.code, 'full_name', p.full_name, 'phone', case when v_scope = 'DUOC_PHAN_CONG' then null else p.phone end) from app.parent p where p.id = s.parent_id),
    'studying_at', coalesce((select jsonb_agg(distinct eb.code order by eb.code) from app.enrollment e join app.branch eb on eb.id = e.branch_id
                              where e.student_id = s.id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')), '[]'::jsonb),
    'enrollments', coalesce((select jsonb_agg(jsonb_build_object(
                     'id', e.id, 'code', e.code, 'subject_code', e.subject_code,
                     'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = e.subject_code),
                     'status_code', e.status_code,
                     'status_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'ENROLLMENT_STATUS' and ci.code = e.status_code),
                     'class_id', c.id, 'class_code', c.code, 'hours_left', app.enrollment_hours_balance(e.id)) order by e.created_at desc)
                       from app.enrollment e
                       left join lateral (select c2.* from app.enrollment_class ec join app.class c2 on c2.id = ec.class_id
                                           where ec.enrollment_id = e.id and ec.end_date is null limit 1) c on true
                      where e.student_id = s.id), '[]'::jsonb),
    'attendance_summary', coalesce((select jsonb_object_agg(x.status, x.n) from (
                     select coalesce(sa.teacher_status_code, 'CHUA') as status, count(*) as n from app.session_attendance sa
                      where sa.student_id = s.id and sa.is_active group by 1) x), '{}'::jsonb),
    'attendance', coalesce((select jsonb_agg(jsonb_build_object(
                     'session_date', y.session_date, 'start_time', y.start_time, 'class_code', y.class_code, 'session_status', y.session_status, 'status', y.status) order by y.session_date desc, y.start_time desc)
                       from (select cs.session_date, cs.start_time, c.code as class_code, cs.status_code as session_status, sa.teacher_status_code as status
                               from app.session_attendance sa join app.class_session cs on cs.id = sa.session_id join app.class c on c.id = cs.class_id
                              where sa.student_id = s.id and sa.is_active order by cs.session_date desc, cs.start_time desc limit 20) y), '[]'::jsonb), -- allow-number: 20 buổi gần nhất trên hồ sơ
    'exam_scores', coalesce((select jsonb_agg(jsonb_build_object(
                     'session_date', z.session_date, 'class_code', z.class_code, 'total_score', z.total_score, 'max_score', z.max_score) order by z.session_date desc)
                       from (select cs.session_date, c.code as class_code, es.total_score, se.max_score
                               from app.exam_score es join app.session_attendance sa on sa.id = es.attendance_id join app.class_session cs on cs.id = es.session_id
                               join app.class c on c.id = cs.class_id left join app.session_exam se on se.session_id = es.session_id
                              -- Luật R-GV-04: em vắng buổi kiểm tra thì điểm (nếu còn trong dữ liệu) không hiện; thầy cô xác nhận Đã làm bài thì hiện (mig 905).
                              where sa.student_id = s.id and es.graded and sa.is_active and app.exam_work_status(sa.teacher_status_code, es.work_status_code) = 'DA_LAM'
                              order by cs.session_date desc limit 20) z), '[]'::jsonb), -- allow-number: 20 bài kiểm tra gần nhất
    'tests', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'code', t.code, 'status_code', t.status_code, 'scheduled_at', t.scheduled_at, 'score', t.score) order by t.created_at desc)
                         from app.student_test t where t.student_id = s.id), '[]'::jsonb),
    'counts', jsonb_build_object(
      'enrollments', (select count(*) from app.enrollment e where e.student_id = s.id),
      'classes', (select count(*) from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id where e.student_id = s.id and ec.end_date is null),
      'tests', (select count(*) from app.student_test t where t.student_id = s.id)));
end;
$function$;

-- (3) app.list_students: bản 20261213000865_thanh_vien_co_so_dao_tao_quan_tri_bao_cao.sql, chỉ đổi chỗ khối.
CREATE OR REPLACE FUNCTION app.list_students(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'code_asc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('STUDENT', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_grade smallint := nullif(p_filters ->> 'grade', '')::smallint;
  -- Mig 950: lọc khối bằng năm sinh (chỉ mục student_birth_year_idx), rồi kiểm lại đúng khối theo cơ sở.
  v_grade_years integer[] := app.grade_birth_years(nullif(p_filters ->> 'grade', '')::smallint);
  -- Tester 16:07: năm gốc khối tính một lần cho mọi cơ sở, không gọi app.student_grade cho từng dòng.
  v_base jsonb := app.grade_base_map();
  v_search text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'search', ''))), '');
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem học sinh.');
  end if;
  with f as not materialized (
    select s.*, app.student_status(s.id) as status_calc
      from app.student s
     where s.record_status = 'DANG_DUNG'
       -- Giáo viên, trợ giảng (phạm vi được phân công): chỉ học sinh đang xếp trong lớp của mình; không có số điện thoại phụ huynh (R-GV-13).
       and (v_scope = 'TOAN_HE_THONG'
            or (v_scope = 'DUOC_PHAN_CONG' and exists (select from app.enrollment e2 join app.enrollment_class ec2 on ec2.enrollment_id = e2.id
                                                        where e2.student_id = s.id and ec2.end_date is null and app.is_assigned_to_class(ec2.class_id)))
            or (v_scope not in ('TOAN_HE_THONG', 'DUOC_PHAN_CONG') and (cardinality(v_my_branches) = 1 and s.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and s.branch_id = any (v_my_branches))))
       and (v_branch is null or s.branch_id = v_branch)
       and (v_grade is null or (s.birth_year = any (v_grade_years) and app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year) = v_grade))
       and (v_search is null or s.search_text like '%' || v_search || '%')
  ), g as (
    select * from f where cardinality(v_status) = 0 or f.status_calc = any (v_status)
  ), page as (
    select * from g
     order by case when p_sort = 'name_asc' then g.full_name end,
              case when p_sort = 'code_desc' then g.code end desc,
              g.code
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from g),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', s.id, 'code', s.code, 'legacy_ref', s.legacy_ref, 'full_name', s.full_name, 'grade', app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year),
             'status', s.status_calc, 'branch_code', b.code,
             'parent_id', par.id, 'parent_name', par.full_name, 'parent_phone', case when v_scope = 'DUOC_PHAN_CONG' then null else par.phone end,
             'studying_at', coalesce((select jsonb_agg(distinct eb.code order by eb.code) from app.enrollment e join app.branch eb on eb.id = e.branch_id
                                       where e.student_id = s.id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')), '[]'::jsonb),
             'classes', coalesce((select jsonb_agg(c.code order by c.code) from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id join app.class c on c.id = ec.class_id
                                   where e.student_id = s.id and ec.end_date is null and e.status_code in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU')), '[]'::jsonb))
             order by case when p_sort = 'name_asc' then s.full_name end, case when p_sort = 'code_desc' then s.code end desc, s.code), '[]'::jsonb))
    into v_result
    from page s join app.branch b on b.id = s.branch_id join app.parent par on par.id = s.parent_id;
  return v_result;
end;
$function$;

-- (3) app.student_group_counts: bản 20261213000865_thanh_vien_co_so_dao_tao_quan_tri_bao_cao.sql, chỉ đổi chỗ khối.
CREATE OR REPLACE FUNCTION app.student_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('STUDENT', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_grade smallint := nullif(p_filters ->> 'grade', '')::smallint;
  -- Mig 950: lọc khối bằng năm sinh (chỉ mục student_birth_year_idx), rồi kiểm lại đúng khối theo cơ sở.
  v_grade_years integer[] := app.grade_birth_years(nullif(p_filters ->> 'grade', '')::smallint);
  -- Tester 16:07: năm gốc khối tính một lần cho mọi cơ sở, không gọi app.student_grade cho từng dòng.
  v_base jsonb := app.grade_base_map();
  v_search text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'search', ''))), '');
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem học sinh.');
  end if;
  -- Luật Đ35: chỉ nhóm theo trường cho phép, tối đa hai cấp, hai cấp khác nhau.
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('status', 'grade', 'branch'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (tình trạng, khối, cơ sở tiếp nhận).');
  end if;
  with f as not materialized (
    select app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year) as grade, s.branch_id, app.student_status(s.id) as status_calc
      from app.student s
     where s.record_status = 'DANG_DUNG'
       and (v_scope = 'TOAN_HE_THONG'
            or (v_scope = 'DUOC_PHAN_CONG' and exists (select from app.enrollment e2 join app.enrollment_class ec2 on ec2.enrollment_id = e2.id
                                                        where e2.student_id = s.id and ec2.end_date is null and app.is_assigned_to_class(ec2.class_id)))
            or (v_scope not in ('TOAN_HE_THONG', 'DUOC_PHAN_CONG') and (cardinality(v_my_branches) = 1 and s.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and s.branch_id = any (v_my_branches))))
       and (v_branch is null or s.branch_id = v_branch)
       and (v_grade is null or (s.birth_year = any (v_grade_years) and app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year) = v_grade))
       and (v_search is null or s.search_text like '%' || v_search || '%')
  ), g as (
    select * from f where cardinality(v_status) = 0 or f.status_calc = any (v_status)
  ), keyed as (
    select case v_f1 when 'status' then g.status_calc when 'grade' then g.grade::text when 'branch' then g.branch_id::text end as k1,
           case v_f2 when 'status' then g.status_calc when 'grade' then g.grade::text when 'branch' then g.branch_id::text end as k2
      from g
  ),
  grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', app.student_group_label(v_f1, g.k1),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else app.student_group_label(v_f2, g.k2) end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

-- (3) app.prospect_students_json: bản 20261201000777_phieu_test_khoi_email.sql, chỉ đổi chỗ khối.
create or replace function app.prospect_students_json(p_lead_id uuid, p_opportunity_id uuid)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', v.id, 'position', v.position, 'student_id', v.student_id, 'student_code', v.student_code,
           'full_name', v.full_name, 'birth_date', v.birth_date, 'birth_year', v.birth_year,
           'school', v.school, 'self_rating', v.self_rating, 'goal', v.goal,
           'grade', (select app.student_grade(s.birth_year, s.branch_id) from app.student s where s.id = v.student_id)) order by v.position), '[]'::jsonb)
    from app.prospect_student_v v
   where (p_lead_id is not null and v.lead_id = p_lead_id)
      or (p_opportunity_id is not null and v.opportunity_id = p_opportunity_id);
$$;

-- (3) app.sheet_lead_row: bản 20261221000920_xuat_lead_cho_sheet.sql, chỉ đổi chỗ khối.
create or replace function app.sheet_lead_row(p_opportunity_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_array(
    o.code,                                                                                   -- 1 Mã lead = mã cơ hội
    to_char(o.created_at at time zone 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY HH24:MI'),              -- 2 Ngày giờ nhận
    b.code,                                                                                   -- 3 Cơ sở
    st.name, sr.name, ch.name, cp.name,                                                       -- 4–7 Source, Channel, Medium, Campaign
    p.full_name, p.phone,                                                                     -- 8–9 Họ tên PH, SĐT PH
    f.full_name,                                                                              -- 10 Họ tên HS (em đầu)
    coalesce(gs.name, gt.name),                                                               -- 11 Khối
    f.birth_year::text, f.school,                                                             -- 12–13 Năm sinh HS, Trường
    wd.name, o.need,                                                                          -- 14–15 Phường/xã, Nhu cầu
    app.staff_display_name(o.owner_id),                                                       -- 16 Người phụ trách
    o.stage_code || ' · ' || sg.name,                                                         -- 17 Giai đoạn
    case when o.substage_code is not null then o.substage_code || ' · ' || sb.name end,       -- 18 Nhóm con / Lý do
    c.v[1], c.v[2], c.v[3],                                                                   -- 19–21 Liên hệ lần 1–3 -- allow-number: ba ô Liên hệ của khuôn Sheet
    to_char(t1.scheduled_at at time zone 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY HH24:MI'),           -- 22 Ngày hẹn test
    to_char(t2.completed_at at time zone 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY'),                   -- 23 Ngày test
    to_char(coalesce((so.approved_at at time zone 'Asia/Ho_Chi_Minh')::date,
                     case when o.substage_code = 'L8D' then o.external_order_closed_on end), 'DD/MM/YYYY'), -- 24 Ngày chốt
    nt.body,                                                                                  -- 25 Ghi chú (ghi chú thường mới nhất)
    null)                                                                                     -- 26 Cảnh báo: Sheet tự tính
    from app.opportunity o
    join app.branch b on b.id = o.branch_id
    left join app.parent p on p.id = o.parent_id
    left join app.catalog_item st on st.catalog_code = 'SOURCE_TYPE' and st.code = o.source_type_code
    left join app.catalog_item sr on sr.catalog_code = 'SOURCE' and sr.code = o.source_code
    left join app.catalog_item ch on ch.catalog_code = 'SOURCE_CHANNEL' and ch.code = o.channel_code
    left join app.campaign cp on cp.id = o.campaign_id
    left join app.catalog_item sg on sg.catalog_code = 'OPP_STAGE' and sg.code = o.stage_code
    left join app.catalog_item sb on sb.catalog_code = 'OPP_SUBSTAGE' and sb.code = o.substage_code
    left join app.catalog_item wd on wd.catalog_code = 'WARD' and wd.code = p.ward_code
    left join lateral (select v.* from app.prospect_student_v v where v.opportunity_id = o.id order by v.position limit 1) f on true
    left join app.student s on s.id = f.student_id
    left join app.catalog_item gs on gs.catalog_code = 'GRADE' and gs.code = 'K' || lpad(app.student_grade(s.birth_year, s.branch_id)::text, 2, '0') -- allow-number: mã khối K02..K12 hai chữ số
    -- Ngày hẹn test: phiếu test đầu tiên (theo lúc tạo) chưa huỷ.
    left join lateral (select t.scheduled_at, t.grade_code from app.student_test t
                        where t.opportunity_id = o.id and t.status_code <> 'CANCELLED'
                        order by t.created_at, t.id limit 1) t1 on true
    left join app.catalog_item gt on gt.catalog_code = 'GRADE' and gt.code = t1.grade_code
    -- Ngày test: phiếu Hoàn thành đầu tiên.
    left join lateral (select min(t.completed_at) as completed_at from app.student_test t
                        where t.opportunity_id = o.id and t.status_code in ('COMPLETED', 'COMPLETED_LEGACY')) t2 on true
    -- Ngày chốt: đơn đầu tiên đã duyệt (bỏ đơn đầu kỳ, đơn mẫu), không có thì ngày chốt đơn Sheet nếu L8D.
    left join lateral (select min(x.approved_at) as approved_at from app.sales_order x
                        where x.opportunity_id = o.id and x.status_code = 'DA_DUYET' and not x.is_opening and not x.is_demo) so on true
    left join lateral (select n.body from app.note n
                        where n.entity_type = 'OPPORTUNITY' and n.entity_id = o.id
                          and n.contact_channel_code is null and not n.is_cancelled
                        order by n.created_at desc, n.id desc limit 1) nt on true
    cross join lateral (select app.sheet_lead_contacts(o.id) as v) c
   where o.id = p_opportunity_id;
$$;

-- (3) app.merge_side_people: bản 20261121000596_kh07_hop_gop_phu_huynh_hoc_sinh.sql, chỉ đổi chỗ khối.
create or replace function app.merge_side_people(p_entity text, p_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select case when p_entity = 'PARENT' then
    (select jsonb_build_object(
        'code', p.code, 'parent_name', p.full_name, 'phone', p.phone, 'phone_2', p.phone_2, 'student_name', null, 'owner', null,
        'branch_code', (select b.code from app.branch b where b.id = p.branch_id), 'created_at', p.created_at,
        'appointments', 0, 'notes', (select count(*) from app.note n where n.entity_type = 'PARENT' and n.entity_id = p.id),
        'counts', jsonb_build_object(
          'students', (select count(*) from app.student s where s.parent_id = p.id and s.record_status = 'DANG_DUNG'),
          'leads', (select count(*) from app.lead l where l.parent_id = p.id),
          'opportunities', (select count(*) from app.opportunity o where o.parent_id = p.id),
          'orders', (select count(*) from app.sales_order o where o.parent_id = p.id),
          'receipts', (select count(*) from app.receipt r where r.parent_id = p.id),
          'enrollments', (select count(*) from app.enrollment e where e.parent_id = p.id)))
       from app.parent p where p.id = p_id)
  else
    (select jsonb_build_object(
        'code', s.code, 'parent_name', pp.full_name, 'phone', pp.phone, 'student_name', s.full_name, 'owner', null,
        'birth_year', s.birth_year, 'grade', app.student_grade(s.birth_year, s.branch_id),
        'branch_code', (select b.code from app.branch b where b.id = s.branch_id), 'created_at', s.created_at,
        'appointments', 0, 'notes', (select count(*) from app.note n where n.entity_type = 'STUDENT' and n.entity_id = s.id),
        'counts', jsonb_build_object(
          'enrollments', (select count(*) from app.enrollment e where e.student_id = s.id),
          'tests', (select count(*) from app.student_test t where t.student_id = s.id),
          'attendance', (select count(*) from app.session_attendance a where a.student_id = s.id)))
       from app.student s join app.parent pp on pp.id = s.parent_id where s.id = p_id)
  end;
$$;

revoke execute on function app.grade_base_map(), app.grade_of(integer, integer), app.student_grade(integer, uuid), app.student_birth_year_for_grade(smallint, uuid), app.grade_birth_years(smallint)
  from public, anon, authenticated;

select set_config('hmt.migration', '', false);
