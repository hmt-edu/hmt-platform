-- Migration 802 (C-1205-11, VỪA): app.list_my_approvals (CHUNG-15 Việc chờ tôi duyệt). (1) Mới nhất lên đầu (trước: chờ lâu nhất lên đầu), cả khi cắt trang;
-- (2) dòng Phiếu nghiệp vụ trả tên và mã học sinh của ticket gốc (không có học sinh thì phụ huynh), trước để trống. Chữ ký, quyền, bộ lọc không đổi; thân hàm chép từ migration 557.
select set_config('hmt.migration', 'on', false);

create or replace function app.list_my_approvals(p_filters jsonb default '{}'::jsonb, p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(coalesce(p_limit, app.get_setting_int('list_page_size_default')), app.get_setting_int('list_page_size_max'));
  v_kind text := nullif(p_filters ->> 'kind', '');
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_counts jsonb;
  v_total bigint;
  v_rows jsonb;
begin
  with i as materialized (select * from app.my_approval_items() x where v_branch is null or x.branch_id = v_branch),
       f as (select * from i where v_kind is null or i.kind = v_kind)
  select coalesce((select jsonb_object_agg(kind, n) from (select kind, count(*) as n from i group by kind) c), '{}'::jsonb),
         (select count(*) from f),
         coalesce((select jsonb_agg(jsonb_build_object('kind', x.kind, 'ref_id', x.ref_id, 'code', x.code, 'subject_name', coalesce(x.subject_name, case x.kind when 'PHIEU_NGHIEP_VU' then pn.name end),
                                                       'subject_code', coalesce(x.subject_code, case x.kind when 'PHIEU_NGHIEP_VU' then pn.code end),
                                                       'detail', x.detail, 'level_no', x.level_no, 'level_total', x.level_total, 'level_label', x.level_label,
                                                       'creator_name', app.staff_display_name(x.creator_id),
                                                       'open_id', case x.kind
                                                         when 'HOAN_PHI' then (select r.enrollment_id from app.refund_request r where r.id = x.ref_id)
                                                         when 'DUNG_HOC' then (select r.enrollment_id from app.enrollment_stop r where r.id = x.ref_id)
                                                         when 'BAO_LUU' then (select r.enrollment_id from app.enrollment_hold r where r.id = x.ref_id)
                                                         when 'CHUYEN_LOP' then (select r.enrollment_id from app.class_transfer r where r.id = x.ref_id)
                                                         else x.ref_id end, 'waiting_since', x.waiting_since,
                                                       'branch_code', (select b.code from app.branch b where b.id = x.branch_id))
                                    order by x.waiting_since desc, x.code, x.ref_id)
                     from (select * from f order by waiting_since desc, code, ref_id limit v_limit offset greatest(coalesce(p_offset, 0), 0)) x
                     -- Phiếu nghiệp vụ: đối tượng là học sinh của ticket gốc, không có học sinh thì phụ huynh (mig 802).
                     left join lateral (select coalesce(st.full_name, pa.full_name) as name, coalesce(st.code, pa.code) as code
                                          from app.ticket_task k join app.ticket t on t.id = k.ticket_id
                                          left join app.student st on st.id = t.student_id left join app.parent pa on pa.id = t.parent_id
                                         where x.kind = 'PHIEU_NGHIEP_VU' and k.id = x.ref_id) pn on true), '[]'::jsonb)
    into v_counts, v_total, v_rows;
  return jsonb_build_object('total', v_total, 'counts', v_counts, 'rows', v_rows);
end;
$$;
revoke execute on function app.list_my_approvals(jsonb, integer, integer) from public, anon, authenticated;
grant execute on function app.list_my_approvals(jsonb, integer, integer) to authenticated;
