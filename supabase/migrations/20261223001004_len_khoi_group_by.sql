-- Migration 1004 (Code E, 23/12/2026, Chat cấp số 01:16; Soi UX Đào tạo dòng 78, KH-08 Lên khối đầu năm: Group By Cơ sở, Khối hiện tại; rủi ro CAO vì đổi hàm đọc).
-- 1) app.preview_grade_promotion: chép bản 635, thêm bộ lọc old_grade (khối hiện tại) cho danh sách và total; số tóm tắt (eligible, skipped…) không đổi.
-- 2) app.grade_promotion_group_counts (mới): đếm em đủ điều kiện theo một hoặc hai trường nhóm (branch, old_grade), cùng bộ lọc branch_id, q
--    với preview_grade_promotion; chỉ Admin (luật 1 của KH-08, app.assert_account_admin). Khuôn trả về như expiring_group_counts.
-- Không thêm bảng, chỉ mục: tính trên app.grade_promotion_candidates như hàm xem trước.

select set_config('hmt.migration', 'on', false);

create or replace function app.preview_grade_promotion(p_filters jsonb default '{}'::jsonb, p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_q text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'q', ''))), '');
  -- 1004: lọc theo khối hiện tại (mở nhóm Group By «Khối hiện tại»); chỉ áp cho danh sách và total, không áp số tóm tắt.
  v_old_grade integer := nullif(p_filters ->> 'old_grade', '')::integer;
  v_result jsonb;
begin
  perform app.assert_account_admin(); -- Luật 1: chỉ Admin.
  with c as materialized (select * from app.grade_promotion_candidates(v_branch)),
  d as materialized (select * from app.grade_promotion_done_this_year(v_branch)),
  scoped as (select s.id, s.grade, s.graduated_on, (c.student_id is not null) as eligible, (d.student_id is not null) as done_year,
                    exists (select from app.enrollment e where e.student_id = s.id) as has_enrollment,
                    exists (select from app.enrollment e where e.student_id = s.id and e.status_code in ('CHO_XEP_LOP', 'DA_XEP_LOP', 'DANG_HOC')) as studying
               from app.student s left join c on c.student_id = s.id left join d on d.student_id = s.id
              where v_branch is null or s.branch_id = v_branch),
  page as (
    select s.id, s.code, s.full_name, s.branch_id, c.old_grade, c.new_grade
      from c join app.student s on s.id = c.student_id
     where (v_q is null or s.search_text like '%' || v_q || '%')
       and (v_old_grade is null or c.old_grade = v_old_grade)
     order by s.code, s.id limit v_limit offset v_offset)
  select jsonb_build_object(
           'eligible', (select count(*) from c),
           'graduating', (select count(*) from c where c.new_grade is null),
           'skipped', jsonb_build_object(
             'da_tot_nghiep', (select count(*) from scoped where graduated_on is not null and not done_year),
             'chua_co_khoi', (select count(*) from scoped where grade is null and graduated_on is null),
             'khong_dang_hoc', (select count(*) from scoped where grade is not null and graduated_on is null and not eligible and has_enrollment and not studying),
             'tiem_nang', (select count(*) from scoped where grade is not null and graduated_on is null and not eligible and not has_enrollment),
             'da_len_khoi_nam_nay', (select count(*) from scoped where done_year)),
           'last_run_at', (select max(ran_at) from d),
           'total', (select count(*) from c join app.student s on s.id = c.student_id
                      where (v_q is null or s.search_text like '%' || v_q || '%')
                        and (v_old_grade is null or c.old_grade = v_old_grade)),
           'rows', coalesce((select jsonb_agg(jsonb_build_object('student_id', p.id, 'code', p.code, 'full_name', p.full_name, 'branch_code', b.code,
                                                              'old_grade', p.old_grade, 'new_grade', p.new_grade) order by p.code, p.id)
                               from page p join app.branch b on b.id = p.branch_id), '[]'::jsonb))
    into v_result;
  return v_result;
end;
$$;


-- Đếm nhóm KH-08 (khuôn K03 Group By ở máy chủ). Ai gọi: Admin. Đầu vào: bộ lọc như preview_grade_promotion (branch_id, q), trường nhóm
-- (branch: cơ sở của học sinh; old_grade: khối hiện tại). Kết quả: {total, groups:[{k1,l1,k2,l2,count}]}. Lỗi HMT_NHOM_SAI khi trường lạ.
create or replace function app.grade_promotion_group_counts(p_filters jsonb default '{}'::jsonb, p_fields text[] default array[]::text[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_q text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'q', ''))), '');
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  perform app.assert_account_admin(); -- Luật 1 KH-08: chỉ Admin.
  -- Luật Đ35: chỉ nhóm theo trường cho phép, tối đa hai cấp, hai cấp khác nhau.
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('branch', 'old_grade'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (cơ sở, khối hiện tại).');
  end if;
  with g as (
    select s.branch_id, b.code as branch_code, c.old_grade
      from app.grade_promotion_candidates(v_branch) c
      join app.student s on s.id = c.student_id
      join app.branch b on b.id = s.branch_id
     where v_q is null or s.search_text like '%' || v_q || '%'
  ), keyed as (
    select case v_f1 when 'branch' then g.branch_id::text when 'old_grade' then g.old_grade::text end as k1,
           case v_f1 when 'branch' then g.branch_code when 'old_grade' then 'Khối ' || g.old_grade end as l1,
           case v_f2 when 'branch' then g.branch_id::text when 'old_grade' then g.old_grade::text end as k2,
           case v_f2 when 'branch' then g.branch_code when 'old_grade' then 'Khối ' || g.old_grade end as l2,
           case v_f1 when 'old_grade' then g.old_grade end as o1,
           case v_f2 when 'old_grade' then g.old_grade end as o2
      from g
  ), grouped as (select k1, l1, k2, l2, min(o1) as o1, min(o2) as o2, count(*) as n from keyed group by k1, l1, k2, l2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', coalesce(g.l1, ''),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else coalesce(g.l2, '') end,
             'count', g.n) order by g.o1 nulls last, g.l1, g.o2 nulls last, g.l2), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$$;

revoke execute on function app.grade_promotion_group_counts(jsonb, text[]) from public, anon;
grant execute on function app.grade_promotion_group_counts(jsonb, text[]) to authenticated;
