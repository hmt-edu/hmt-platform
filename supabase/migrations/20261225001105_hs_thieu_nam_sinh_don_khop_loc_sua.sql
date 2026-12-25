-- Migration 1105 (thư Chat 13:02 25/12, sau mig 1103): học sinh thiếu năm sinh (student.birth_year_missing) không vỡ ở đơn, khớp hồ sơ, lọc khối, sửa hồ sơ.
-- Làm gì:
--   (1) app.assert_order_students_complete: em đã có hồ sơ học sinh (dòng đơn tái tục, em cơ hội đã nối hồ sơ) thiếu năm sinh thì câu báo nói bổ sung
--       ở hồ sơ học sinh <mã>, không bảo «danh sách em của cơ hội» (đơn từ phiếu tái tục không có cơ hội). Vẫn chặn trình như cũ (R-TIEN-35).
--   (2) Khớp hồ sơ R-CRM-27 (app.find_student_match, app.find_or_create_student, app.import_one_student): cùng phụ huynh, cùng tên chuẩn hoá, hồ sơ
--       đang thiếu năm sinh (birth_year_missing) thì coi là khớp và ghi năm sinh vào (trigger mig 1103 tắt cờ). Từ hai hồ sơ như vậy trở lên thì báo lỗi
--       HMT_HOC_SINH_NHIEU_HO_SO, không đoán. Trước đây so đúng năm sinh nên tạo hồ sơ thứ hai cho cùng em.
--   (3) Danh sách Học sinh: lọc Khối và đếm nhóm Khối dùng cùng khối đang hiện (khối tệp student.grade khi trống năm sinh, mig 1103).
--   (4) app.update_student: em đang có cờ thiếu năm sinh lưu được các trường khác khi năm sinh vẫn trống (cờ giữ nguyên); em đã có năm sinh vẫn bắt buộc.
-- Chỉ mục: không thêm (lọc khối em thiếu năm sinh dùng student_birth_year_missing_idx của mig 1103).

select set_config('hmt.migration', 'on', false);

-- (1) Câu báo theo chỗ sửa được.
create or replace function app.assert_order_students_complete(p_order_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_msg text;
begin
  -- Luật R-TIEN-35: mỗi em của đơn đủ họ tên và năm sinh trước khi trình.
  -- Mig 1105: em đã có hồ sơ học sinh thì chỉ chỗ sửa là hồ sơ đó (kèm mã); em chưa có hồ sơ thì sửa ở danh sách em của cơ hội.
  select string_agg(
           case when x.sid is not null
                then format('Dòng %s: học sinh %s thiếu %s, bổ sung ở hồ sơ học sinh %s', x.line_no, coalesce(x.nm, x.code), x.missing, x.code)
                else format('Dòng %s: thiếu %s của em, bổ sung ở danh sách em của cơ hội', x.line_no, x.missing) end,
           '; ' order by x.line_no)
    into v_msg
    from (select l.line_no, coalesce(s.id, v.student_id) as sid, coalesce(s.code, v.student_code) as code,
                 coalesce(s.full_name, v.full_name) as nm,
                 concat_ws(' và ', case when coalesce(s.full_name, v.full_name) is null then 'họ tên' end,
                                   case when coalesce(s.birth_year, v.birth_year) is null then 'năm sinh' end) as missing
            from app.sales_order_line l
            left join app.prospect_student_v v on v.id = l.prospect_student_id
            left join app.student s on s.id = l.student_id
           where l.order_id = p_order_id
             and (coalesce(s.full_name, v.full_name) is null or coalesce(s.birth_year, v.birth_year) is null)) x;
  if v_msg is not null then
    perform app.raise_error('HMT_EM_THIEU_THONG_TIN', v_msg || '.');
  end if;
end;
$$;

-- (2) Khớp hồ sơ. app.find_student_match: hàm đọc (cả hộp xem trước BH-07 dùng), không báo lỗi; chỉ trả hồ sơ thiếu năm sinh khi có đúng một.
create or replace function app.find_student_match(p_parent_id uuid, p_name text, p_birth_year integer)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    -- Luật R-CRM-27: cùng phụ huynh, tên chuẩn hoá, năm sinh. Hồ sơ đã gộp thì trả bản giữ lại (R-CRM-25).
    (select coalesce(merged_into_id, id) from app.student
      where parent_id = p_parent_id and app.normalize_person_name(full_name) = app.normalize_person_name(p_name)
        and birth_year = p_birth_year
      order by (record_status = 'DANG_DUNG') desc, created_at, id limit 1),
    -- Mig 1105: hồ sơ nạp thiếu năm sinh cùng phụ huynh, tên chuẩn hoá: khớp khi có ĐÚNG một hồ sơ như vậy.
    (select (array_agg(id))[1] from app.student
      where p_birth_year is not null and parent_id = p_parent_id and merged_into_id is null
        and app.normalize_person_name(full_name) = app.normalize_person_name(p_name)
        and birth_year is null and birth_year_missing
     having count(*) = 1));
$$;

-- Số hồ sơ thiếu năm sinh cùng phụ huynh, tên chuẩn hoá (để báo lỗi khi không biết chọn hồ sơ nào). Hàm nội bộ.
create or replace function app.count_missing_year_students(p_parent_id uuid, p_name text)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::integer from app.student
   where parent_id = p_parent_id and merged_into_id is null
     and app.normalize_person_name(full_name) = app.normalize_person_name(p_name)
     and birth_year is null and birth_year_missing;
$$;

create or replace function app.find_or_create_student(
  p_parent_id uuid, p_name text, p_birth_year integer, p_birth_date date, p_school text, p_self_rating text,
  p_goal text, p_branch_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  if btrim(coalesce(p_name, '')) = '' or p_birth_year is null then
    perform app.raise_error('HMT_THIEU_HOC_SINH', 'Cần tên và năm sinh của học sinh để tạo hồ sơ học sinh.');
  end if;
  -- Luật R-CRM-27: khớp theo phụ huynh + tên chuẩn hoá + năm sinh (mig 1105: hoặc đúng một hồ sơ thiếu năm sinh).
  v_id := app.find_student_match(p_parent_id, p_name, p_birth_year);
  -- Mig 1105: từ hai hồ sơ thiếu năm sinh cùng tên trở lên thì báo lỗi, không đoán, không tạo hồ sơ thứ ba.
  if v_id is null and app.count_missing_year_students(p_parent_id, p_name) > 1 then
    perform app.raise_error('HMT_HOC_SINH_NHIEU_HO_SO', format(
      'Phụ huynh này có nhiều hồ sơ học sinh «%s» đang thiếu năm sinh: bổ sung năm sinh ở hồ sơ đúng em rồi làm lại.', btrim(p_name)));
  end if;
  if v_id is not null then
    -- Mig 1105: hồ sơ khớp đang thiếu năm sinh thì ghi năm sinh (và ngày sinh nếu có) vào; trigger mig 1103 tắt cờ, bỏ khối tệp.
    update app.student set birth_year = p_birth_year, birth_date = coalesce(birth_date, p_birth_date)
     where id = v_id and birth_year is null;
    return v_id;
  end if;
  insert into app.student (code, parent_id, full_name, birth_date, birth_year, school, self_rating, goal, branch_id)
  values (app.issue_person_code('HS'), p_parent_id, btrim(p_name), p_birth_date, p_birth_year, p_school, p_self_rating,
          p_goal, p_branch_id)
  returning id into v_id;
  return v_id;
end;
$$;

revoke execute on function app.find_student_match(uuid, text, integer), app.count_missing_year_students(uuid, text),
  app.find_or_create_student(uuid, text, integer, date, text, text, text, uuid) from public, anon, authenticated;

-- Vá thân hàm đang chạy: mỗi chỗ thay phải khớp đúng một lần.
create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1105: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- (2) Đường nạp Học sinh: dòng có năm sinh khớp được hồ sơ đang thiếu năm sinh (cùng phụ huynh, tên); hồ sơ đúng năm sinh được ưu tiên.
select pg_temp.patch_fn('app.import_one_student(jsonb)'::regprocedure,
  $o$     and s.birth_year is not distinct from v_year
   order by (s.record_status = 'DANG_DUNG') desc, s.created_at, s.id limit 1;$o$,
  $n$     and (s.birth_year is not distinct from v_year or (v_year is not null and s.birth_year is null and s.birth_year_missing))
   order by (s.birth_year is not distinct from v_year) desc, (s.record_status = 'DANG_DUNG') desc, s.created_at, s.id limit 1;
  /* Mig 1105: khớp hồ sơ thiếu năm sinh mà có từ hai hồ sơ như vậy thì báo lỗi, không đoán. */
  if st.id is not null and st.birth_year is null and v_year is not null and app.count_missing_year_students(v_parent, v_name) > 1 then
    perform app.raise_error('HMT_HOC_SINH_NHIEU_HO_SO', format(
      'Phụ huynh này có nhiều hồ sơ học sinh «%s» đang thiếu năm sinh: bổ sung năm sinh ở hồ sơ đúng em rồi nạp lại dòng này.', v_name));
  end if;$n$);
select pg_temp.patch_fn('app.import_one_student(jsonb)'::regprocedure,
  $o$    update app.student set legacy_ref = v_legacy where id = st.id;$o$,
  $n$    update app.student set legacy_ref = v_legacy, birth_year = coalesce(birth_year, v_year), birth_date = coalesce(birth_date, v_birth)
     where id = st.id;$n$);

-- (3) Lọc Khối: em trống năm sinh lọc theo khối tệp (cùng khối danh sách đang hiện).
select pg_temp.patch_fn('app.list_students(jsonb,text,integer,integer)'::regprocedure,
  $o$(v_grade is null or (s.birth_year = any (v_grade_years) and app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year) = v_grade))$o$,
  $n$(v_grade is null or (s.birth_year = any (v_grade_years) and app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year) = v_grade)
            or (s.birth_year is null and s.grade = v_grade))$n$);
select pg_temp.patch_fn('app.student_group_counts(jsonb,text[])'::regprocedure,
  $o$(v_grade is null or (s.birth_year = any (v_grade_years) and app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year) = v_grade))$o$,
  $n$(v_grade is null or (s.birth_year = any (v_grade_years) and app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year) = v_grade)
            or (s.birth_year is null and s.grade = v_grade))$n$);
-- (3) Đếm nhóm Khối: em trống năm sinh vào nhóm khối tệp.
select pg_temp.patch_fn('app.student_group_counts(jsonb,text[])'::regprocedure,
  $o$select app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year) as grade,$o$,
  $n$select coalesce(app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year), case when s.birth_year is null then s.grade end) as grade,$n$);

-- (4) Sửa hồ sơ: em có cờ thiếu năm sinh lưu được khi năm sinh vẫn trống. Cờ đọc từ hồ sơ cũ (v_old), không lấy từ dữ liệu gửi lên.
select pg_temp.patch_fn('app.update_student(uuid,jsonb)'::regprocedure,
  $o$  if v.full_name = '' or v.birth_year is null then$o$,
  $n$  if v.full_name = '' or (v.birth_year is null and not (v_old.birth_year_missing and v_old.birth_year is null)) then$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);

select set_config('hmt.migration', '', false);
