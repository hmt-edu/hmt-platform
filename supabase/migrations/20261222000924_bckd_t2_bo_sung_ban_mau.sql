-- Migration 924 (Code E, việc 14.7 mục B, Chat cấp 00:44 22/12/2026, mức CAO): Báo cáo Khối Kinh doanh, bổ sung số cho Chi tiết cơ sở (BC-12)
-- theo bản mẫu, sau lượt soi CS9 trên staging (HOP-THU/14-7-BC12-LECH.md).
--   B1 app.bckd_days: kỳ là THÁNG ĐANG CHẠY (từ ngày 1, tới một ngày trong tháng, hôm nay nằm trong tháng) thì days_total = số ngày CẢ THÁNG.
--      Giao diện gửi kỳ tới hôm nay (để so cùng kỳ tháng trước), nên trước đây days_total = số ngày đã qua: mục tiêu tới hôm nay (pace_target)
--      bằng cả mục tiêu và dự báo bằng thực tế. Ảnh hưởng cả Tầng 1 (Tổng quan công ty) và Tầng 2.
--   B2 Tầng 2 KET_QUA: M01.parts_target {new, renew}, M01.parts_cmp {new, renew} như Tầng 1 (mig 921), cho thẻ DS mới, DS tái tục.
--   B4 Tầng 2 KET_QUA: HEAD {students, classes, staff}: học sinh đang học hôm nay, lớp đang chạy, nhân viên tư vấn (dòng tiêu đề trang).
--   B5 Tầng 2 TAI_TUC: M10.threshold = ngưỡng tốt tỉ lệ tái tục (tham số bc_renew_good_pct của cơ sở), để vẽ vạch «Đạt ngưỡng».
--   B6 app.report_class_table: thêm group_name (tên nhóm lớp), teacher_name (giáo viên các khung giờ đang dùng), max_students lấy cả từ lớp.
--   B7 Tầng 2 TUYEN_SINH: M07.by_dim.level_cmp (học lực kỳ so sánh) và level_sys (học lực cả hệ thống trong kỳ), cùng luật app.bckd_tested.
-- B3 (Nhân viên × 3 mục tiêu) làm ở mig 925 riêng.
-- Quyền: không đổi. Phạm vi đọc giữ app.bckd_scope (report_business, report_class_table); hàm con mới revoke hết.
-- Không đổi bảng, tham số. Chỉ mục: không thêm (đếm nhân viên theo user_role, branch_member đã có chỉ mục khoá ngoại; giáo viên lớp đọc class_slot
-- theo class_id đã có chỉ mục; học lực dùng lại app.bckd_tested).
select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- B1. app.bckd_days (chép mig 917, thêm một nhánh). Kết quả: days_total, days_elapsed, running.
-- Luật Q-86 (ngày lịch): ngày đã qua = từ đầu kỳ tới min(cuối kỳ, hôm nay).
-- Luật 924: kỳ bắt đầu ngày 1 của một tháng, kết thúc trong cùng tháng, và hôm nay nằm trong tháng đó → days_total = số ngày của tháng,
--   ngày đã qua tính tới hôm nay, running = true (mục tiêu tới hôm nay và dự báo cuối tháng tính theo cả tháng).
-- ---------------------------------------------------------------------------
create or replace function app.bckd_days(p_from date, p_to date, out days_total integer, out days_elapsed integer, out running boolean)
language sql
stable
set search_path = ''
as $$
  with x as (select (now() at time zone 'Asia/Ho_Chi_Minh')::date as today,
                    (date_trunc('month', p_from) + interval '1 month' - interval '1 day')::date as month_end),
       m as (select x.*, p_from = date_trunc('month', p_from)::date and p_to <= x.month_end
                         and x.today between p_from and x.month_end as month_running
               from x)
  select case when m.month_running then m.month_end - p_from + 1 else p_to - p_from + 1 end,
         case when m.month_running then m.today - p_from + 1
              else greatest(0, least(p_to, m.today) - p_from + 1) end,
         case when m.month_running then true else m.today between p_from and p_to end
    from m;
$$;
revoke execute on function app.bckd_days(date, date) from public, anon, authenticated;


-- ---------------------------------------------------------------------------
-- B4. Số đầu trang một cơ sở (Tầng 2). Không cấp cho ai.
-- Học sinh đang học: em đang học hôm nay (app.bckd_e_active, mig 918). Lớp đang chạy: lớp Đã duyệt có em đang học, không phải lớp mẫu.
-- Nhân viên tư vấn: tài khoản không khoá, có vai trò SALES đang dùng, thuộc cơ sở (cơ sở chính hoặc thành viên cơ sở đang dùng).
-- ---------------------------------------------------------------------------
create or replace function app.bckd_t2_head(p_branches uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'students', (select count(distinct a.student_id)
                   from app.bckd_e_active(p_branches, array[(now() at time zone 'Asia/Ho_Chi_Minh')::date]) a),
    -- Lớp đang chạy: cùng luật «Lớp đang chạy» của QUY_MO_LOP (mig 918) và M17 (mig 923): Đã duyệt, có ít nhất một em đang học hôm nay,
    -- không phải lớp mẫu (Ra soát #1575: không đếm lớp chưa có học sinh).
    'classes', (select count(distinct c.id)
                  from app.bckd_e_active(p_branches, array[(now() at time zone 'Asia/Ho_Chi_Minh')::date]) a
                  join app.class c on c.id = a.class_id
                 where c.status_code = 'DA_DUYET' and not c.is_demo),
    'staff', (select count(*) from app.user_account u
               where not u.is_locked
                 and exists (select from app.user_role r where r.user_id = u.id and r.role_code = 'SALES' and r.is_active)
                 and (u.branch_id = any (p_branches)
                      or exists (select from app.branch_member bm where bm.user_id = u.id and bm.is_active and bm.branch_id = any (p_branches)))));
$$;
revoke execute on function app.bckd_t2_head(uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- B7. Học lực của HS đã test trong một kỳ, đếm theo nhóm con (cùng luật và cùng cách xếp như M07.by_dim.level của mig 917). Không cấp cho ai.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_t2_levels(p_from date, p_to date, p_branches uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object('key', z.level_code, 'name', i.name, 'value', z.n)
                            order by coalesce(i.sort_order, 999999)), '[]'::jsonb) -- allow-number: «Chưa phân loại» xếp cuối, như mig 917
    from (select t.level_code, count(*) as n from app.bckd_tested(p_from, p_to, p_branches) t group by t.level_code) z
    left join app.catalog_item i on i.catalog_code = 'OPP_SUBSTAGE' and i.code = z.level_code;
$$;
revoke execute on function app.bckd_t2_levels(date, date, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Bước bổ sung của Tầng 2 (report_business gọi sau khi có kết quả 917/918). Không cấp cho ai.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_t2_enrich(p_section text, p_res jsonb, p_from date, p_to date, p_cf date, p_ct date,
                                              p_branches uuid[], p_all uuid[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_x jsonb;
  v_res jsonb := p_res;
begin
  if p_section = 'KET_QUA' then
    -- Luật B2: mục tiêu và số kỳ so sánh của DS mới, DS tái tục, cùng hàm Tầng 1 (mig 921) trên đúng một cơ sở.
    v_x := app.bckd_t1_ket_qua(p_from, p_to, p_cf, p_ct, p_branches);
    v_res := jsonb_set(v_res, '{M01_DOANH_SO}', (v_res -> 'M01_DOANH_SO')
             || jsonb_build_object('parts_target', jsonb_build_object('new', v_x -> 'TONG' -> 'target_new', 'renew', v_x -> 'TONG' -> 'target_renew'),
                                   'parts_cmp', jsonb_build_object('new', v_x -> 'TONG' -> 'new_cmp', 'renew', v_x -> 'TONG' -> 'renew_cmp')));
    -- Luật B4: số đầu trang.
    v_res := v_res || jsonb_build_object('HEAD', app.bckd_t2_head(p_branches));
  elsif p_section = 'TUYEN_SINH' then
    -- Luật B7: học lực kỳ so sánh (cơ sở) và cả hệ thống trong kỳ (mọi cơ sở đang dùng; chỉ số đếm gộp, không lộ số từng cơ sở).
    v_res := jsonb_set(v_res, '{M07_HS_DA_TEST,by_dim}', coalesce(v_res #> '{M07_HS_DA_TEST,by_dim}', '{}'::jsonb)
             || jsonb_build_object('level_cmp', app.bckd_t2_levels(p_cf, p_ct, p_branches),
                                   'level_sys', app.bckd_t2_levels(p_from, p_to, p_all)));
  elsif p_section = 'TAI_TUC' then
    -- Luật B5: ngưỡng tốt tỉ lệ tái tục của cơ sở (tham số, cùng ngưỡng chấm trạng thái M10 của mig 918).
    v_res := jsonb_set(v_res, '{M10_TAI_TUC}', (v_res -> 'M10_TAI_TUC')
             || jsonb_build_object('threshold', app.get_setting_int('bc_renew_good_pct', p_branches[1])));
  end if;
  return v_res;
end;
$$;
revoke execute on function app.bckd_t2_enrich(text, jsonb, date, date, date, date, uuid[], uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- app.report_business: chép bản mig 921, chỉ thêm bước bổ sung Tầng 2. Quyền, đầu vào, lỗi giữ nguyên (xem mig 917 mục 6).
-- ---------------------------------------------------------------------------
create or replace function app.report_business(p_tier text, p_section text, p_from date, p_to date, p_branch uuid default null,
                                               p_cmp text default 'prev', p_skip_imported boolean default false)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branches uuid[] := app.bckd_scope(p_tier, p_branch);
  v_all uuid[];
  v_cf date;
  v_ct date;
  v_days record;
  v_res jsonb;
begin
  -- Luật: khoảng ngày bắt buộc, ngày đến không trước ngày từ.
  if p_from is null or p_to is null or p_to < p_from then
    perform app.raise_error('HMT_BAO_CAO_KHOANG_NGAY_SAI', 'Khoảng ngày không hợp lệ: ngày đến phải sau hoặc bằng ngày từ.');
  end if;
  -- Luật: chỉ hai kiểu so sánh.
  if coalesce(p_cmp, 'prev') not in ('prev', 'yoy') then
    perform app.raise_error('HMT_BAO_CAO_SO_SANH_SAI', 'Kiểu so sánh không hợp lệ: chọn kỳ trước hoặc cùng kỳ năm trước.');
  end if;
  select r.cmp_from, r.cmp_to into v_cf, v_ct from app.bckd_compare_range(p_from, p_to, coalesce(p_cmp, 'prev')) r;
  select * into v_days from app.bckd_days(p_from, p_to);
  v_all := array(select b.id from app.branch b where b.is_active order by b.sort_order, b.code);

  -- Luật: bốn phần; TAI_TUC và LOP do mig 918 cung cấp (app.bckd_section_e).
  if p_section = 'KET_QUA' then
    v_res := app.bckd_section_ket_qua(p_tier, p_from, p_to, v_cf, v_ct, v_branches, v_all);
  elsif p_section = 'TUYEN_SINH' then
    v_res := app.bckd_section_tuyen_sinh(p_tier, p_from, p_to, v_cf, v_ct, v_branches, v_all, coalesce(p_skip_imported, false));
  elsif p_section in ('TAI_TUC', 'LOP') then
    if to_regprocedure('app.bckd_section_e(text, date, date, date, date, uuid[], uuid, text[])') is null then
      perform app.raise_error('HMT_BAO_CAO_PHAN_CHUA_CO', 'Phần báo cáo này chưa có số liệu.');
    end if;
    v_res := app.bckd_section_e(p_tier, p_from, p_to, v_cf, v_ct, v_branches, p_branch, array[p_section]);
  else
    perform app.raise_error('HMT_BAO_CAO_PHAN_SAI', 'Phần báo cáo không hợp lệ.');
  end if;

  -- Luật mig 921 (anh Trường, Chat 20:32 21/12): Tầng 1 mỗi chỉ số phải so được giữa các cơ sở; thêm số theo từng cơ sở.
  if p_tier = 'T1' then
    v_res := app.bckd_t1_enrich(p_section, v_res, p_from, p_to, v_cf, v_ct, v_branches, coalesce(p_skip_imported, false));
  else
    -- Luật mig 924 (việc 14.7 mục B): Tầng 2 thêm số theo bản mẫu.
    v_res := app.bckd_t2_enrich(p_section, v_res, p_from, p_to, v_cf, v_ct, v_branches, v_all);
  end if;

  return jsonb_build_object(
    'meta', jsonb_build_object(
      'tier', p_tier, 'section', p_section, 'from', p_from, 'to', p_to, 'cmp_from', v_cf, 'cmp_to', v_ct,
      'as_of', (now() at time zone 'Asia/Ho_Chi_Minh')::date, 'days_total', v_days.days_total, 'days_elapsed', v_days.days_elapsed,
      'branches', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'code', b.code, 'name', b.name) order by x.ord), '[]'::jsonb)
                     from unnest(v_branches) with ordinality as x(id, ord) join app.branch b on b.id = x.id),
      'notes', coalesce(v_res -> 'notes', '[]'::jsonb)),
    'metrics', v_res - 'notes');
end;
$$;
revoke execute on function app.report_business(text, text, date, date, uuid, text, boolean) from public, anon;
grant execute on function app.report_business(text, text, date, date, uuid, text, boolean) to authenticated;

-- ---------------------------------------------------------------------------
-- B6. app.report_class_table: chép bản mig 918, thêm group_name, teacher_name; max_students lấy cả từ lớp khi bảng lấp đầy không có.
-- Luật B6: giáo viên = tên các giáo viên của khung giờ đang dùng của lớp (app.class_slot), nối bằng dấu phẩy theo tên.
-- ---------------------------------------------------------------------------
create or replace function app.report_class_table(p_branch uuid, p_limit integer default 50, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branches uuid[] := app.bckd_scope('T2', p_branch);
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_win_from date := (now() at time zone 'Asia/Ho_Chi_Minh')::date - app.get_setting_int('bc_attend_window_days', p_branch)::integer;
  v_renew_from date := ((now() at time zone 'Asia/Ho_Chi_Minh')::date - make_interval(months => app.get_setting_int('bc_potential_months')::integer))::date;
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 100); -- allow-number: phân trang mặc định 50, tối đa 100 (luật Hiệu năng)
begin
  return (
    with cls as (
      select c.id, c.code, c.grade_code, c.class_type_code, c.max_students as class_max, g.display_name as group_name
        from app.class c
        left join app.class_group g on g.id = c.group_id
       where c.branch_id = any (v_branches) and c.status_code = 'DA_DUYET' and not c.is_demo),
    fill as (select * from app.bckd_e_fill(v_branches, v_today)),
    att as (select a.class_id, app.bckd_pct(sum(a.present), sum(a.marked)) as pct, sum(a.marked) as n
              from app.bckd_e_attend(v_branches, v_win_from, v_today) a group by a.class_id),
    hw as (select h.class_id, app.bckd_pct(sum(h.done_count), sum(h.required_count)) as pct
             from report.homework_summary h
            where h.branch_id = any (v_branches) and h.month_start >= date_trunc('month', v_win_from)::date group by h.class_id),
    rn as (select t.class_id, app.bckd_pct(count(*) filter (where t.outcome = 'CHOT'), count(*)) as pct, count(*) as n
             from app.bckd_e_tickets(v_branches) t
            where t.outcome in ('CHOT', 'MAT', 'QUA_HAN') and t.end_date between v_renew_from and v_today group by t.class_id),
    tc as (select s.class_id, string_agg(distinct u.display_name, ', ') as teacher_name
             from app.class_slot s join app.user_account u on u.id = s.teacher_id
            where s.is_active and s.class_id in (select cls.id from cls)
            group by s.class_id),
    r as (
      select c.id, c.code, c.group_name, tc.teacher_name, c.grade_code, c.class_type_code,
             coalesce(f.students, (select count(distinct a.student_id) from app.bckd_e_active(v_branches, array[v_today]) a where a.class_id = c.id)) as students,
             coalesce(f.max_students, c.class_max) as max_students, f.fill_pct, f.bucket, att.pct as attend_pct, hw.pct as homework_pct,
             rn.pct as renew_pct, rn.n as renew_n,
             app.bckd_rate_status(att.pct, null::integer, app.get_setting_int('bc_attend_good_pct', p_branch), app.get_setting_int('bc_attend_bad_pct', p_branch), true, p_branch) as attend_status,
             app.bckd_rate_status(rn.pct, rn.n::integer, app.get_setting_int('bc_renew_good_pct', p_branch), app.get_setting_int('bc_renew_bad_pct', p_branch), true, p_branch) as renew_status
        from cls c left join fill f on f.class_id = c.id left join att on att.class_id = c.id
        left join hw on hw.class_id = c.id left join rn on rn.class_id = c.id left join tc on tc.class_id = c.id),
    s as (
      select r.*, (case when r.bucket = 'VANG' then 1 else 0 end + case when r.attend_status = 'XAU' then 1 else 0 end
                   + case when r.renew_status = 'XAU' then 1 else 0 end) as bad_count
        from r)
    select jsonb_build_object(
      'total', (select count(*) from s),
      'rows', coalesce((select jsonb_agg(to_jsonb(p) order by p.bad_count desc, p.attend_pct nulls last, p.code)
                          from (select * from s order by s.bad_count desc, s.attend_pct nulls last, s.code limit v_limit offset greatest(coalesce(p_offset, 0), 0)) p), '[]')));
end;
$$;
revoke all on function app.report_class_table(uuid, integer, integer) from public, anon;
grant execute on function app.report_class_table(uuid, integer, integer) to authenticated;

select set_config('hmt.migration', '', false);
