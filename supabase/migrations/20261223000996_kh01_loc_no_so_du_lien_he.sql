-- Migration 996 (Chat cấp, thư 00:02 23/12): soi UX Khách hàng 22/12 dòng 3 (KH-01). Danh sách Phụ huynh lọc được «Còn nợ», «Thu thừa»,
-- «Lần liên hệ cuối trước ngày …» (gồm cả chưa liên hệ lần nào): việc CSKH cần hằng ngày.
--   (1) app.parent_extra_match MỚI: một điều kiện dùng chung cho danh sách và Group By (không lặp luật).
--   (2) app.list_parents: chép nguyên bản mới nhất mig 975 (#1666), CHỈ thêm hai khoá lọc `balance_sign`, `last_contact_before`.
--   (3) app.parent_group_counts: chép nguyên bản mig 603, CHỈ thêm cùng hai khoá để số đếm nhóm khớp danh sách.
-- Không thêm chỉ mục: số dư dùng customer_balance_parent_idx (parent_id, seq); liên hệ dùng note_contact_idx
-- (entity_type, entity_id, created_at desc) có sẵn (mig 217, 694); con dùng student_parent_idx.

-- (1) app.parent_extra_match(phụ huynh, dấu số dư, mốc liên hệ): true khi phụ huynh khớp hai bộ lọc mig 996. Gọi bên trong
-- list_parents, parent_group_counts (đã kiểm quyền ở đó; không cấp cho người dùng). Luật:
--   · balance_sign NO: tổng các dòng số dư khách hàng < 0 (còn nợ); THUA: > 0 (thu thừa). Cùng cách tính với màn Số dư (TC-14).
--   · last_contact_before: không có lần liên hệ (ghi chú có kênh, chưa huỷ) trên hồ sơ phụ huynh hay hồ sơ con đang dùng từ ngày đó
--     (giờ Hà Nội) trở đi; cùng nguồn với ô «Lần liên hệ cuối» của hồ sơ phụ huynh (app.record_last_contact PARENT + con).
create or replace function app.parent_extra_match(p_parent_id uuid, p_sign text, p_contact_before date)
returns boolean
language sql
stable
set search_path = ''
as $$
  select (p_sign is null
          or (p_sign = 'NO' and (select coalesce(sum(e.amount), 0) from app.customer_balance_entry e where e.parent_id = p_parent_id) < 0)
          or (p_sign = 'THUA' and (select coalesce(sum(e.amount), 0) from app.customer_balance_entry e where e.parent_id = p_parent_id) > 0))
     and (p_contact_before is null
          or not exists (
            select from app.note n
             where n.contact_channel_code is not null and not n.is_cancelled
               and n.created_at >= (p_contact_before::timestamp at time zone 'Asia/Ho_Chi_Minh')
               and ((n.entity_type = 'PARENT' and n.entity_id = p_parent_id)
                    or (n.entity_type = 'STUDENT' and n.entity_id in (select s.id from app.student s
                                                                        where s.parent_id = p_parent_id and s.record_status = 'DANG_DUNG')))));
$$;
revoke execute on function app.parent_extra_match(uuid, text, date) from public, anon, authenticated;

-- (2) app.list_parents: bản mig 975, thêm hai khoá lọc.
create or replace function app.list_parents(p_filters jsonb default '{}'::jsonb, p_sort text default 'code_asc', p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('PARENT', 'XEM');
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_search text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'search', ''))), '');
  v_studying uuid := nullif(p_filters ->> 'studying_branch_id', '')::uuid; -- bộ lọc «Đang học tại» (một cơ sở)
  v_sign text := nullif(p_filters ->> 'balance_sign', ''); -- mig 996: NO = còn nợ, THUA = thu thừa
  v_contact_before date := nullif(p_filters ->> 'last_contact_before', '')::date; -- mig 996: lần liên hệ cuối trước ngày này (giờ VN) hoặc chưa liên hệ
  v_result jsonb;
begin
  -- Luật R-CRM-26 và chính sách parent_read (migration 422): hồ sơ phụ huynh dùng chung cho Toàn hệ thống và Cơ sở; phạm vi hẹp hơn không đọc.
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem phụ huynh.');
  end if;
  -- Mig 996: lọc theo số dư là dữ liệu tiền, chỉ người xem được Phiếu thu mới dùng (cùng quyền với màn Số dư khách hàng).
  if v_sign is not null and app.permission_scope('RECEIPT', 'XEM') is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền lọc theo số dư.');
  end if;
  with f as not materialized (
    select p.*,
           exists (select from app.enrollment e where e.parent_id = p.id and e.status_code in ('CHO_XEP_LOP', 'DA_XEP_LOP', 'DANG_HOC')) as studying
      from app.parent p
     where p.record_status = 'DANG_DUNG'
       and (v_branch is null or p.branch_id = v_branch)
       and (v_search is null or p.search_text like '%' || v_search || '%')
       -- Luật KH-01 (canvas 9933): «Đang học tại» = có ghi danh Đã xếp lớp hoặc Đang học ở cơ sở đó (cùng nghĩa với cột «Đang học tại»).
       and (v_studying is null or exists (select from app.enrollment se where se.parent_id = p.id and se.branch_id = v_studying
                                           and se.status_code in ('DA_XEP_LOP', 'DANG_HOC')))
       -- Mig 996 (soi UX Khách hàng 22/12 dòng 3): Còn nợ, Thu thừa, Lần liên hệ cuối (app.parent_extra_match).
       and app.parent_extra_match(p.id, v_sign, v_contact_before)
  ), g as (
    select * from f
     where cardinality(v_status) = 0
        or ('DANG_HOC' = any (v_status) and f.studying)
        or ('CHUA_DANG_HOC' = any (v_status) and not f.studying)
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
             'id', p.id, 'code', p.code, 'full_name', p.full_name, 'phone', p.phone,
             'branch_code', b.code, 'is_studying', p.studying,
             'children_count', (select count(*) from app.student s where s.parent_id = p.id and s.record_status = 'DANG_DUNG'),
             'studying_at', coalesce((select jsonb_agg(distinct eb.code order by eb.code) from app.enrollment e join app.branch eb on eb.id = e.branch_id
                                       where e.parent_id = p.id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')), '[]'::jsonb),
             -- Mig 975: có con chỉ có ghi danh Chờ xếp lớp (chưa có lớp) → giao diện ghi «Chờ xếp lớp» thay «—».
             'waiting_class', exists (select from app.enrollment e where e.parent_id = p.id and e.status_code = 'CHO_XEP_LOP'))
             order by case when p_sort = 'name_asc' then p.full_name end, case when p_sort = 'code_desc' then p.code end desc, p.code), '[]'::jsonb))
    into v_result
    from page p join app.branch b on b.id = p.branch_id;
  return v_result;
end;
$$;


-- (3) app.parent_group_counts: bản mig 603, thêm hai khoá lọc.
create or replace function app.parent_group_counts(p_filters jsonb default '{}'::jsonb, p_fields text[] default array[]::text[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('PARENT', 'XEM');
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_search text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'search', ''))), '');
  v_studying uuid := nullif(p_filters ->> 'studying_branch_id', '')::uuid;
  v_sign text := nullif(p_filters ->> 'balance_sign', ''); -- mig 996: NO = còn nợ, THUA = thu thừa
  v_contact_before date := nullif(p_filters ->> 'last_contact_before', '')::date; -- mig 996: lần liên hệ cuối trước ngày này (giờ VN) hoặc chưa liên hệ
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  -- Luật R-CRM-26 và chính sách parent_read (migration 422, 573): chỉ phạm vi Toàn hệ thống, Cơ sở đọc (cùng điều kiện với list_parents).
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem phụ huynh.');
  end if;
  -- Mig 996: lọc theo số dư là dữ liệu tiền, chỉ người xem được Phiếu thu mới dùng (cùng quyền với màn Số dư khách hàng).
  if v_sign is not null and app.permission_scope('RECEIPT', 'XEM') is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền lọc theo số dư.');
  end if;
  -- Luật: chỉ nhóm theo các trường cho phép, tối đa hai cấp, hai cấp khác nhau (Group By K1_nhom).
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('status', 'branch'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (tình trạng, cơ sở tiếp nhận).');
  end if;
  with f as not materialized (
    select p.branch_id,
           exists (select from app.enrollment e where e.parent_id = p.id and e.status_code in ('CHO_XEP_LOP', 'DA_XEP_LOP', 'DANG_HOC')) as studying
      from app.parent p
     where p.record_status = 'DANG_DUNG'
       and (v_branch is null or p.branch_id = v_branch)
       and (v_search is null or p.search_text like '%' || v_search || '%')
       and (v_studying is null or exists (select from app.enrollment se where se.parent_id = p.id and se.branch_id = v_studying
                                           and se.status_code in ('DA_XEP_LOP', 'DANG_HOC')))
       -- Mig 996 (soi UX Khách hàng 22/12 dòng 3): Còn nợ, Thu thừa, Lần liên hệ cuối (app.parent_extra_match).
       and app.parent_extra_match(p.id, v_sign, v_contact_before)
  ), g as (
    select * from f
     where cardinality(v_status) = 0
        or ('DANG_HOC' = any (v_status) and f.studying)
        or ('CHUA_DANG_HOC' = any (v_status) and not f.studying)
  ), keyed as (
    select case v_f1 when 'status' then case when g.studying then 'DANG_HOC' else 'CHUA_DANG_HOC' end when 'branch' then g.branch_id::text end as k1,
           case v_f2 when 'status' then case when g.studying then 'DANG_HOC' else 'CHUA_DANG_HOC' end when 'branch' then g.branch_id::text end as k2
      from g
  ), grouped as (select k1, k2, count(*) as n from keyed group by k1, k2), labeled as (
    select x.*,
           case when v_f1 = 'status' then case x.k1 when 'DANG_HOC' then 'Có con đang học' when 'CHUA_DANG_HOC' then 'Chưa có con đang học' end
                else (select b.code || ' ' || b.name from app.branch b where b.id = x.k1::uuid) end as l1,
           case when v_f2 = 'status' then case x.k2 when 'DANG_HOC' then 'Có con đang học' when 'CHUA_DANG_HOC' then 'Chưa có con đang học' end
                when v_f2 = 'branch' then (select b.code || ' ' || b.name from app.branch b where b.id = x.k2::uuid) end as l2
      from grouped x
  )
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(x.k1, ''), 'l1', x.l1,
             'k2', case when v_f2 is null then null else coalesce(x.k2, '') end,
             'l2', case when v_f2 is null then null else x.l2 end,
             'count', x.n) order by x.k1 nulls first, x.k2 nulls first), '[]'::jsonb))
    into v_result
    from labeled x;
  return v_result;
end;
$$;
