-- Mig 852, 853 (Code D, thiết kế Chat duyệt 14/12): công cụ «Dọn dữ liệu một cơ sở» chỉ cho staging. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;

-- Dữ liệu giả: hai phụ huynh ở CS5 (một có ghi chú) và một ở cơ sở khác.
insert into app.parent (code, full_name, phone, branch_id)
values ('PH-T852-A', 'Phụ huynh giả A', '0900852001', (select id from app.branch where code = 'CS5')),
       ('PH-T852-B', 'Phụ huynh giả B', '0900852002', (select id from app.branch where code = 'CS5')),
       ('PH-T852-C', 'Phụ huynh giả C', '0900852003', (select id from app.branch where code = 'CS1'));
insert into app.note (entity_type, entity_id, body)
select t.entity_type, p.id, 'Ghi chú giả 852' from app.parent p, app.note_target t
 where p.code in ('PH-T852-A', 'PH-T852-C') and t.table_name = 'app.parent'::regclass;

create temp table base as
  select (select count(*) from app.catalog_item) as catalog_n, (select count(*) from app.user_account) as users_n,
         (select count(*) from app.setting_def) as settings_n, (select count(*) from app.audit_log) as audit_n,
         (select count(*) from app.parent where branch_id = (select id from app.branch where code = 'CS1')) as other_parent_n;

-- ================= Phân loại =================
select ok((select count(*) from app.purge_scope where action = 'XOA') > 60, 'Có danh sách bảng XOA'); -- allow-number: số bảng tối thiểu
select is((select action from app.purge_scope where table_name = 'app.user_account'::regclass), 'GIU', 'Tài khoản: giữ');
select is((select action from app.purge_scope where table_name = 'app.catalog_item'::regclass), 'GIU', 'Danh mục: giữ');
select is((select action from app.purge_scope where table_name = 'app.audit_log'::regclass), 'GIU', 'Nhật ký audit_log: giữ (chỉ thêm, không xoá)');
select is((select action from app.purge_scope where table_name = 'app.parent'::regclass), 'XOA', 'Phụ huynh: xoá theo cơ sở');
select is(app.purge_unclassified(), '[]'::jsonb, 'Sau mọi migration: không còn bảng có branch_id chưa phân loại (kể cả purge_log)');
select diag('Bảng có branch_id chưa phân loại: ' || coalesce((select string_agg(c.oid::regclass::text, ', ') from pg_class c
  where c.relnamespace = 'app'::regnamespace and c.relkind in ('r', 'p')
    and exists (select from pg_attribute a where a.attrelid = c.oid and a.attname = 'branch_id' and not a.attisdropped)
    and not exists (select from app.purge_scope s where s.table_name = c.oid::regclass)), '(không)'));

-- ================= Chặn bản chính =================
select pg_temp.err($$delete from app.deployment_env$$);
select is(pg_temp.err($$select app.purge_branch_preview('CS5', 'test')$$), 'HMT_DON_DU_LIEU_CHI_STAGING', 'Không có dòng môi trường (bản chính): chặn xem trước');
select is(pg_temp.err($$select app.purge_branch_run('CS5', 'x', 'test')$$), 'HMT_DON_DU_LIEU_CHI_STAGING', 'Không có dòng môi trường (bản chính): chặn chạy thật');
insert into app.deployment_env (env_code) values ('PROD');
select is(pg_temp.err($$select app.purge_branch_preview('CS5', 'test')$$), 'HMT_DON_DU_LIEU_CHI_STAGING', 'Môi trường PROD: chặn');
delete from app.deployment_env;
insert into app.deployment_env (env_code) values ('STAGING');

-- ================= Quyền gọi =================
select is(has_function_privilege('authenticated', 'app.purge_branch_run(text, text, text)', 'execute'), false, 'Giao diện (authenticated) không gọi được hàm chạy thật');
select is(has_function_privilege('anon', 'app.purge_branch_preview(text, text)', 'execute'), false, 'Khách không gọi được hàm xem trước');

-- ================= Chặn đầu vào =================
select is(pg_temp.err($$select app.purge_branch_preview('KHONG_CO', 'test')$$), 'HMT_DON_DU_LIEU_CO_SO_SAI', 'Cơ sở không có: chặn');
select is(pg_temp.err($$select app.purge_branch_run('CS5', 'sai', 'test')$$), 'HMT_DON_DU_LIEU_MA_XAC_NHAN', 'Sai mã xác nhận: chặn');
select is(pg_temp.err(format($$select app.purge_branch_run('CS5', %L, 'test')$$, app.purge_confirm_code('CS5'))), 'HMT_DON_DU_LIEU_CHUA_XEM_TRUOC', 'Chưa xem trước: chặn chạy thật');

-- ================= Xem trước: vướng khoá ngoại (con ở cơ sở khác trỏ về cha sẽ xoá) =================
insert into app.student (code, parent_id, full_name, birth_year, branch_id)
select 'HS-T852-X', p.id, 'Em giả vướng', 2012, (select id from app.branch where code = 'CS1') from app.parent p where p.code = 'PH-T852-A';
create temp table pv0 (j jsonb);
insert into pv0 select app.purge_branch_preview('CS5', 'test-852-vuong');
select isnt((select j ->> 'delete_check' from pv0), 'OK', 'Xem trước: cha của cơ sở này còn được cơ sở khác tham chiếu thì chạy thử không đạt');
select is((select j -> 'blocker' ->> 'child_table' from pv0), 'app.student', 'Xem trước nêu bảng con vướng');
select is((select (j -> 'blocker' ->> 'rows_outside_scope')::int from pv0), 1, 'Xem trước nêu số dòng vướng ngoài phạm vi');
select is((select ok from app.purge_log where requested_by = 'test-852-vuong'), false, 'Biên bản xem trước không đạt');
select is(pg_temp.err(format($$select app.purge_branch_run('CS5', %L, 'test')$$, app.purge_confirm_code('CS5'))), 'HMT_DON_DU_LIEU_CHUA_XEM_TRUOC', 'Xem trước không đạt: không cho chạy thật');
alter table app.student disable trigger user;
delete from app.student where code = 'HS-T852-X';
alter table app.student enable trigger user;

-- ================= Xem trước =================
create temp table pv (j jsonb);
insert into pv select app.purge_branch_preview('CS5', 'test-852');
select diag('Xem trước: kiểm=' || (select j ->> 'delete_check' from pv) || ' | chưa phân loại=' || (select (j -> 'unclassified')::text from pv) || ' | vướng=' || coalesce((select (j -> 'blocker')::text from pv), '-'));
select is((select j ->> 'delete_check' from pv), 'OK', 'Xem trước: chạy thử xoá đạt (không vướng khoá ngoại)');
select is((select j ->> 'confirm_code' from pv), app.purge_confirm_code('CS5'), 'Xem trước trả mã xác nhận');
select is((select (e ->> 'rows')::int from pv, jsonb_array_elements(pv.j -> 'tables') e where e ->> 'table' = 'app.parent'), (select count(*)::int from app.parent where branch_id = (select id from app.branch where code = 'CS5')), 'Xem trước đếm đúng phụ huynh CS5');
select ok((select (e ->> 'rows')::int from pv, jsonb_array_elements(pv.j -> 'tables') e where e ->> 'table' = 'app.note') >= 1, 'Xem trước đếm ghi chú gắn phụ huynh CS5');
select is((select count(*)::int from app.parent where code like 'PH-T852-%'), 3, 'Xem trước không xoá gì');
select is((select count(*)::int from app.purge_log where kind = 'XEM_TRUOC' and requested_by = 'test-852'), 1, 'Có biên bản xem trước');

-- ================= Chạy thật =================
select is(pg_temp.err(format($$select app.purge_branch_run('CS5', %L, '  ')$$, app.purge_confirm_code('CS5'))), 'HMT_THIEU_THONG_TIN', 'Thiếu người yêu cầu: chặn');
create temp table rn (j jsonb);
insert into rn select app.purge_branch_run('CS5', app.purge_confirm_code('CS5'), 'test-852');
select is((select count(*)::int from app.parent where branch_id = (select id from app.branch where code = 'CS5')), 0, 'Chạy thật: hết phụ huynh CS5');
select is((select count(*)::int from app.note where body = 'Ghi chú giả 852' and entity_id in (select id from app.parent where code = 'PH-T852-A')), 0, 'Ghi chú của phụ huynh CS5 bị xoá');
select is((select count(*)::int from app.parent where branch_id = (select id from app.branch where code = 'CS1')), (select other_parent_n::int from base), 'Dữ liệu cơ sở khác còn nguyên');
select is((select count(*)::int from app.note where body = 'Ghi chú giả 852'), 1, 'Ghi chú của cơ sở khác còn nguyên');
select is((select count(*)::int from app.catalog_item), (select catalog_n::int from base), 'Danh mục còn nguyên');
select is((select count(*)::int from app.user_account), (select users_n::int from base), 'Tài khoản còn nguyên');
select is((select count(*)::int from app.setting_def), (select settings_n::int from base), 'Tham số còn nguyên');
select ok((select count(*) from app.audit_log) >= (select audit_n from base), 'audit_log không bị xoá');
select is((select count(*)::int from app.purge_log where kind = 'CHAY_THAT' and requested_by = 'test-852' and ok), 1, 'Có biên bản chạy thật');
select is((select (j ->> 'total_rows')::bigint from rn), (select total_rows from app.purge_log where kind = 'CHAY_THAT' and requested_by = 'test-852'), 'Biên bản ghi đúng tổng số dòng');
select is(pg_temp.err($$update app.purge_log set ok = false$$), 'HMT_NHAT_KY_CHI_THEM', 'Biên bản không sửa được');
select is(pg_temp.err($$delete from app.purge_log$$), 'HMT_KHONG_XOA', 'Biên bản không xoá được');
select is((select count(*)::int from pg_trigger where tgrelid = 'app.parent'::regclass and tgenabled = 'D'), 0, 'Trigger của bảng nghiệp vụ được bật lại sau khi dọn');
select is(pg_temp.err(format($$select app.purge_branch_run('CS5', %L, 'test')$$, app.purge_confirm_code('CS5'))), null, 'Xem trước còn hiệu lực trong 30 phút: chạy lần hai không lỗi (không còn gì để xoá)');

-- ================= Bảng mới chưa phân loại =================
create temp table pv2 (j jsonb);
insert into pv2 select app.purge_branch_preview('CS5', 'test-852-moi');
select is((select ok from app.purge_log where requested_by = 'test-852-moi'), true, 'Trước khi thêm bảng mới: xem trước đạt');
create table app.t852_moi (id uuid primary key default gen_random_uuid(), branch_id uuid);
select is((select jsonb_array_length(app.purge_unclassified())), 1, 'Bảng mới có branch_id chưa phân loại được liệt kê');
select is(pg_temp.err(format($$select app.purge_branch_run('CS5', %L, 'test')$$, app.purge_confirm_code('CS5'))), 'HMT_DON_DU_LIEU_CHUA_PHAN_LOAI', 'Bảng mới thêm giữa hai bước: chạy thật bị chặn');
create temp table pv3 (j jsonb);
insert into pv3 select app.purge_branch_preview('CS5', 'test-852-moi2');
select is((select ok from app.purge_log where requested_by = 'test-852-moi2'), false, 'Xem trước thấy bảng chưa phân loại thì không đạt');
select is(pg_temp.err(format($$select app.purge_branch_run('CS5', %L, 'test')$$, app.purge_confirm_code('CS5'))), 'HMT_DON_DU_LIEU_CHUA_XEM_TRUOC', 'Đạt rồi không đạt (cùng giao dịch): lần gần nhất không đạt thì chặn, không lấy nhầm lần đạt trước');

select * from finish();
rollback;
