-- 12.8 (thư Chat 13:33 21/12, mức CAO, mig 915): Dashboard Vận hành, khối A «Quy mô» (M3 trong HOP-THU/DASHBOARD-VH-DU-LIEU.md).
-- Hai hàm cho giao diện: app.ops_scale (4 thẻ Quy mô + xu hướng) và app.ops_pivot (bảng «Học sinh theo chiều», 9 chiều, Q-68, Q-71).
-- Chỉ dữ liệu, chưa giao diện. Quyền như app.report_overview: Báo cáo · Xem; phạm vi hẹp chỉ xem các cơ sở của mình (mig 865).
--
-- Định nghĩa (ghi để giao diện và người đọc số hiểu cùng một cách):
--  * «Chỗ học» = một dòng xếp lớp (app.enrollment_class) của ghi danh. Dòng NHAP_NHAM (xếp nhầm) bỏ hẳn. Lớp và ghi danh dữ liệu mẫu (is_demo) bỏ.
--  * Đang học (hôm nay) = chỗ học đang mở (chưa có ngày rời), ghi danh Đang học, lớp Đã duyệt. Học sinh đếm KHÔNG TRÙNG trong mỗi ô.
--  * Lớp đang chạy = lớp Đã duyệt có ít nhất một chỗ học Đang học. Sĩ số trung bình = số chỗ học ÷ số lớp.
--  * % lấp đầy = chỗ học ÷ sĩ số tối đa, chỉ tính lớp có đặt sĩ số tối đa (max_students > 0 ; 0 = không giới hạn).
--    Chiều Hình thức thuộc ghi danh, không thuộc lớp (một lớp có thể có cả hai hình thức), nên ô có chia theo Hình thức không có % lấp đầy (null).
--  * Vào trong tháng = chỗ học là dòng lớp ĐẦU TIÊN của ghi danh, bắt đầu trong tháng (chuyển lớp không tính là vào).
--    Nghỉ trong tháng = chỗ học kết thúc trong tháng với lý do Dừng hoặc Kết thúc (chuyển lớp không tính là nghỉ). Ròng = Vào − Nghỉ.
--  * Xu hướng: mỗi tháng một điểm = số học sinh có chỗ học đang mở tại cuối tháng (tháng hiện tại: hôm nay), trừ em đang bảo lưu ở ngày đó.
--  * Giáo viên chính của lớp (Chat 13:33) = người dạy nhiều buổi Done nhất trong N ngày tính đến ngày xem (N = tham số ops_main_teacher_days);
--    bằng nhau thì lấy người dạy buổi gần nhất. Lớp không có buổi Done trong khoảng: «Chưa có».
--  * Hình thức (Chat 13:33) theo ghi danh (enrollment.delivery_mode_code).

-- ---------------------------------------------------------------------------
-- (1) Tham số: số ngày xét «giáo viên chính» của lớp.
-- ---------------------------------------------------------------------------
select set_config('hmt.migration', 'on', false);
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values ('ops_main_teacher_days', 'Dashboard: số ngày xét giáo viên chính của lớp', 'INT', 'ngày', 7, 120, '30', false, 'VAN_HANH_LOP', null,
        'Giáo viên chính của lớp trên Dashboard Vận hành = người dạy nhiều buổi Done nhất trong số ngày này, tính đến ngày xem.')
on conflict (key) do nothing;
select set_config('hmt.migration', '', false);

-- Chỉ mục: tìm buổi Done theo khoảng ngày cho «giáo viên chính» (lọc trạng thái + ngày, đọc giáo viên, lớp).
create index if not exists class_session_done_date_idx on app.class_session (session_date, class_id, teacher_id) where status_code = 'DONE';

-- ---------------------------------------------------------------------------
-- (2) Phạm vi cơ sở của người xem.
-- Ai gọi: các hàm ops_* (không cấp cho người dùng). Đầu vào: cơ sở được chọn (null = tất cả trong phạm vi).
-- Kết quả: mảng cơ sở được xem; null = toàn hệ thống.
-- Luật: như app.report_overview (mig 211, 865): cần Báo cáo · Xem; Toàn hệ thống chọn cơ sở tuỳ ý; phạm vi hẹp chỉ cơ sở của mình.
-- ---------------------------------------------------------------------------
create or replace function app.ops_branches(p_branch_id uuid)
returns uuid[]
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('REPORT', 'XEM');
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem báo cáo.');
  end if;
  if v_scope = 'TOAN_HE_THONG' then
    return case when p_branch_id is null then null else array[p_branch_id] end;
  end if;
  -- Phạm vi hẹp: chọn cơ sở thì cơ sở đó phải thuộc mình; không chọn thì mọi cơ sở của mình.
  if p_branch_id is not null then
    if not app.in_my_branches(p_branch_id) then
      perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chỉ xem được báo cáo của cơ sở mình.');
    end if;
    return array[p_branch_id];
  end if;
  return (select app.my_branch_ids())::uuid[];
end;
$$;
revoke execute on function app.ops_branches(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (3) Giáo viên chính của lớp tại một ngày.
-- Ai gọi: app.ops_seat_rows. Đầu vào: mảng cơ sở (null = tất cả), ngày xem. Kết quả: (class_id, teacher_id).
-- ---------------------------------------------------------------------------
create or replace function app.ops_class_main_teacher(p_branches uuid[], p_as_of date)
returns table (class_id uuid, teacher_id uuid)
language sql
stable
security definer
set search_path = ''
as $$
  select distinct on (s.class_id) s.class_id, s.teacher_id
    from app.class_session s
   where s.status_code = 'DONE'
     and s.teacher_id is not null
     and s.session_date <= p_as_of
     and s.session_date > p_as_of - app.get_setting_int('ops_main_teacher_days')::integer
     and (p_branches is null or s.branch_id = any (p_branches))
   group by s.class_id, s.teacher_id
   order by s.class_id, count(*) desc, max(s.session_date) desc, s.teacher_id;
$$;
revoke execute on function app.ops_class_main_teacher(uuid[], date) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (4) Mọi chỗ học (hiện tại và lịch sử) kèm 9 chiều.
-- Ai gọi: các hàm ops_*. Đầu vào: mảng cơ sở, ngày xem. Kết quả: mỗi dòng xếp lớp một dòng.
-- dims: khoá của 9 chiều; khoá rỗng '' = chưa có (ví dụ lớp kèm riêng không có trình độ, lớp chưa có người chăm sóc).
-- ---------------------------------------------------------------------------
create or replace function app.ops_seat_rows(p_branches uuid[], p_as_of date)
returns table (enrollment_id uuid, student_id uuid, class_id uuid, max_students integer,
               start_date date, end_date date, end_reason text, is_first boolean, is_active boolean, dims jsonb)
language sql
stable
security definer
set search_path = ''
as $$
  select ec.enrollment_id, e.student_id, c.id, c.max_students, ec.start_date, ec.end_date, ec.end_reason,
         -- Dòng lớp đầu tiên của ghi danh (không tính dòng xếp nhầm): để đếm «Vào», chuyển lớp không tính.
         not exists (select from app.enrollment_class p
                      where p.enrollment_id = ec.enrollment_id
                        and p.end_reason is distinct from 'NHAP_NHAM'
                        and (p.start_date, p.created_at) < (ec.start_date, ec.created_at)),
         -- Đang học hôm nay: dòng đang mở, ghi danh Đang học, lớp Đã duyệt.
         ec.end_date is null and e.status_code = 'DANG_HOC' and c.status_code = 'DA_DUYET',
         jsonb_build_object(
           'branch', c.branch_id::text,
           'subject', c.subject_code,
           'grade', c.grade_code,
           'ctype', c.class_type_code,
           'level', coalesce(c.level_code, ''),
           'year', c.year_code,
           'mode', coalesce(e.delivery_mode_code, ''),
           'teacher', coalesce(mt.teacher_id::text, ''),
           'cskh', coalesce(c.cskh_id::text, ''))
    from app.enrollment_class ec
    join app.enrollment e on e.id = ec.enrollment_id
    join app.class c on c.id = ec.class_id
    left join app.ops_class_main_teacher(p_branches, p_as_of) mt on mt.class_id = c.id
   where ec.end_reason is distinct from 'NHAP_NHAM'
     and c.status_code in ('DA_DUYET', 'DA_DONG')
     and not c.is_demo
     and not e.is_demo
     and (p_branches is null or c.branch_id = any (p_branches));
$$;
revoke execute on function app.ops_seat_rows(uuid[], date) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (5) Nhãn và thứ tự của một giá trị chiều (để giao diện hiện thẳng).
-- Ai gọi: app.ops_pivot. Đầu vào: chiều, khoá. Kết quả: (label, sort_order); khoá rỗng = «Chưa có», xếp cuối.
-- ---------------------------------------------------------------------------
-- Danh mục của từng chiều lấy từ danh mục chung (môn, khối, loại lớp, trình độ, hình thức).
create or replace function app.ops_dim_catalog(p_dim text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case p_dim
           when 'subject' then 'SUBJECT'
           when 'grade' then 'GRADE'
           when 'ctype' then 'CLASS_TYPE'
           when 'level' then 'LEVEL'
           when 'mode' then 'STUDY_MODE'
         end;
$$;

create or replace function app.ops_dim_label(p_dim text, p_key text)
returns table (label text, sort_order integer)
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(x.label, nullif(p_key, ''), 'Chưa có'), x.sort_order
    from (select
            case p_dim
              when 'branch' then (select b.name from app.branch b where b.id::text = p_key)
              when 'teacher' then (select u.display_name from app.user_account u where u.id::text = p_key)
              when 'cskh' then (select u.display_name from app.user_account u where u.id::text = p_key)
              when 'year' then nullif(p_key, '')
              else (select ci.name from app.catalog_item ci where ci.catalog_code = app.ops_dim_catalog(p_dim) and ci.code = p_key)
            end as label,
            case p_dim
              when 'branch' then (select b.sort_order from app.branch b where b.id::text = p_key)
              when 'teacher' then null
              when 'cskh' then null
              when 'year' then null
              else (select ci.sort_order from app.catalog_item ci where ci.catalog_code = app.ops_dim_catalog(p_dim) and ci.code = p_key)
            end as sort_order) x;
$$;

revoke execute on function app.ops_dim_label(text, text) from public, anon, authenticated;
revoke execute on function app.ops_dim_catalog(text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (6) Mốc tháng: tháng xem (ngày 1) và các ngày chốt của 12 tháng gần nhất (tháng hiện tại chốt ở hôm nay).
-- Ai gọi: các hàm ops_*. Kết quả: (k = 0 cũ nhất … 11 = tháng xem, month = ngày 1, as_of = ngày chốt).
-- ---------------------------------------------------------------------------
create or replace function app.ops_months(p_month date)
returns table (k integer, month date, as_of date)
language sql
stable
set search_path = ''
as $$
  with t as (select (now() at time zone 'Asia/Ho_Chi_Minh')::date as today,
                    date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::date as m)
  select g.k,
         (t.m - make_interval(months => 11 - g.k))::date, -- allow-number: 12 điểm xu hướng theo khung Dashboard
         least((t.m - make_interval(months => 11 - g.k) + interval '1 month - 1 day')::date, t.today) -- allow-number: chỉ số tháng trong 12 điểm xu hướng
    from t, generate_series(0, 11) as g (k); -- allow-number: 12 tháng
$$;
revoke execute on function app.ops_months(date) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (7) Số liệu theo nhóm cho bảng nhiều chiều.
-- Ai gọi: app.ops_pivot, app.ops_scale. Đầu vào: mảng cơ sở, tháng, chiều hàng, chiều cột (null = không chia; hàng null = chỉ tổng).
-- Kết quả: mỗi nhóm một dòng; lvl 0 = ô (hàng × cột), 1 = cả hàng, 2 = tổng. Chỉ số: xem định nghĩa đầu file.
-- ---------------------------------------------------------------------------
create or replace function app.ops_pivot_groups(p_branches uuid[], p_month date, p_row text, p_col text)
returns table (lvl integer, rk text, ck text, students bigint, classes bigint, seats bigint, cap_seats bigint, max_seats bigint,
               new_count bigint, out_count bigint, trend bigint[])
language sql
stable
security definer
set search_path = ''
as $$
  with m as (select * from app.ops_months(p_month)),
       cur_m as (select month, as_of from m where k = 11), -- allow-number: điểm cuối = tháng xem
       r as (select s.*, coalesce(s.dims ->> p_row, '') as rk, coalesce(s.dims ->> p_col, '') as ck
               from app.ops_seat_rows(p_branches, (select as_of from cur_m)) s),
       cur as (select * from r where r.is_active),
       -- Mỗi lớp một lần trong từng nhóm (sĩ số tối đa không được cộng lặp theo số học sinh).
       per_class as (
         select case when grouping(cur.rk) = 1 then 2 when grouping(cur.ck) = 1 then 1 else 0 end as lvl, -- allow-number: mã cấp nhóm (0 ô, 1 hàng, 2 tổng)
                cur.rk, cur.ck, cur.class_id, max(cur.max_students) as mx, count(*) as n
           from cur
          group by grouping sets ((cur.rk, cur.ck, cur.class_id), (cur.rk, cur.class_id), (cur.class_id))),
       cls as (
         select pc.lvl, pc.rk, pc.ck, count(*) as classes, sum(pc.n) as seats,
                coalesce(sum(pc.n) filter (where pc.mx > 0), 0) as cap_seats,
                coalesce(sum(pc.mx) filter (where pc.mx > 0), 0) as max_seats
           from per_class pc group by pc.lvl, pc.rk, pc.ck),
       stu as (
         select case when grouping(cur.rk) = 1 then 2 when grouping(cur.ck) = 1 then 1 else 0 end as lvl, -- allow-number: mã cấp nhóm (0 ô, 1 hàng, 2 tổng)
                cur.rk, cur.ck, count(distinct cur.student_id) as students
           from cur group by grouping sets ((cur.rk, cur.ck), (cur.rk), ())),
       -- Vào, nghỉ trong tháng xem (theo hàng và tổng).
       flow as (
         select case when grouping(r.rk) = 1 then 2 else 1 end as lvl, r.rk, -- allow-number: mã cấp nhóm (0 ô, 1 hàng, 2 tổng)
                count(*) filter (where r.is_first and r.start_date >= cm.month and r.start_date <= cm.as_of) as new_count,
                count(*) filter (where r.end_reason in ('DUNG', 'KET_THUC') and r.end_date >= cm.month and r.end_date <= cm.as_of) as out_count
           from r, cur_m cm group by grouping sets ((r.rk), ())),
       -- Xu hướng: học sinh có chỗ học mở tại ngày chốt mỗi tháng, trừ em đang bảo lưu ngày đó.
       hist as (
         select case when grouping(r.rk) = 1 then 2 else 1 end as lvl, r.rk, m.k, count(distinct r.student_id) as n -- allow-number: mã cấp nhóm (0 ô, 1 hàng, 2 tổng)
           from r join m on r.start_date <= m.as_of and (r.end_date is null or r.end_date > m.as_of)
          where not exists (select from app.enrollment_hold h
                             where h.enrollment_id = r.enrollment_id and h.status_code in ('DANG_BAO_LUU', 'KET_THUC')
                               and h.start_date <= m.as_of and (h.end_date is null or h.end_date >= m.as_of))
          group by grouping sets ((r.rk, m.k), (m.k))),
       trend as (
         select t.lvl, t.rk, array_agg(coalesce(h.n, 0) order by t.k) as trend
           from (select distinct f.lvl, f.rk, m.k from flow f, m) t
           left join hist h on h.lvl = t.lvl and h.rk is not distinct from t.rk and h.k = t.k
          group by t.lvl, t.rk)
  select s.lvl, s.rk, s.ck, s.students, coalesce(c.classes, 0), coalesce(c.seats, 0), coalesce(c.cap_seats, 0), coalesce(c.max_seats, 0),
         f.new_count, f.out_count, tr.trend
    from stu s
    left join cls c on c.lvl = s.lvl and c.rk is not distinct from s.rk and c.ck is not distinct from s.ck
    left join flow f on s.lvl > 0 and f.lvl = s.lvl and f.rk is not distinct from s.rk
    left join trend tr on s.lvl > 0 and tr.lvl = s.lvl and tr.rk is not distinct from s.rk
  union all
  -- Hàng không còn ai đang học nhưng có vào, nghỉ hoặc xu hướng trong 12 tháng: vẫn trả để không mất số ròng.
  select f.lvl, f.rk, null, 0, 0, 0, 0, 0, f.new_count, f.out_count, tr.trend
    from flow f
    left join trend tr on tr.lvl = f.lvl and tr.rk is not distinct from f.rk
   where not exists (select from stu s where s.lvl = f.lvl and s.rk is not distinct from f.rk);
$$;
revoke execute on function app.ops_pivot_groups(uuid[], date, text, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (8) app.ops_pivot: bảng «Học sinh theo chiều».
-- Ai gọi: người có Báo cáo · Xem (phạm vi như report_overview).
-- Đầu vào: p_row = chiều hàng, p_col = chiều cột (null = không chia), p_branch_id (null = mọi cơ sở trong phạm vi), p_month (null = tháng này).
--   Chiều chỉ nhận danh sách cố định: branch, subject, grade, ctype, level, year, mode, teacher, cskh (không SQL động).
-- Kết quả jsonb: {row_dim, col_dim, month, months[12], columns[{key,label}], rows[{key,label,students,classes,seats,max_seats,
--   fill_percent,new,out,net,trend[12],cells[{key,students,classes,fill_percent}]}], total{...}}.
-- ---------------------------------------------------------------------------
-- % lấp đầy, một chữ số thập phân; null khi không có lớp đặt sĩ số tối đa hoặc nhóm chia theo Hình thức.
create or replace function app.ops_fill(p_cap_seats bigint, p_max_seats bigint, p_no_fill boolean)
returns numeric
language sql
immutable
set search_path = ''
as $$
  select case when p_no_fill or coalesce(p_max_seats, 0) = 0 then null
              else round(p_cap_seats * 100.0 / p_max_seats, 1) end; -- allow-number: phần trăm, một chữ số lẻ
$$;

-- Các chỉ số chung của một hàng hoặc của tổng, thành jsonb (thiếu số thì 0).
create or replace function app.ops_group_json(p_students bigint, p_classes bigint, p_seats bigint, p_cap_seats bigint, p_max_seats bigint,
                                              p_new bigint, p_out bigint, p_trend bigint[], p_no_fill boolean)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select jsonb_build_object(
    'students', coalesce(p_students, 0), 'classes', coalesce(p_classes, 0), 'seats', coalesce(p_seats, 0),
    'max_seats', coalesce(p_max_seats, 0), 'fill_percent', app.ops_fill(p_cap_seats, p_max_seats, p_no_fill),
    'new', coalesce(p_new, 0), 'out', coalesce(p_out, 0), 'net', coalesce(p_new, 0) - coalesce(p_out, 0),
    'trend', coalesce(to_jsonb(p_trend), '[]'::jsonb));
$$;
revoke execute on function app.ops_fill(bigint, bigint, boolean) from public, anon, authenticated;
revoke execute on function app.ops_group_json(bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint[], boolean) from public, anon, authenticated;

create or replace function app.ops_pivot(p_row text, p_col text default null, p_branch_id uuid default null, p_month date default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_dims constant text[] := array['branch', 'subject', 'grade', 'ctype', 'level', 'year', 'mode', 'teacher', 'cskh'];
  v_branches uuid[];
  v_month date := (select month from app.ops_months(p_month) where k = 11); -- allow-number: tháng xem
  v_no_fill boolean := 'mode' in (p_row, coalesce(p_col, ''));
begin
  v_branches := app.ops_branches(p_branch_id);
  -- Luật: chiều chỉ thuộc danh sách cố định (không SQL động); hàng và cột khác nhau.
  if p_row is null or not (p_row = any (v_dims)) or (p_col is not null and not (p_col = any (v_dims))) then
    perform app.raise_error('HMT_CHIEU_BAO_CAO_SAI', 'Chiều chia không hợp lệ.');
  end if;
  if p_row = p_col then
    perform app.raise_error('HMT_CHIEU_BAO_CAO_SAI', 'Chiều hàng và chiều cột phải khác nhau.');
  end if;

  return (
    with g as materialized (select * from app.ops_pivot_groups(v_branches, v_month, p_row, p_col)),
         lab as (select x.rk, l.label, l.sort_order from (select distinct rk from g where lvl = 1) x,
                   lateral app.ops_dim_label(p_row, x.rk) l),
         clab as (select x.ck, l.label, l.sort_order from (select distinct ck from g where lvl = 0 and p_col is not null) x,
                    lateral app.ops_dim_label(p_col, x.ck) l)
    select jsonb_build_object(
             'row_dim', p_row,
             'col_dim', p_col,
             'month', v_month,
             'months', (select jsonb_agg(to_char(month, 'YYYY-MM') order by k) from app.ops_months(p_month)),
             'columns', coalesce((select jsonb_agg(jsonb_build_object('key', ck, 'label', label)
                                                   order by sort_order nulls last, label collate "vi-VN-x-icu") from clab), '[]'::jsonb),
             'rows', coalesce((select jsonb_agg(
                                        app.ops_group_json(r.students, r.classes, r.seats, r.cap_seats, r.max_seats,
                                                           r.new_count, r.out_count, r.trend, v_no_fill)
                                        || jsonb_build_object(
                                             'key', r.rk, 'label', lab.label,
                                             'cells', coalesce((select jsonb_agg(jsonb_build_object(
                                                                         'key', c.ck, 'students', c.students, 'classes', c.classes,
                                                                         'fill_percent', app.ops_fill(c.cap_seats, c.max_seats, v_no_fill)))
                                                                  from g c where c.lvl = 0 and c.rk = r.rk and p_col is not null), '[]'::jsonb))
                                        order by lab.sort_order nulls last, lab.label collate "vi-VN-x-icu")
                                 from g r join lab on lab.rk = r.rk where r.lvl = 1), '[]'::jsonb),
             'total', (select app.ops_group_json(sum(t.students)::bigint, sum(t.classes)::bigint, sum(t.seats)::bigint,
                                                 sum(t.cap_seats)::bigint, sum(t.max_seats)::bigint, sum(t.new_count)::bigint,
                                                 sum(t.out_count)::bigint, max(t.trend), v_no_fill)
                         from g t where t.lvl = 2)) -- allow-number: mã cấp nhóm (0 ô, 1 hàng, 2 tổng)
      from (select 1) one);
end;
$$;
revoke execute on function app.ops_pivot(text, text, uuid, date) from public, anon;
grant execute on function app.ops_pivot(text, text, uuid, date) to authenticated;

-- ---------------------------------------------------------------------------
-- (9) app.ops_scale: 4 thẻ Quy mô.
-- Ai gọi: người có Báo cáo · Xem (phạm vi như report_overview). Đầu vào: p_branch_id (null = mọi cơ sở trong phạm vi), p_month (null = tháng này).
-- Kết quả jsonb: {month, as_of, students_active, students_on_hold, new, out, net, classes_running, avg_class_size,
--   seats, max_seats, fill_percent, months[12], trend[12]}.
-- Luật: R-BC-02 (bảo lưu đếm riêng: em có ghi danh Bảo lưu và không còn ghi danh Đang học nào); các số khác như định nghĩa đầu file.
-- ---------------------------------------------------------------------------
create or replace function app.ops_scale(p_branch_id uuid default null, p_month date default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branches uuid[] := app.ops_branches(p_branch_id);
  v_m record;
  v_g record;
  v_hold bigint;
begin
  select month, as_of into v_m from app.ops_months(p_month) where k = 11; -- allow-number: tháng xem
  select * into v_g from app.ops_pivot_groups(v_branches, v_m.month, null, null) where lvl = 2 limit 1; -- allow-number: mã cấp nhóm (0 ô, 1 hàng, 2 tổng)

  -- Luật R-BC-02: em bảo lưu đếm riêng, không cộng vào đang học.
  select count(distinct e.student_id) into v_hold
    from app.enrollment e
   where e.status_code = 'BAO_LUU' and not e.is_demo
     and (v_branches is null or e.branch_id = any (v_branches))
     and not exists (select from app.enrollment x where x.student_id = e.student_id and x.status_code = 'DANG_HOC');

  return app.ops_group_json(v_g.students, v_g.classes, v_g.seats, v_g.cap_seats, v_g.max_seats,
                            v_g.new_count, v_g.out_count, v_g.trend, false) || jsonb_build_object(
    'month', v_m.month,
    'as_of', v_m.as_of,
    'students_active', coalesce(v_g.students, 0),
    'students_on_hold', v_hold,
    'classes_running', coalesce(v_g.classes, 0),
    'avg_class_size', case when coalesce(v_g.classes, 0) = 0 then null else round(v_g.seats::numeric / v_g.classes, 1) end,
    'months', (select jsonb_agg(to_char(month, 'YYYY-MM') order by k) from app.ops_months(p_month)));
end;
$$;
revoke execute on function app.ops_scale(uuid, date) from public, anon;
grant execute on function app.ops_scale(uuid, date) to authenticated;
