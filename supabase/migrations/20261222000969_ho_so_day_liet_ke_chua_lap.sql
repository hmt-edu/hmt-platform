-- Migration 969 (QT-L1, soi UX 22/12 dòng 15; Chat 18:55): màn Giáo viên, trợ giảng (QT-16) báo trống trong khi có hàng trăm tài khoản
-- giáo viên, trợ giảng, người vận hành tưởng mất dữ liệu. app.list_teaching_profiles trả thêm tài khoản Giáo viên, Trợ giảng đang mở mà
-- CHƯA có hồ sơ dạy, dòng «Chưa lập» (has_profile = false, id null), để Admin bấm Lập hồ sơ.
-- Luật hiển thị:
--   - Dòng «Chưa lập» chỉ hiện khi không lọc theo Môn, Khối, Cơ sở thường dạy, Tình trạng (chưa có hồ sơ thì không có các thông tin đó).
--   - Lọc «Chưa lập» (p_filters.missing = true): chỉ các dòng này.
--   - Tìm theo tên, mã và lọc Loại (GV khi có vai trò Giáo viên, không thì TG; như app.list_teaching_candidates) áp cho cả hai loại dòng.
-- Ai gọi: như bản 313 (người có Cấu hình đào tạo · Xem). Đầu vào, kết quả: như bản 313, mỗi dòng thêm has_profile.
-- Bản trước: 20261121000313_qt16_ho_so_giao_vien.sql. Không thêm bảng, không thêm chỉ mục (user_role, teaching_profile.user_id đã có chỉ mục).

select set_config('hmt.migration', 'on', false);

create or replace function app.list_teaching_profiles(p_filters jsonb default '{}'::jsonb, p_sort text default 'name_asc', p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_q text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'search', ''))), '');
  v_kind text := nullif(p_filters ->> 'kind', '');
  v_subject text := nullif(p_filters ->> 'subject', '');
  v_grade text := nullif(p_filters ->> 'grade', '');
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_active boolean := nullif(p_filters ->> 'active', '')::boolean;
  v_missing boolean := coalesce(nullif(p_filters ->> 'missing', '')::boolean, false);
  -- Mig 969: dòng «Chưa lập» chỉ hiện khi không lọc theo thông tin của hồ sơ.
  v_with_missing boolean := v_subject is null and v_grade is null and v_branch is null and v_active is null;
  v_result jsonb;
begin
  if app.permission_scope('CONFIG_TRAINING', 'XEM') is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem hồ sơ giáo viên, trợ giảng.');
  end if;
  with f as not materialized (
    select p.id, p.user_id, u.display_name, u.staff_code, u.login_name, p.kind, p.is_active, p.note,
           p.subject_codes, p.grade_codes, p.branch_ids, true as has_profile
      from app.teaching_profile p
      join app.user_account u on u.id = p.user_id
     where not v_missing
       and (v_q is null or app.fold_text(u.display_name || ' ' || coalesce(u.staff_code, '')) like '%' || v_q || '%')
       and (v_kind is null or p.kind = v_kind)
       and (v_subject is null or v_subject = any (p.subject_codes))
       and (v_grade is null or v_grade = any (p.grade_codes))
       and (v_branch is null or v_branch = any (p.branch_ids))
       and (v_active is null or p.is_active = v_active)
    union all
    -- Mig 969: tài khoản Giáo viên, Trợ giảng đang mở chưa có hồ sơ dạy (cùng điều kiện app.list_teaching_candidates).
    select null::uuid, u.id, u.display_name, u.staff_code, u.login_name, c.kind, null::boolean, null::text,
           '{}'::text[], '{}'::text[], '{}'::uuid[], false
      from app.user_account u
      cross join lateral (select case when exists (select from app.user_role r where r.user_id = u.id and r.is_active and r.role_code = 'TEACHER')
                                      then 'GV' else 'TG' end as kind) c
     where v_with_missing
       and not u.is_locked
       and not exists (select from app.teaching_profile p where p.user_id = u.id)
       and exists (select from app.user_role r where r.user_id = u.id and r.is_active and r.role_code in ('TEACHER', 'TA'))
       and (v_q is null or app.fold_text(u.display_name || ' ' || coalesce(u.staff_code, '')) like '%' || v_q || '%')
       and (v_kind is null or c.kind = v_kind)
  ), page as (
    select * from f order by case when p_sort = 'name_desc' then f.display_name end desc, f.display_name, f.user_id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'user_id', p.user_id, 'name', p.display_name, 'staff_code', p.staff_code, 'login_name', p.login_name,
             'kind', p.kind, 'is_active', p.is_active, 'note', p.note, 'has_profile', p.has_profile,
             'subject_codes', to_jsonb(p.subject_codes), 'grade_codes', to_jsonb(p.grade_codes), 'branch_ids', to_jsonb(p.branch_ids),
             'subject_names', coalesce((select jsonb_agg(ci.name order by ci.sort_order) from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = any (p.subject_codes)), '[]'::jsonb),
             'grade_names', coalesce((select jsonb_agg(ci.name order by ci.sort_order) from app.catalog_item ci where ci.catalog_code = 'GRADE' and ci.code = any (p.grade_codes)), '[]'::jsonb),
             'branch_codes', coalesce((select jsonb_agg(b.code order by b.code) from app.branch b where b.id = any (p.branch_ids)), '[]'::jsonb))
             order by case when p_sort = 'name_desc' then p.display_name end desc, p.display_name, p.user_id), '[]'::jsonb))
    into v_result
    from page p;
  return v_result;
end;
$$;

select set_config('hmt.migration', '', false);
