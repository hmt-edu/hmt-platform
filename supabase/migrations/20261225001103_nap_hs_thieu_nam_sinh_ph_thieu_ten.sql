-- Mig 1103 (Chat 11:52 25/12 cấp số, mức CAO: nạp dữ liệu, đổi ràng buộc bảng học sinh).
-- Bối cảnh: em «Chờ xếp lớp» (Q-191) ở file doanh thu nhiều em không có năm sinh, phụ huynh không có tên. Luật R-V2-29 (mig 813, 952)
--   bắt buộc năm sinh nên các dòng này không nạp được.
-- Luật (Chat 11:52):
--   T1 Chỉ dòng ghi rõ cờ trong tệp mới được nới: cột co_nap (nhiều cờ cách bằng dấu phẩy, không phân biệt hoa thường).
--      Học sinh: «thieu_nam_sinh». Phụ huynh: «thieu_ten_ph». Không có cờ thì luật cũ giữ nguyên.
--   T2 Học sinh có cờ, ngay_sinh trống: lưu năm sinh TRỐNG thật (birth_year null), đánh dấu birth_year_missing, cảnh báo «[THIEU_NAM_SINH]».
--      Ràng buộc bảng: có năm sinh HOẶC birth_year_missing. Chỉ hàm nạp có cờ ghi cột này, nên tạo tay, Phiếu Test, cơ hội → học sinh,
--      sửa hồ sơ vẫn bị chặn ở tầng bảng như cũ (không nới cho nạp thường, tạo tay hay Phiếu Test).
--   T3 Khối khi thiếu năm sinh lấy từ cột khoi của tệp, lưu vào student.grade (mig 951 thôi ghi cột này cho em có năm sinh).
--      Chỉ hồ sơ học sinh và danh sách Học sinh đọc khối này (khối tính từ năm sinh trống thì dùng khối tệp). Hàm khác: khối trống.
--   T4 Trùng R-CRM-27: cùng phụ huynh + tên, cả hai trống năm sinh thì coi là một em (is not distinct from).
--   T5 Phụ huynh có cờ, ho_ten trống: tên ghi «Chưa có tên phụ huynh» (cột full_name không cho trống), cảnh báo «[THIEU_TEN_PH]».
--      Dòng nối vào hồ sơ có sẵn thì không cảnh báo «[TEN_FILE_KHAC]» vì tên tệp trống.
--   T6 Danh sách Học sinh lọc được em thiếu năm sinh: bộ lọc missing_birth_year = true (list_students, student_group_counts).
--   T7 (Chat 12:09) Nhân viên nhập năm sinh ở màn Sửa thì cờ tắt, bỏ khối file, khối tính theo năm sinh (trigger trên app.student).
--   T8 (Chat 12:09) Danh sách Phụ huynh lọc được «Thiếu tên phụ huynh»: bộ lọc missing_name = true (list_parents, parent_group_counts),
--      so với chữ thay của T5 đọc từ MỘT hàm app.missing_parent_name(). Sửa tên ở màn Sửa phụ huynh là hết thuộc nhóm này.
-- Cách sửa: vá trên thân đang chạy (pg_get_functiondef), mỗi chỗ thay khớp đúng một lần, không thì dừng (bài học #1733).
--   SQL động có chủ đích: execute thân hàm đã thay, không có dữ liệu người dùng. Không dùng chú thích «--» trong chuỗi thay (bài học 1092).
--   app.import_one_student: bản 952, vá 1009. app.import_one_parent: bản 1066. app.list_students: bản 1007, vá 1011.
--   app.student_group_counts: bản 1007, vá 1011. app.get_student_record: bản 981, vá 1011.
--   app.list_parents, app.parent_group_counts: bản 996, vá 1018, 1024.
-- Chỉ mục: student_birth_year_missing_idx (riêng phần, birth_year is null): lọc «Thiếu năm sinh» ở danh sách Học sinh, số dòng nhỏ.
--   Lọc «Thiếu tên phụ huynh» không thêm chỉ mục: điều kiện bằng trên full_name, chạy chung với lọc cơ sở và phân trang có sẵn.
select set_config('hmt.migration', 'on', false);

-- T2: cột đánh dấu và ràng buộc thay not null.
alter table app.student add column birth_year_missing boolean not null default false;
comment on column app.student.birth_year_missing is
  'Mig 1103: học sinh nạp từ tệp có cờ thieu_nam_sinh, chưa có năm sinh. Chỉ hàm nạp ghi; bổ sung năm sinh ở hồ sơ.';
-- Mig 1012: app.student cấp quyền đọc theo cột; cột mới không nhạy cảm nên cấp như các cột khác.
grant select (birth_year_missing) on app.student to authenticated;
alter table app.student alter column birth_year drop not null;
alter table app.student add constraint student_birth_year_required
  check (birth_year is not null or birth_year_missing);
-- Chỉ mục: lọc «Thiếu năm sinh» (T6), riêng phần nên rất nhỏ.
create index student_birth_year_missing_idx on app.student (branch_id) where birth_year is null;

-- T7: nhập năm sinh thì tắt cờ, bỏ khối file (khối tính lại theo năm sinh).
create or replace function app.student_clear_missing_birth_year()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.birth_year is not null and new.birth_year_missing then
    new.birth_year_missing := false;
    new.grade := null;
  end if;
  return new;
end;
$$;
create trigger student_clear_missing_birth_year before update of birth_year on app.student
  for each row execute function app.student_clear_missing_birth_year();

-- T5, T8: chữ thay cho phụ huynh chưa có tên, một chỗ duy nhất.
create or replace function app.missing_parent_name()
returns text
language sql
immutable
set search_path = ''
as $$ select 'Chưa có tên phụ huynh'::text $$;

-- T1: đọc cờ của dòng tệp.
create or replace function app.import_has_flag(p_row jsonb, p_flag text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select coalesce(lower(p_flag) = any (string_to_array(lower(regexp_replace(coalesce(p_row ->> 'co_nap', ''), '\s', '', 'g')), ',')), false)
$$;
revoke execute on function app.import_has_flag(jsonb, text) from public, anon, authenticated;

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1103: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;


-- T2: biến đánh dấu dòng thiếu năm sinh.
select pg_temp.patch_fn('app.import_one_student(jsonb)'::regprocedure,
  $o$  v_warnings jsonb := '[]'::jsonb;
  st app.student;$o$,
  $n$  v_warnings jsonb := '[]'::jsonb;
  v_missing_year boolean := false;
  st app.student;$n$);

-- T1, T2: ngay_sinh trống chỉ qua được khi dòng có cờ thieu_nam_sinh.
select pg_temp.patch_fn('app.import_one_student(jsonb)'::regprocedure,
  $o$  if app.import_text(p_row ->> 'ngay_sinh') is null then
    perform app.raise_error('HMT_NGAY_SINH_SAI', 'Thiếu ngày sinh (học sinh bắt buộc có năm sinh).');
  end if;
  if app.import_text(p_row ->> 'ngay_sinh') ~ '^[0-9]{4}$' then$o$,
  $n$  /* Mig 1103 (T1, T2): trống ngày sinh chỉ nạp được khi dòng có cờ thieu_nam_sinh; lưu năm sinh trống, cảnh báo. */
  if app.import_text(p_row ->> 'ngay_sinh') is null and app.import_has_flag(p_row, 'thieu_nam_sinh') then
    v_missing_year := true;
    v_warnings := v_warnings || to_jsonb('Thiếu năm sinh: nạp năm sinh trống theo cờ của tệp, bổ sung ở hồ sơ học sinh [THIEU_NAM_SINH].'::text);
  elsif app.import_text(p_row ->> 'ngay_sinh') is null then
    perform app.raise_error('HMT_NGAY_SINH_SAI', 'Thiếu ngày sinh (học sinh bắt buộc có năm sinh).');
  end if;
  if v_missing_year then
    null;
  elsif app.import_text(p_row ->> 'ngay_sinh') ~ '^[0-9]{4}$' then$n$);

-- T3: em thiếu năm sinh không có khối tính, không so khối tệp với khối tính.
select pg_temp.patch_fn('app.import_one_student(jsonb)'::regprocedure,
  $o$  if v_grade is not null and app.student_grade($o$,
  $n$  if v_grade is not null and v_year is not null and app.student_grade($n$);

-- T4: trùng R-CRM-27 khi cả hai trống năm sinh.
select pg_temp.patch_fn('app.import_one_student(jsonb)'::regprocedure,
  $o$     and s.birth_year = v_year$o$,
  $n$     and s.birth_year is not distinct from v_year$n$);

-- T2, T3: ghi cột đánh dấu; khối tệp chỉ lưu cho em thiếu năm sinh.
select pg_temp.patch_fn('app.import_one_student(jsonb)'::regprocedure,
  $o$  insert into app.student (code, parent_id, full_name, birth_date, birth_year, school, school_type, grade, gender, goal, branch_id, legacy_ref)
  values (v_code, v_parent, v_name, v_birth, v_year, app.import_text(p_row ->> 'truong'),
          app.import_text(p_row ->> 'loai_truong'), null, v_gender,$o$,
  $n$  insert into app.student (code, parent_id, full_name, birth_date, birth_year, birth_year_missing, school, school_type, grade, gender, goal, branch_id, legacy_ref)
  values (v_code, v_parent, v_name, v_birth, v_year, v_missing_year, app.import_text(p_row ->> 'truong'),
          app.import_text(p_row ->> 'loai_truong'), case when v_missing_year then v_grade::smallint end, v_gender,$n$);

-- T5: phụ huynh thiếu tên có cờ.
select pg_temp.patch_fn('app.import_one_parent(jsonb)'::regprocedure,
  $o$  if v_name is null then
    perform app.raise_error('HMT_THIEU_HO_TEN', 'Thiếu họ tên.');
  end if;$o$,
  $n$  /* Mig 1103 (T5): trống họ tên chỉ nạp được khi dòng có cờ thieu_ten_ph; tên ghi chữ thay, cảnh báo. */
  if v_name is null and app.import_has_flag(p_row, 'thieu_ten_ph') then
    v_name := app.missing_parent_name();
    v_warnings := v_warnings || to_jsonb('Thiếu tên phụ huynh: ghi «Chưa có tên phụ huynh» theo cờ của tệp, bổ sung ở hồ sơ [THIEU_TEN_PH].'::text);
  elsif v_name is null then
    perform app.raise_error('HMT_THIEU_HO_TEN', 'Thiếu họ tên.');
  end if;$n$);

select pg_temp.patch_fn('app.import_one_parent(jsonb)'::regprocedure,
  $o$      if app.normalize_person_name(ph.full_name) <> app.normalize_person_name(v_name) then$o$,
  $n$      if app.import_text(p_row ->> 'ho_ten') is not null and app.normalize_person_name(ph.full_name) <> app.normalize_person_name(v_name) then$n$);

-- T6: lọc em thiếu năm sinh (danh sách và đếm nhóm dùng chung điều kiện khối).
select pg_temp.patch_fn('app.list_students(jsonb,text,integer,integer)'::regprocedure,
  $o$       and (v_grade is null or (s.birth_year = any (v_grade_years) and app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year) = v_grade))$o$,
  $n$       and (v_grade is null or (s.birth_year = any (v_grade_years) and app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year) = v_grade))
       and (coalesce((p_filters ->> 'missing_birth_year')::boolean, false) is false or s.birth_year is null)$n$);
select pg_temp.patch_fn('app.student_group_counts(jsonb,text[])'::regprocedure,
  $o$       and (v_grade is null or (s.birth_year = any (v_grade_years) and app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year) = v_grade))$o$,
  $n$       and (v_grade is null or (s.birth_year = any (v_grade_years) and app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year) = v_grade))
       and (coalesce((p_filters ->> 'missing_birth_year')::boolean, false) is false or s.birth_year is null)$n$);

-- T3: danh sách Học sinh và hồ sơ học sinh hiện khối tệp khi trống năm sinh.
select pg_temp.patch_fn('app.list_students(jsonb,text,integer,integer)'::regprocedure,
  $o$'full_name', s.full_name, 'grade', app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year),$o$,
  $n$'full_name', s.full_name, 'grade', coalesce(app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year), case when s.birth_year is null then s.grade end),
             'birth_year_missing', s.birth_year is null,$n$);
select pg_temp.patch_fn('app.get_student_record(uuid)'::regprocedure,
  $o$'grade', app.student_grade(s.birth_year, s.branch_id),$o$,
  $n$'grade', coalesce(app.student_grade(s.birth_year, s.branch_id), case when s.birth_year is null then s.grade end),
    'birth_year_missing', s.birth_year is null,$n$);

-- T8: lọc phụ huynh chưa có tên (danh sách và đếm nhóm).
select pg_temp.patch_fn('app.list_parents(jsonb,text,integer,integer)'::regprocedure,
  $o$       and (v_branch is null or p.branch_id = v_branch)$o$,
  $n$       and (v_branch is null or p.branch_id = v_branch)
       and (coalesce((p_filters ->> 'missing_name')::boolean, false) is false or p.full_name = app.missing_parent_name())$n$);
select pg_temp.patch_fn('app.parent_group_counts(jsonb,text[])'::regprocedure,
  $o$       and (v_branch is null or p.branch_id = v_branch)$o$,
  $n$       and (v_branch is null or p.branch_id = v_branch)
       and (coalesce((p_filters ->> 'missing_name')::boolean, false) is false or p.full_name = app.missing_parent_name())$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);

select set_config('hmt.migration', '', false);
