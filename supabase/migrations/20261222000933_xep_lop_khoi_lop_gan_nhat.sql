-- Mig 933 (Chat 10:21 22/12, chốt đề xuất của Code A 09:56): hộp «Xếp lớp» (GD-03) điền sẵn ô Khối cho học sinh CHƯA CÓ KHỐI.
-- Trước: ô Khối chỉ điền theo student.grade (cột «khoi» của tab Học sinh khi nạp); file trống ô khối thì không điền.
-- Nay: thiếu khối thì lấy khối của lớp gần nhất của em: lớp xếp gần nhất (enrollment_class, ngày vào lớp mới nhất), không có thì lớp cũ
-- ghi khi nạp (legacy_enrollment_check). Không ước từ năm sinh (năm sinh nhiều chỗ là ước). Chỉ là gợi ý điền sẵn, người xếp đổi được;
-- giao diện chỉ điền khi còn lớp khối đó (mig 931). Không đổi luật xếp lớp, không đổi dữ liệu học sinh.
-- app.enrollment_assign_options: thân lấy từ mig 931, chỉ đổi khoá student_grade_code (chỗ ghi «Mig 933»).
-- Chỉ mục: không thêm. enrollment(student_id), enrollment_class(enrollment_id), legacy_enrollment_check(enrollment_id) đã có chỉ mục.

-- Làm gì: khối (mã K..) của lớp gần nhất của học sinh, null nếu chưa có lớp nào. Ai gọi: app.enrollment_assign_options (nội bộ).
create or replace function app.student_recent_class_grade(p_student_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    -- Lớp xếp gần nhất (kể cả dòng xếp lớp đã đóng; bỏ dòng xếp nhầm NHAP_NHAM như báo cáo KD mig 918).
    (select c.grade_code from app.enrollment x join app.enrollment_class ec on ec.enrollment_id = x.id join app.class c on c.id = ec.class_id
      where x.student_id = p_student_id and ec.end_reason is distinct from 'NHAP_NHAM'
      order by ec.start_date desc, ec.created_at desc limit 1),
    -- Lớp cũ ghi khi nạp dữ liệu.
    (select c.grade_code from app.enrollment x join app.legacy_enrollment_check lc on lc.enrollment_id = x.id join app.class c on c.id = lc.class_id
      where x.student_id = p_student_id order by x.created_at desc limit 1));
$$;
revoke execute on function app.student_recent_class_grade(uuid) from public, anon, authenticated;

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
                    -- Mig 933 (Chat 10:21 22/12): học sinh chưa có khối thì lấy khối của lớp gần nhất của em (app.student_recent_class_grade).
                    'student_grade_code', coalesce(
                      (select 'K' || lpad(st.grade::text, 2, '0') from app.student st where st.id = e.student_id and st.grade is not null), -- allow-number: mã khối hai chữ số như mig 920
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

