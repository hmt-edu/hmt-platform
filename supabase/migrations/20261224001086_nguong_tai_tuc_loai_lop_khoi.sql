-- Migration 1086 (code-b, 24/12/2026; Q-183 anh OK, thư Chat 10:46; Chat 11:00 OK phân tích): ngưỡng giờ nhắc tái tục theo LOẠI LỚP và KHỐI.
-- Mặc định theo file cơ sở: lớp riêng 10 giờ; lớp chung 15 giờ (khối thấp), 20 giờ (khối 8–12). Admin sửa ở Cấu hình, ghi đè theo cơ sở.
-- Làm gì:
--   (1) Bốn tham số mới (giá trị chung + ghi đè theo cơ sở): renew_hours_private, renew_hours_group_low, renew_hours_group_high,
--       renew_group_high_grades (danh sách mã khối, vì danh mục Khối là danh mục mở: không suy nhóm từ số trong mã hay thứ tự).
--   (2) app.renew_hours_pick (luật chọn, thuần) và app.renew_hours_threshold(cơ sở, loại lớp, khối): MỘT chỗ trả ngưỡng.
--       Lớp riêng = loại LR; mọi loại khác là lớp chung; khối không có trong danh sách khối cao thì dùng ngưỡng khối thấp.
--   (3) Thay mọi chỗ đang đọc upsale_hours_left_threshold (vá thân đang chạy qua pg_get_functiondef, mỗi chỗ thay khớp đúng một lần):
--       expiring_enrollment_rows (1001: Sắp hết giờ, Group By), generate_upsale_tickets và upsale_math_generate (963: tự sinh phiếu),
--       work_renewals (865: Việc của tôi), list_class_students (995: cờ below_threshold), ph_hours_orders (cổng Phụ huynh, theo LỚP).
--   (4) Tham số cũ upsale_hours_left_threshold: NGỪNG đọc hẳn (Chat 11:00: không làm giá trị dự phòng, tránh hai nguồn); ghi mô tả.
-- Toán lớp chung (Q-133): TỔNG giờ Đại + Hình theo em so với ngưỡng lớp chung theo khối của lớp đại diện (hai lớp cùng khối).
-- Ngưỡng ngày (upsale_days_left_threshold, 30 ngày) giữ nguyên.
-- Chỉ mục: không thêm. Ngưỡng đọc một lần mỗi cơ sở (CTE br, th như mig 1001, 865); lớp đọc theo khoá chính.

select set_config('hmt.migration', 'on', false);

-- (1) Tham số.
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('renew_hours_private', 'Ngưỡng tái tục theo giờ còn: lớp riêng', 'NUMERIC', 'giờ', 0, 100, '10', true, 'BAN_HANG', 'Q-183',
   'Lớp riêng: giờ còn bằng hoặc dưới số này thì gắn «Sắp hết giờ» và tự sinh phiếu tái tục.'),
  ('renew_hours_group_low', 'Ngưỡng tái tục theo giờ còn: lớp chung', 'NUMERIC', 'giờ', 0, 100, '15', true, 'BAN_HANG', 'Q-183',
   'Lớp chung, khối không thuộc danh sách khối cao: giờ còn bằng hoặc dưới số này thì gắn «Sắp hết giờ» và tự sinh phiếu tái tục.'),
  ('renew_hours_group_high', 'Ngưỡng tái tục theo giờ còn: lớp chung khối cao', 'NUMERIC', 'giờ', 0, 100, '20', true, 'BAN_HANG', 'Q-183',
   'Lớp chung thuộc khối cao (danh sách ở tham số «Khối cao»): giờ còn bằng hoặc dưới số này thì gắn «Sắp hết giờ» và tự sinh phiếu tái tục.'),
  ('renew_group_high_grades', 'Khối cao (dùng ngưỡng tái tục lớp chung khối cao)', 'TEXT', null, null, null, 'K08, K09, K10, K11, K12', true, 'BAN_HANG', 'Q-183',
   'Mã khối, cách nhau bằng dấu phẩy (khoảng trắng bỏ qua). Lớp chung thuộc các khối này dùng ngưỡng «lớp chung khối cao»; khối khác dùng ngưỡng «lớp chung».')
on conflict (key) do nothing;

update app.setting_def
   set description = 'KHÔNG CÒN DÙNG từ mig 1086 (Q-183): thay bởi ngưỡng theo loại lớp và khối (renew_hours_private, renew_hours_group_low, renew_hours_group_high).'
 where key = 'upsale_hours_left_threshold';

-- (2) Luật chọn ngưỡng (thuần, để hàm đọc theo cơ sở MỘT lần rồi chọn theo từng dòng).
create or replace function app.renew_hours_pick(p_class_type text, p_grade text, p_private numeric, p_low numeric, p_high numeric, p_high_grades text[])
returns numeric
language sql
immutable
set search_path = ''
as $$
  select case
           -- Luật Q-183: lớp riêng.
           when p_class_type = 'LR' then p_private
           -- Luật Q-183: lớp chung khối cao.
           when p_grade = any (p_high_grades) then p_high
           -- Lớp chung khối khác (và lớp chưa có khối).
           else p_low
         end;
$$;

-- Đọc tham số không qua kiểm quyền của app.get_setting: hàm cổng Phụ huynh cũng cần ngưỡng (phụ huynh không được đọc tham số),
-- như app.portal_low_hours_threshold bản 645. Nội bộ, thu quyền. Ghi đè theo cơ sở thắng giá trị chung.
create or replace function app.renew_setting_raw(p_key text, p_branch uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select sb.value from app.setting_branch sb where sb.setting_key = p_key and sb.branch_id = p_branch and sb.is_active),
                  (select d.value from app.setting_def d where d.key = p_key));
$$;
revoke all on function app.renew_setting_raw(text, uuid) from public, anon, authenticated;

-- Danh sách khối cao của cơ sở (bỏ khoảng trắng, bỏ ô trống).
create or replace function app.renew_high_grades(p_branch uuid)
returns text[]
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(array_remove(string_to_array(replace(app.renew_setting_raw('renew_group_high_grades', p_branch), ' ', ''), ','), ''), '{}');
$$;

-- Ngưỡng giờ nhắc tái tục của (cơ sở, loại lớp, khối). Ai gọi: hàm nghiệp vụ (nội bộ). Luật Q-183.
create or replace function app.renew_hours_threshold(p_branch uuid, p_class_type text, p_grade text)
returns numeric
language sql
stable
security definer
set search_path = ''
as $$
  select app.renew_hours_pick(p_class_type, p_grade,
                              app.renew_setting_raw('renew_hours_private', p_branch)::numeric,
                              app.renew_setting_raw('renew_hours_group_low', p_branch)::numeric,
                              app.renew_setting_raw('renew_hours_group_high', p_branch)::numeric,
                              app.renew_high_grades(p_branch));
$$;
revoke all on function app.renew_hours_pick(text, text, numeric, numeric, numeric, text[]) from public, anon, authenticated;
revoke all on function app.renew_high_grades(uuid) from public, anon, authenticated;
revoke all on function app.renew_hours_threshold(uuid, text, text) from public, anon, authenticated;

-- (3) Vá thân đang chạy.
drop function if exists pg_temp.patch_fn(regprocedure, text[]);
create function pg_temp.patch_fn(p_fn regprocedure, p_pairs text[]) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int;
begin
  for i in 1 .. array_length(p_pairs, 1) / 2 loop -- allow-number: mảng xếp cặp (chữ cũ, chữ mới)
    v_n := (length(v_def) - length(replace(v_def, p_pairs[2 * i - 1], ''))) / length(p_pairs[2 * i - 1]); -- allow-number: chữ cũ ở vị trí lẻ
    if v_n <> 1 then
      raise exception 'Mig 1086: % chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, i, v_n;
    end if;
    v_def := replace(v_def, p_pairs[2 * i - 1], p_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  execute v_def;
end $f$;

-- (3a) Sắp hết giờ và Group By: đọc bốn tham số một lần mỗi cơ sở, chọn theo lớp của từng dòng.
select pg_temp.patch_fn('app.expiring_enrollment_rows(uuid,text)'::regprocedure, array[
  $o$           app.get_setting_numeric('upsale_hours_left_threshold', b.id) as hours_threshold,$o$,
  $n$           -- 1086 (Q-183): ngưỡng giờ theo loại lớp và khối, đọc một lần mỗi cơ sở.
           app.get_setting_numeric('renew_hours_private', b.id) as th_private,
           app.get_setting_numeric('renew_hours_group_low', b.id) as th_low,
           app.get_setting_numeric('renew_hours_group_high', b.id) as th_high,
           app.renew_high_grades(b.id) as th_high_grades,$n$,
  $o$    select g.*, br.hours_threshold, br.days_threshold,$o$,
  $n$    select g.*, app.renew_hours_pick(k.class_type_code, k.grade_code, br.th_private, br.th_low, br.th_high, br.th_high_grades) as hours_threshold, -- 1086
           br.days_threshold,$n$,
  $o$      from grp g
      join br on br.id = g.branch_id$o$,
  $n$      from grp g
      join br on br.id = g.branch_id
      join app.class k on k.id = g.class_id -- 1086: loại lớp, khối của dòng$n$]);

-- (3b) Tự sinh phiếu tái tục theo lớp.
select pg_temp.patch_fn('app.generate_upsale_tickets()'::regprocedure, array[
  $o$       and (c.hours_left <= app.get_setting_numeric('upsale_hours_left_threshold', c.branch_id)$o$,
  $n$       -- 1086 (Q-183): ngưỡng theo loại lớp và khối của lớp.
       and (c.hours_left <= (select app.renew_hours_threshold(c.branch_id, k.class_type_code, k.grade_code) from app.class k where k.id = c.class_id)$n$]);

-- (3c) Toán lớp chung (Q-133): tổng giờ theo em, ngưỡng lớp chung theo khối của lớp đại diện.
select pg_temp.patch_fn('app.upsale_math_generate()'::regprocedure, array[
  $o$       and (a.hours_left <= app.get_setting_numeric('upsale_hours_left_threshold', a.branch_id)$o$,
  $n$       -- 1086 (Q-183): ngưỡng lớp chung theo khối (lớp Toán lớp chung không phải lớp riêng).
       and (a.hours_left <= (select app.renew_hours_threshold(a.branch_id, k.class_type_code, k.grade_code) from app.class k where k.id = a.class_id)$n$]);

-- (3d) Việc của tôi: ngưỡng đọc một lần mỗi cơ sở, chọn theo lớp của phiếu; phiếu không còn lớp thì dùng ngưỡng lớp chung.
select pg_temp.patch_fn('app.work_renewals(boolean,uuid)'::regprocedure, array[
  $o$    select br.id, app.get_setting_numeric('upsale_hours_left_threshold', br.id) as hours,$o$,
  $n$    -- 1086 (Q-183): bốn tham số ngưỡng theo loại lớp và khối.
    select br.id, app.get_setting_numeric('renew_hours_private', br.id) as th_private,
           app.get_setting_numeric('renew_hours_group_low', br.id) as th_low,
           app.get_setting_numeric('renew_hours_group_high', br.id) as th_high,
           app.renew_high_grades(br.id) as th_high_grades,$n$,
  $o$     and (u.hours_left <= th.hours or$o$,
  $n$     and (u.hours_left <= coalesce((select app.renew_hours_pick(k.class_type_code, k.grade_code, th.th_private, th.th_low, th.th_high, th.th_high_grades)
                                      from app.class k where k.id = u.class_id), th.th_low) or$n$]);

-- (3e) Danh sách học sinh của lớp: cờ giờ còn dưới ngưỡng theo chính lớp đó.
select pg_temp.patch_fn('app.list_class_students(uuid,jsonb,text,integer,integer)'::regprocedure, array[
  $o$p.hours_left <= app.get_setting_numeric('upsale_hours_left_threshold', c.branch_id))$o$,
  $n$p.hours_left <= app.renew_hours_threshold(c.branch_id, c.class_type_code, c.grade_code)) -- 1086 (Q-183)$n$]);

-- (3f) Cổng Phụ huynh: «giờ còn thấp» theo LỚP của em (Chat 11:00). Giờ còn ở đây là tổng các ghi danh của em,
-- nên so với ngưỡng CAO NHẤT trong các lớp em đang học (báo sớm); em chưa có lớp thì dùng ngưỡng lớp chung của cơ sở.
create or replace function app.portal_low_hours_threshold_student(p_student_id uuid, p_branch_id uuid)
returns numeric
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select max(app.renew_hours_threshold(k.branch_id, k.class_type_code, k.grade_code))
       from app.enrollment e
       join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
       join app.class k on k.id = ec.class_id
      where e.student_id = p_student_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')),
    app.renew_hours_threshold(p_branch_id, null, null));
$$;
revoke all on function app.portal_low_hours_threshold_student(uuid, uuid) from public, anon, authenticated;

select pg_temp.patch_fn('app.ph_hours_orders(uuid)'::regprocedure, array[
  $o$'is_low', v_left <= app.portal_low_hours_threshold(v_branch),$o$,
  $n$'is_low', v_left <= app.portal_low_hours_threshold_student(p_student_id, v_branch), -- 1086 (Q-183): theo lớp$n$]);

-- Hàm cũ theo cơ sở: không còn nơi gọi; trả ngưỡng lớp chung (không đọc tham số cũ nữa).
create or replace function app.portal_low_hours_threshold(p_branch_id uuid)
returns numeric
language sql
stable
security definer
set search_path = ''
as $$
  select app.renew_hours_threshold(p_branch_id, null, null); -- 1086 (Q-183): ngừng đọc tham số cũ
$$;

drop function pg_temp.patch_fn(regprocedure, text[]);

-- Kiểm cuối: không hàm nào trong app còn đọc tham số cũ.
do $$
begin
  if exists (select from pg_proc p join pg_namespace n on n.oid = p.pronamespace
              where n.nspname = 'app' and p.prosrc like '%upsale_hours_left_threshold%' and p.proname <> 'clear_setting_override') then
    raise exception 'Mig 1086: còn hàm đọc upsale_hours_left_threshold';
  end if;
end $$;

select set_config('hmt.migration', '', false);
