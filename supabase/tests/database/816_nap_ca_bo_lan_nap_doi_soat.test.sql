-- Code C (migration 816, KHO 3.6a + 3.6b): lần nạp cả bộ (thứ tự tab, lô, tiếp tục lần dở, báo cáo chung) và đối soát tab DOI_SOAT. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();
-- Mig 1115 (C3): người dùng không còn đọc thẳng student_test.legacy_ref, search_text. Bài này soát dữ liệu bằng hai cột đó nên cấp lại
-- trong giao dịch của bài (rollback là mất). Quyền thật kiểm ở bài 1115.
grant select (legacy_ref, search_text) on app.student_test to authenticated;

create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;
create function pg_temp.line(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('cskh1');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap816.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap816.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'CSKH' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);

set local role authenticated;

-- ================= Quyền =================
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(pg_temp.err($$select app.import_run_open('bo.xlsx', '{"PHU_HUYNH":1}')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: chỉ Admin mở lần nạp cả bộ');
select is(pg_temp.err($$select app.import_reconcile('[]'::jsonb)$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: chỉ Admin đối soát');
select is((select count(*)::int from app.import_run), 0, 'Người không phải Admin không đọc được bảng lần nạp (RLS)');

select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- ================= Mở, tiếp tục lần dở =================
create temp table run (id uuid);
grant all on run to public;
insert into run select (app.import_run_open('bo-816.xlsx', '{"PHU_HUYNH":3,"HOC_SINH":2}') ->> 'id')::uuid;
select is((select app.import_run_open('bo-816.xlsx', '{"PHU_HUYNH":3,"HOC_SINH":2}') ->> 'id')::uuid, (select id from run),
          'Mở lại cùng file, cùng số dòng: tiếp tục lần dở (không tạo lần mới)');
select is((select app.import_run_open('bo-816.xlsx', '{"PHU_HUYNH":3,"HOC_SINH":2}') ->> 'resumed'), 'true', 'Kết quả báo đang tiếp tục');
select is(pg_temp.err($$select app.import_run_open('bo.xlsx', '{"BUOI_HOC":1}')$$), 'HMT_NAP_LOAI_SAI', 'Chặn: loại không nạp trong cả bộ');
select is(pg_temp.err($$select app.import_run_open('bo.xlsx', '{"PHU_HUYNH":-1}')$$), 'HMT_NAP_SO_SAI', 'Chặn: số dòng âm');

-- ================= Thứ tự, lô =================
select is(pg_temp.err($$select app.import_run_batch((select id from pg_temp.run), 'HOC_SINH', 0,
  '[{"row":2,"ma_cu":"HS816-1","ho_ten":"Em Giả Một","ngay_sinh":"2016-05-10","sdt_ph":"0900816001","khoi":"4","co_so":"CS1"}]')$$),
  'HMT_NAP_SAI_THU_TU', 'Chặn: Học sinh trước khi nạp xong Phụ huynh (thứ tự cố định)');
select is((select app.import_run_batch((select id from run), 'PHU_HUYNH', 0, '[
  {"row":2,"ma_cu":"PH816-1","ho_ten":"Phụ huynh giả một","sdt":"0900816001","co_so":"CS1"},
  {"row":3,"ma_cu":"PH816-2","ho_ten":"Phụ huynh giả hai","sdt":"0900816002","co_so":"CS1"}]') -> 'progress' ->> 'done'), '2',
  'Lô đầu Phụ huynh: tiến độ 2 dòng (Người dùng, Lớp 0 dòng coi như xong)');
select is(pg_temp.err($$select app.import_run_batch((select id from pg_temp.run), 'PHU_HUYNH', 0,
  '[{"row":2,"ma_cu":"PH816-1","ho_ten":"Phụ huynh giả một","sdt":"0900816001","co_so":"CS1"}]')$$),
  'HMT_NAP_LO_SAI', 'Chặn: lô nạp lại đoạn đã xong (tiếp tục lần dở không nạp trùng)');
select is(pg_temp.err($$select app.import_run_batch((select id from pg_temp.run), 'PHU_HUYNH', 2, '[
  {"row":4,"ma_cu":"PH816-3","ho_ten":"Phụ huynh giả ba","sdt":"0900816003","co_so":"CS1"},
  {"row":5,"ma_cu":"PH816-4","ho_ten":"Phụ huynh giả bốn","sdt":"0900816004","co_so":"CS1"}]')$$),
  'HMT_NAP_LO_SAI', 'Chặn: lô vượt số dòng của tab');
select is((select app.import_run_batch((select id from run), 'PHU_HUYNH', 2,
  '[{"row":4,"ma_cu":"PH816-3","ho_ten":"Phụ huynh giả ba","sdt":"12","co_so":"CS1"}]') -> 'progress'),
  '{"done": 3, "errors": 1, "deferred": 0, "imported": 2, "duplicates": 0}'::jsonb, 'Lô thứ hai cộng dồn tiến độ: 3 dòng, 2 nạp, 1 lỗi');
select is((select count(*)::int from app.import_log where run_id = (select id from run)), 2, 'Nhật ký mỗi lô gắn lần nạp');
select is(pg_temp.err($$select app.import_run_finish((select id from pg_temp.run))$$), 'HMT_NAP_CHUA_XONG', 'Chặn: đóng khi còn tab chưa nạp hết');
select is((select app.import_run_batch((select id from run), 'HOC_SINH', 0, '[
  {"row":2,"ma_cu":"HS816-1","ho_ten":"Em Giả Một","ngay_sinh":"2016-05-10","sdt_ph":"0900816001","khoi":"4","co_so":"CS1"},
  {"row":3,"ma_cu":"HS816-2","ho_ten":"Em Giả Hai","ngay_sinh":"2016-05-10","sdt_ph":"0900816999","khoi":"4","co_so":"CS1"}]') -> 'progress' ->> 'deferred'),
  '1', 'Học sinh thiếu phụ huynh: Hoãn, cộng vào tiến độ');
select is(pg_temp.err($$select app.import_run_batch((select id from pg_temp.run), 'NGUOI_DUNG', 0, '[{"row":2}]')$$), 'HMT_NAP_LOAI_SAI',
          'Chặn: Người dùng không nạp theo lô ở hàm này (đi qua bước tạo tài khoản)');

-- ================= Báo cáo chung, danh sách sai =================
select is((select r -> 'tabs' -> 2 ->> 'kind' || '/' || (r -> 'tabs' -> 2 ->> 'imported') || '/' || (r -> 'tabs' -> 2 ->> 'errors')
             from app.import_run_report((select id from run)) r), 'PHU_HUYNH/2/1', 'Báo cáo chung theo thứ tự tab, đủ số Hợp lệ, Lỗi');
select is((select jsonb_array_length(app.import_run_report((select id from run)) -> 'tabs')), 8, 'Báo cáo có đủ 8 tab của thứ tự cố định');
select is((select app.import_run_problems((select id from run)) ->> 'total'), '2', 'Danh sách sai: 1 Lỗi Phụ huynh, 1 Hoãn Học sinh');
select is((select string_agg((r ->> 'kind') || ':' || (r ->> 'status'), ',') from jsonb_array_elements(app.import_run_problems((select id from run)) -> 'rows') r),
          'PHU_HUYNH:LOI,HOC_SINH:HOAN', 'Danh sách sai xếp theo thứ tự tab');
select is((select jsonb_array_length(app.import_run_problems((select id from run), 1) -> 'rows')), 1, 'Danh sách sai phân trang ở máy chủ');
select ok((select app.import_runs_open()::text like '%' || (select id from run)::text || '%'), 'Lần nạp dở hiện ở danh sách tiếp tục');
select is((select app.import_run_finish((select id from run)) ->> 'status'), 'XONG', 'Nạp hết mọi tab thì đóng được');
select ok((select app.import_runs_open()::text not like '%' || (select id from run)::text || '%'), 'Lần đã xong không còn ở danh sách tiếp tục');
select is(pg_temp.err($$select app.import_run_batch((select id from pg_temp.run), 'HOC_SINH', 2, '[{"row":4}]')$$), 'HMT_NAP_LAN_NAP_DONG',
          'Chặn: nạp vào lần đã xong');

-- Nạp từng loại (không qua lần nạp) thì nhật ký không gắn lần nạp.
select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH816-9","ho_ten":"Phụ huynh giả chín","sdt":"0900816009","co_so":"CS1"}]'::jsonb, true, 'le.csv');
select is((select run_id from app.import_log where file_name = 'le.csv' order by created_at desc limit 1), null::uuid, 'Nạp từng loại: nhật ký không gắn lần nạp');

-- ================= Người dùng: ghi tiến độ sau Edge =================
create temp table run2 (id uuid);
grant all on run2 to public;
insert into run2 select (app.import_run_open('nd-816.xlsx', '{"NGUOI_DUNG":2,"PHU_HUYNH":1}') ->> 'id')::uuid;
select is((select app.import_run_mark((select id from run2), 'NGUOI_DUNG', 0, 2, '{"imported":2}') ->> 'done'), '2', 'Tab Người dùng ghi tiến độ sau bước tạo tài khoản');
select is(pg_temp.err($$select app.import_run_mark((select id from pg_temp.run2), 'PHU_HUYNH', 0, 1, '{}')$$), 'HMT_NAP_LOAI_SAI',
          'Chặn: loại khác Người dùng không ghi tiến độ tay');

-- ================= Đối soát DOI_SOAT =================
create temp table rep (j jsonb);
grant all on rep to public;
insert into rep select app.import_reconciliation_report('CS1');
create temp table rc (j jsonb);
grant all on rc to public;
insert into rc select app.import_reconcile(jsonb_build_array(
  jsonb_build_object('co_so', 'CS1', 'chi_so', 'so_phu_huynh', 'gia_tri', (select j ->> 'parents' from rep), 'don_vi', 'ban_ghi'),
  jsonb_build_object('co_so', 'cs1', 'chi_so', 'so_hoc_sinh', 'gia_tri', ((select (j ->> 'students')::int from rep) + 1)::text, 'don_vi', 'ban_ghi'),
  jsonb_build_object('co_so', 'CS1', 'chi_so', 'tong_gio_con_lai', 'gia_tri', replace(((select (j ->> 'hours_left')::numeric from rep) + 0.005)::text, '.', ','), 'don_vi', 'gio'),
  jsonb_build_object('co_so', 'CS1', 'chi_so', 'tong_gio_con_lai', 'gia_tri', '1', 'don_vi', 'dong'),
  jsonb_build_object('co_so', 'CS99', 'chi_so', 'so_lop', 'gia_tri', '1', 'don_vi', 'ban_ghi'),
  jsonb_build_object('co_so', 'CS1', 'chi_so', 'chi_so_la', 'gia_tri', '1', 'don_vi', 'ban_ghi'),
  jsonb_build_object('co_so', 'CS1', 'chi_so', 'so_co_hoi_L3', 'gia_tri', coalesce((select j -> 'opportunities_by_stage' ->> 'L3' from rep), '0'), 'don_vi', 'ban_ghi'),
  jsonb_build_object('co_so', 'CS1', 'chi_so', 'so_phieu_test', 'gia_tri',
    (select count(*)::text from app.student_test where legacy_ref is not null and branch_id = (select id from app.branch where code = 'CS1')), 'don_vi', 'ban_ghi')),
  (select id from run));
select is((select (j ->> 'matched') || '/' || (j ->> 'mismatched') || '/' || (j ->> 'invalid') from rc), '4/1/3',
          'Đối soát: 4 khớp, 1 lệch, 3 sai (đơn vị sai, cơ sở sai, chỉ số không có)');
select is((select r ->> 'diff' from rc, jsonb_array_elements(j -> 'rows') r where r ->> 'chi_so' = 'so_hoc_sinh'), '-1', 'Dòng lệch ghi số chênh (hệ thống trừ file)');
select is((select r ->> 'result' from rc, jsonb_array_elements(j -> 'rows') r where r ->> 'chi_so' = 'tong_gio_con_lai' and r ->> 'don_vi' = 'gio'), 'KHOP',
          'Giờ lệch dưới 0,01 (làm tròn) vẫn khớp; nhận dấu phẩy thập phân');
select is((select reconcile ->> 'mismatched' from app.import_run where id = (select id from run)), '1', 'Kết quả đối soát lưu vào lần nạp');

select * from finish();
rollback;
