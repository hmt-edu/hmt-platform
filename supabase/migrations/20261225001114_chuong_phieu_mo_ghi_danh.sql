-- Mig 1114 (Chat 17:29 25/12, trả lời câu Code F 17:20, cách a): thông báo chuông CHO_DUYET và KET_QUA_DUYET của phiếu Hoàn phí, Dừng học,
-- Bảo lưu, Chuyển lớp mở hồ sơ ghi danh, giống màn «Việc chờ tôi duyệt» (/crm/ghi-danh/<ghi danh>).
-- Trước (mig 1106): entity_type trống, entity_id là id phiếu, nên bấm chuông không mở được.
-- Sau:
--   L1 entity_type 'ENROLLMENT', entity_id là ghi danh của phiếu; ref_kind giữ HOAN_PHI, DUNG_HOC, BAO_LUU, CHUYEN_LOP.
--   L2 Khoá chống trùng (ref_key) GIỮ id phiếu: hai phiếu cùng một ghi danh vẫn ra hai thông báo.
--      CHO_DUYET: «<loại>:<cấp>:<id phiếu>». KET_QUA_DUYET: «<tình trạng>:<id phiếu>:<thời điểm>».
--   L3 Người nhận không có quyền Ghi danh · Xem vẫn nhận thông báo nhưng chỉ có tiêu đề: app.notification_poll và
--      app.list_my_notifications trả entity_type, entity_id trống cho dòng ENROLLMENT với người đó (quyền tính một lần mỗi lần gọi).
--   Loại khác (đơn hàng, phiếu thu, lớp, yêu cầu buổi, phiếu nghiệp vụ) giữ như 1106.
-- Thông báo CHO_DUYET cũ chưa đọc của bốn loại này: khoá cũ không còn trong danh sách nên lượt tự sinh kế tiếp đánh dấu đã đọc và tạo
-- dòng mới theo khoá mới (người duyệt nghe chuông thêm một lần). Thông báo KET_QUA_DUYET cũ giữ nguyên.
-- Hàm dọn dữ liệu thử (purge_pred_set) chọn thông báo theo entity_type có trong note_target: dòng mới có 'ENROLLMENT' nên dọn theo ghi danh.
-- Vá trên thân đang chạy (bản 1106, chưa mig nào vá sau). SQL động có chủ đích: execute thân hàm đã thay, không có dữ liệu người dùng.
select set_config('hmt.migration', 'on', false);

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1114: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- app.notification_enrollment_of: ghi danh của phiếu theo ghi danh (Hoàn phí, Dừng học, Bảo lưu, Chuyển lớp); loại khác trả null.
-- Ai gọi: chỉ hàm tạo thông báo (security definer). Mỗi lần đọc một dòng theo khoá chính của bảng phiếu.
create or replace function app.notification_enrollment_of(p_ref_kind text, p_ref_id uuid)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select case p_ref_kind
           when 'HOAN_PHI' then (select f.enrollment_id from app.refund_request f where f.id = p_ref_id)
           when 'DUNG_HOC' then (select d.enrollment_id from app.enrollment_stop d where d.id = p_ref_id)
           when 'BAO_LUU' then (select h.enrollment_id from app.enrollment_hold h where h.id = p_ref_id)
           when 'CHUYEN_LOP' then (select t.enrollment_id from app.class_transfer t where t.id = p_ref_id)
         end
$$;
revoke execute on function app.notification_enrollment_of(text, uuid) from public, anon, authenticated;

-- L1, L2 ở CHO_DUYET (tự sinh theo «Việc chờ tôi duyệt»).
select pg_temp.patch_fn('app.notification_generate_mine()'::regprocedure,
  $o$  v_keys text[] := '{}';
$o$,
  $n$  v_keys text[] := '{}';
  v_enr uuid; /* 1114: ghi danh của phiếu theo ghi danh */
$n$);
select pg_temp.patch_fn('app.notification_generate_mine()'::regprocedure,
  $o$      v_keys := v_keys || (i.ref_id::text || ':' || i.kind || ':' || i.level_no);
$o$,
  $n$      /* 1114 (L1, L2): phiếu theo ghi danh gắn ghi danh, khoá giữ id phiếu. */
      v_enr := app.notification_enrollment_of(i.kind, i.ref_id);
      v_keys := v_keys || (coalesce(v_enr, i.ref_id)::text || ':' || i.kind || ':' || i.level_no
                           || case when v_enr is not null then ':' || i.ref_id::text else '' end);
$n$);
select pg_temp.patch_fn('app.notification_generate_mine()'::regprocedure,
  $o$        case i.kind when 'DON_HANG' then 'SALES_ORDER' when 'PHIEU_THU' then 'RECEIPT' when 'LOP' then 'CLASS' end,
        i.ref_id, null, i.kind || ':' || i.level_no, null, i.kind);
$o$,
  $n$        case when v_enr is not null then 'ENROLLMENT'
             else case i.kind when 'DON_HANG' then 'SALES_ORDER' when 'PHIEU_THU' then 'RECEIPT' when 'LOP' then 'CLASS' end end,
        coalesce(v_enr, i.ref_id), null,
        i.kind || ':' || i.level_no || case when v_enr is not null then ':' || i.ref_id::text else '' end, null, i.kind);
$n$);

-- L1, L2 ở KET_QUA_DUYET (trigger bảng phiếu).
select pg_temp.patch_fn('app.tg_approval_result_notify()'::regprocedure,
  $o$  v_result text;
begin
$o$,
  $n$  v_result text;
  v_enr uuid; /* 1114: ghi danh của phiếu theo ghi danh */
begin
$n$);
select pg_temp.patch_fn('app.tg_approval_result_notify()'::regprocedure,
  $o$  if not (old.status_code = any (v_wait)) or new.status_code = any (v_wait) then
$o$,
  $n$  /* 1114 (L1): phiếu theo ghi danh mở hồ sơ ghi danh. */
  if v_ref in ('HOAN_PHI', 'DUNG_HOC', 'BAO_LUU', 'CHUYEN_LOP') then
    v_enr := (to_jsonb(new) ->> 'enrollment_id')::uuid;
    v_etype := 'ENROLLMENT';
  end if;
  if not (old.status_code = any (v_wait)) or new.status_code = any (v_wait) then
$n$);
select pg_temp.patch_fn('app.tg_approval_result_notify()'::regprocedure,
  $o$                     v_etype, new.id, auth.uid(),
$o$,
  $n$                     v_etype, coalesce(v_enr, new.id), auth.uid(),
$n$);
select pg_temp.patch_fn('app.tg_approval_result_notify()'::regprocedure,
  $o$                     new.status_code || ':' || extract(epoch from now())::text, null, v_ref);
$o$,
  $n$                     new.status_code || case when v_enr is not null then ':' || new.id::text else '' end
                       || ':' || extract(epoch from now())::text, null, v_ref); /* 1114 (L2): khoá giữ id phiếu */
$n$);

-- L3: không có quyền xem ghi danh thì chỉ có tiêu đề.
select pg_temp.patch_fn('app.notification_poll(timestamptz)'::regprocedure,
  $o$  v_n integer;
begin
$o$,
  $n$  v_n integer;
  v_see_enr boolean := coalesce(app.has_permission('ENROLLMENT', 'XEM'), false); /* 1114 (L3) */
begin
$n$);
select pg_temp.patch_fn('app.notification_poll(timestamptz)'::regprocedure,
  $o$             'id', x.id, 'kind', x.kind, 'title', x.title, 'entity_type', x.entity_type, 'entity_id', x.entity_id, 'ref_kind', x.ref_kind,
$o$,
  $n$             'id', x.id, 'kind', x.kind, 'title', x.title,
             'entity_type', case when x.entity_type = 'ENROLLMENT' and not v_see_enr then null else x.entity_type end,
             'entity_id', case when x.entity_type = 'ENROLLMENT' and not v_see_enr then null else x.entity_id end, 'ref_kind', x.ref_kind,
$n$);
select pg_temp.patch_fn('app.list_my_notifications(boolean,text[],date,date,integer,integer)'::regprocedure,
  $o$  v_rows jsonb;
begin
$o$,
  $n$  v_rows jsonb;
  v_see_enr boolean := coalesce(app.has_permission('ENROLLMENT', 'XEM'), false); /* 1114 (L3) */
begin
$n$);
select pg_temp.patch_fn('app.list_my_notifications(boolean,text[],date,date,integer,integer)'::regprocedure,
  $o$           'id', x.id, 'kind', x.kind, 'kind_name', ci.name, 'title', x.title, 'entity_type', x.entity_type, 'entity_id', x.entity_id,
$o$,
  $n$           'id', x.id, 'kind', x.kind, 'kind_name', ci.name, 'title', x.title,
           'entity_type', case when x.entity_type = 'ENROLLMENT' and not v_see_enr then null else x.entity_type end,
           'entity_id', case when x.entity_type = 'ENROLLMENT' and not v_see_enr then null else x.entity_id end,
$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);
select set_config('hmt.migration', '', false);
