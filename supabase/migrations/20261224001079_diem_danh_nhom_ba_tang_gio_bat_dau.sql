-- Migration 1079: màn «Điểm danh» (BUOI-11) nhóm ba tầng, mặc định Phụ trách › Giờ bắt đầu › Lớp (anh Trường yêu cầu 09:42 24/12, thư Chat 09:43).
-- app.attendance_board: chép bản MỚI NHẤT (20261220000904, không migration nào sau đó thay hàm này), đổi đúng bốn chỗ:
--   1. Trường nhóm thêm «start_time» (giờ bắt đầu buổi, khoá dạng HH24:MI nên sắp chữ cũng là sắp giờ tăng dần).
--   2. Nhóm tối đa BA tầng (trước: hai), các tầng khác nhau; khoá nhóm trả thêm k3; mảng groups đếm theo (k1, k2, k3).
--   3. Không gửi khoá group thì mặc định ["cskh", "start_time", "class"] (trước: ["date", "class"]). Liên kết cũ gửi group=date,class vẫn chạy như cũ.
--   4. Sắp theo từng tầng: Ngày mới trước; trường chữ (Phụ trách, Giáo viên, Lớp theo mã, Giờ) tăng dần, trống («Chưa giao») sau cùng.
-- Quyền, lọc, ô tìm, số đếm, phân trang ở máy chủ giữ nguyên. Không thêm bảng, không thêm chỉ mục (nhóm và sắp trên tập đã lọc theo khoảng ngày, như cũ).
-- app.attendance_group_key: khoá nhóm của một dòng Điểm danh theo một trường nhóm. Hàm con của app.attendance_board, không cấp cho ai gọi thẳng.
-- Đầu vào: trường nhóm (null = không nhóm tầng đó) và các giá trị của dòng. Kết quả: chuỗi khoá; Phụ trách, Giáo viên trống là '' («Chưa giao»).
create or replace function app.attendance_group_key(p_field text, p_date date, p_start time, p_class_code text, p_teacher text, p_cskh text)
returns text
language sql
stable
set search_path = ''
as $$
  select case p_field
           when 'date' then p_date::text
           when 'start_time' then to_char(p_start, 'HH24:MI')
           when 'class' then p_class_code
           when 'teacher' then coalesce(p_teacher, '')
           when 'cskh' then coalesce(p_cskh, '')
         end
$$;
revoke execute on function app.attendance_group_key(text, date, time, text, text, text) from public, anon, authenticated;

create or replace function app.attendance_board(p_filters jsonb default '{}'::jsonb, p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.session_read_scope();
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_class uuid := nullif(p_filters ->> 'class_id', '')::uuid;
  v_teacher uuid := nullif(p_filters ->> 'teacher_id', '')::uuid;
  v_cskh uuid := nullif(p_filters ->> 'cskh_id', '')::uuid;
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_quick text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'quick', '[]'::jsonb)));
  v_group text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'group', '["cskh", "start_time", "class"]'::jsonb)));
  v_g1 text;
  v_g2 text;
  v_g3 text;
  r record;
  v_result jsonb;
begin
  -- Luật nhóm của màn (anh Trường 24/12, thay Đ35 hai cấp ở màn này): tối đa ba tầng, khác nhau, chỉ theo trường cho phép.
  if cardinality(v_group) > 3 -- allow-number: màn Điểm danh nhóm tối đa ba tầng (anh chốt 24/12), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(v_group) x where x not in ('date', 'class', 'teacher', 'cskh', 'start_time'))
     or (select count(distinct x) from unnest(v_group) x) <> cardinality(v_group) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn tối đa ba trường nhóm khác nhau (ngày, giờ bắt đầu, lớp, giáo viên, phụ trách).');
  end if;
  v_g1 := v_group[1]; -- allow-number: tầng nhóm thứ nhất
  v_g2 := v_group[2]; -- allow-number: tầng nhóm thứ hai
  v_g3 := v_group[3]; -- allow-number: tầng nhóm thứ ba
  select * into r from app.attendance_range(p_filters);
  with base as materialized (
    select a.*, c.code as class_code, c.cskh_id
      from app.attendance_rows(r.d_from, r.d_to, nullif(p_filters ->> 'branch_id', '')::uuid, v_scope = 'TOAN_HE_THONG') a
      join app.class c on c.id = a.class_id
  ), f as materialized (
    select * from base
     where (v_class is null or class_id = v_class) and (v_teacher is null or teacher_id = v_teacher) and (v_cskh is null or cskh_id = v_cskh)
       -- Ô tìm (C-30-12): tên, mã học sinh; mã lớp; tên phụ huynh; SĐT phụ huynh chỉ khi người xem có Phụ huynh · Xem (như cột SĐT).
       and (v_q is null
            or base.class_code ilike '%' || v_q || '%'
            or exists (select from app.student st where st.id = base.student_id and st.search_text like '%' || v_q || '%')
            or exists (select from app.student st join app.parent pa on pa.id = st.parent_id
                        where st.id = base.student_id
                          and (app.fold_text(pa.full_name) like '%' || v_q || '%'
                               or (app.can_see_branch_wide('PARENT', 'XEM', pa.branch_id) and pa.search_text like '%' || v_q || '%'))))
  ), g as materialized (
    select f.*, tu.display_name as teacher_name, cu.display_name as cskh_name
      from f
      left join app.user_account tu on tu.id = f.teacher_id
      left join app.user_account cu on cu.id = f.cskh_id
     where cardinality(v_quick) = 0
        or ('CHUA_VAO_LOP' = any (v_quick) and f.needs_call and (f.session_date + f.start_time) <= (now() at time zone 'Asia/Ho_Chi_Minh'))
        or ('VANG' = any (v_quick) and f.effective in ('VANG_CO_PHEP', 'VANG_KHONG_PHEP'))
        or ('DI_MUON' = any (v_quick) and f.effective = 'DI_MUON')
        or ('CHUA_DIEM_DANH' = any (v_quick) and f.effective is null)
        or ('LECH' = any (v_quick) and f.ops_status <> f.teacher_status)
  ), k as materialized (
    select g.*,
           app.attendance_group_key(v_g1, g.session_date, g.start_time, g.class_code, g.teacher_name, g.cskh_name) as k1,
           app.attendance_group_key(v_g2, g.session_date, g.start_time, g.class_code, g.teacher_name, g.cskh_name) as k2,
           app.attendance_group_key(v_g3, g.session_date, g.start_time, g.class_code, g.teacher_name, g.cskh_name) as k3
      from g
  ), ordered as (
    -- Nhóm ngày: ngày mới trước; nhóm chữ (phụ trách, giáo viên theo tên; lớp theo mã; giờ bắt đầu HH24:MI): tăng dần, trống («Chưa giao») sau cùng.
    -- Trong nhóm: ngày mới trước, giờ, lớp, tên.
    select k.*, st.code as student_code, st.full_name as student_name, st.parent_id,
           row_number() over (order by
             case when v_g1 = 'date' then k.session_date end desc, nullif(case when v_g1 <> 'date' then k.k1 end, '') asc nulls last,
             case when v_g2 = 'date' then k.session_date end desc, nullif(case when v_g2 <> 'date' then k.k2 end, '') asc nulls last,
             case when v_g3 = 'date' then k.session_date end desc, nullif(case when v_g3 <> 'date' then k.k3 end, '') asc nulls last,
             k.session_date desc, k.start_time, k.class_code, k.session_id, st.full_name, k.attendance_id) as pos
      from k join app.student st on st.id = k.student_id
  ), page as (
    select * from ordered order by pos limit v_limit offset v_offset
  )
  select jsonb_build_object(
    'from', r.d_from, 'to', r.d_to,
    'total', (select count(*) from g),
    'rows', coalesce((
      select jsonb_agg(jsonb_build_object(
               'session_id', p.session_id, 'student_id', p.student_id, 'student_code', p.student_code, 'student_name', p.student_name,
               'session_date', p.session_date, 'start_time', to_char(p.start_time, 'HH24:MI'), 'end_time', to_char(p.end_time, 'HH24:MI'),
               'class_id', p.class_id, 'class_code', p.class_code, 'subject_name', sub.name, 'grade_code', c.grade_code,
               'parent_name', pa.full_name,
               'parent_phone', case when app.can_see_branch_wide('PARENT', 'XEM', pa.branch_id) then pa.phone end,
               'teacher_name', p.teacher_name, 'cskh_name', p.cskh_name,
               'locked', p.session_status = 'DONE',
               'ops_status_code', p.ops_status, 'teacher_status_code', p.teacher_status, 'teacher_marked_at', sa.teacher_marked_at,
               'contact_reason_code', p.contact_reason_code, 'contact_reason_name', rs.name, 'ops_note', p.ops_note,
               'teacher_note', sa.teacher_note, -- 903: ghi chú của giáo viên, chỉ xem (R-DD-05)
               'teacher_reason_name', tr.name, -- 904: lý do đi muộn, vắng do giáo viên chọn, chỉ xem (R-DD-08)
               'k1', p.k1, 'k2', p.k2, 'k3', p.k3)
             order by p.pos)
        from page p
        join app.class c on c.id = p.class_id
        join app.catalog_item sub on sub.catalog_code = c.subject_catalog and sub.code = c.subject_code
        join app.session_attendance sa on sa.id = p.attendance_id
        join app.parent pa on pa.id = p.parent_id
        left join app.catalog_item rs on rs.catalog_code = p.contact_reason_catalog and rs.code = p.contact_reason_code
        left join app.catalog_item tr on tr.catalog_code = sa.teacher_reason_catalog and tr.code = sa.teacher_reason_code), '[]'::jsonb),
    'groups', coalesce((
      select jsonb_agg(jsonb_build_object('k1', x.k1, 'k2', x.k2, 'k3', x.k3, 'count', x.n) order by x.k1, x.k2, x.k3)
        from (select k1, k2, k3, count(*) as n from k where v_g1 is not null group by k1, k2, k3) x), '[]'::jsonb),
    'summary', (
      select jsonb_build_object(
               'present', count(*) filter (where effective = 'CO_MAT'),
               'late', count(*) filter (where effective = 'DI_MUON'),
               'absent', count(*) filter (where effective in ('VANG_CO_PHEP', 'VANG_KHONG_PHEP')),
               'unmarked', count(*) filter (where effective is null),
               'mismatch', count(*) filter (where ops_status <> teacher_status),
               'not_in_class', count(*) filter (where needs_call and (session_date + start_time) <= (now() at time zone 'Asia/Ho_Chi_Minh')))
        from f),
    'classes', coalesce((
      select jsonb_agg(jsonb_build_object('id', c.id, 'code', c.code) order by c.code)
        from app.class c where c.id in (select class_id from base)), '[]'::jsonb),
    'teachers', coalesce((
      select jsonb_agg(jsonb_build_object('id', u.id, 'name', u.display_name) order by u.display_name, u.id)
        from app.user_account u where u.id in (select teacher_id from base)), '[]'::jsonb),
    'owners', coalesce((
      select jsonb_agg(jsonb_build_object('id', u.id, 'name', u.display_name) order by u.display_name, u.id)
        from app.user_account u where u.id in (select cskh_id from base)), '[]'::jsonb))
    into v_result;
  return v_result;
end;
$$;

revoke execute on function app.attendance_board(jsonb, integer, integer) from public, anon;
grant execute on function app.attendance_board(jsonb, integer, integer) to authenticated;
