-- Mig 962 (Chat giao 22/12 17:26, Q-141): «Dọn dữ liệu cơ sở» nhận danh sách cơ sở trong một lượt. Dữ liệu giả.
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

delete from app.deployment_env;
insert into app.deployment_env (env_code) values ('STAGING');
insert into app.branch (code, name) select 'CS9', 'Cơ sở thử 962' where not exists (select from app.branch where code = 'CS9');

-- Dữ liệu giả trỏ chéo: PH ở CS4 có con ở CS5; PH ở CS5 có con ở CS4; PH ở CS1 (ngoài danh sách) không có con.
insert into app.parent (code, full_name, phone, branch_id)
values ('PH-T962-A', 'Phụ huynh giả A', '0900962001', (select id from app.branch where code = 'CS4')),
       ('PH-T962-B', 'Phụ huynh giả B', '0900962002', (select id from app.branch where code = 'CS5')),
       ('PH-T962-C', 'Phụ huynh giả C', '0900962003', (select id from app.branch where code = 'CS1'));
insert into app.student (code, parent_id, full_name, birth_year, branch_id)
select 'HS-T962-A', (select id from app.parent where code = 'PH-T962-A'), 'Em giả A', 2012, (select id from app.branch where code = 'CS5')
union all
select 'HS-T962-B', (select id from app.parent where code = 'PH-T962-B'), 'Em giả B', 2013, (select id from app.branch where code = 'CS4');

create temp table base as
  select (select count(*) from app.parent where branch_id = (select id from app.branch where code = 'CS1')) as cs1_parent_n,
         (select count(*) from app.user_account) as users_n;

-- ================= Đọc danh sách, chặn đầu vào =================
select is((select label from app.purge_branch_list(' CS5, CS4 ,CS4,')), 'CS4-CS5', 'Danh sách bỏ khoảng trắng, bỏ trùng, sắp theo mã');
select is(pg_temp.err($$select app.purge_branches_preview('', 'test')$$), 'HMT_DON_DU_LIEU_CO_SO_SAI', 'Danh sách rỗng: chặn');
select is(pg_temp.err($$select app.purge_branches_preview('CS4,KHONG_CO', 'test')$$), 'HMT_DON_DU_LIEU_CO_SO_SAI', 'Có mã cơ sở không tồn tại: chặn cả lượt');
select is(pg_temp.err($$select app.purge_branches_preview('CS4,CS9', 'test')$$), 'HMT_DON_DU_LIEU_CO_SO_CAM', 'CS9 nằm trong danh sách: từ chối xem trước');
select is(pg_temp.err($$select app.purge_branches_run('CS9', 'DON-CS9-x', 'test')$$), 'HMT_DON_DU_LIEU_CO_SO_CAM', 'CS9: từ chối chạy thật');
select is(pg_temp.err($$select app.purge_branch_preview('CS9', 'test')$$), 'HMT_DON_DU_LIEU_CO_SO_CAM', 'Hàm một cơ sở cũ (mig 853) cũng từ chối CS9: xem trước');
select is(pg_temp.err($$select app.purge_branch_run('CS9', 'DON-CS9-x', 'test')$$), 'HMT_DON_DU_LIEU_CO_SO_CAM', 'Hàm một cơ sở cũ cũng từ chối CS9: chạy thật');
select is(pg_temp.err($$select app.purge_branches_preview('CS4,CS5', ' ')$$), 'HMT_THIEU_THONG_TIN', 'Thiếu người yêu cầu: chặn');
select is(has_function_privilege('authenticated', 'app.purge_branches_run(text, text, text)', 'execute'), false, 'Giao diện không gọi được hàm chạy thật nhiều cơ sở');
select is(has_function_privilege('anon', 'app.purge_branches_preview(text, text)', 'execute'), false, 'Khách không gọi được hàm xem trước nhiều cơ sở');

-- ================= Chặn bản chính =================
delete from app.deployment_env;
select is(pg_temp.err($$select app.purge_branches_preview('CS4,CS5', 'test')$$), 'HMT_DON_DU_LIEU_CHI_STAGING', 'Không phải staging: chặn xem trước');
select is(pg_temp.err($$select app.purge_branches_run('CS4,CS5', 'x', 'test')$$), 'HMT_DON_DU_LIEU_CHI_STAGING', 'Không phải staging: chặn chạy thật');
insert into app.deployment_env (env_code) values ('STAGING');

-- ================= Dọn từng cơ sở thì vướng trỏ chéo; dọn cả danh sách thì chỉ vướng cơ sở ngoài danh sách =================
create temp table p1 (j jsonb);
insert into p1 select app.purge_branch_preview('CS4', 'test-962-mot');
select isnt((select j ->> 'delete_check' from p1), 'OK', 'Một cơ sở (CS4): vướng con ở CS5 trỏ về phụ huynh CS4');

-- Dòng của cơ sở NGOÀI danh sách trỏ vào: em C ở CS1 có phụ huynh B ở CS5.
insert into app.student (code, parent_id, full_name, birth_year, branch_id)
select 'HS-T962-C', (select id from app.parent where code = 'PH-T962-B'), 'Em giả C', 2014, (select id from app.branch where code = 'CS1');
create temp table p3 (j jsonb);
insert into p3 select app.purge_branches_preview('CS4,CS5', 'test-962-ngoai');
select isnt((select j ->> 'delete_check' from p3), 'OK', 'Dòng của cơ sở ngoài danh sách (CS1) trỏ vào: vẫn chặn');
select is((select j -> 'blocker' ->> 'child_table' from p3), 'app.student', 'Báo đúng bảng vướng');
select is((select (j -> 'blocker' ->> 'rows_outside_scope')::int from p3) >= 1, true, 'Báo số dòng ngoài danh sách');
select is(pg_temp.err(format($$select app.purge_branches_run('CS4,CS5', %L, 'test')$$, app.purge_confirm_code('CS4-CS5'))), 'HMT_DON_DU_LIEU_CHUA_XEM_TRUOC',
          'Xem trước không đạt: không cho chạy thật');
alter table app.student disable trigger user;
delete from app.student where code = 'HS-T962-C';
alter table app.student enable trigger user;

create temp table p4 (j jsonb);
insert into p4 select app.purge_branches_preview('CS4,CS5', 'test-962');
select diag('Xem trước CS4,CS5: ' || (select j ->> 'delete_check' from p4) || ' | vướng=' || coalesce((select (j -> 'blocker')::text from p4), '-'));
select is((select j ->> 'delete_check' from p4), 'OK', 'CS4+CS5 một lượt: dòng trỏ chéo giữa hai cơ sở không còn vướng');
select is((select j ->> 'confirm_code' from p4), app.purge_confirm_code('CS4-CS5'), 'Mã xác nhận chứa cả danh sách');
select is((select branch_ids from app.purge_log where requested_by = 'test-962'),
          array[(select id from app.branch where code = 'CS4'), (select id from app.branch where code = 'CS5')], 'Biên bản ghi mảng cơ sở');
select is((select branch_id from app.purge_log where requested_by = 'test-962'), null, 'Lượt nhiều cơ sở: branch_id để trống');
select is((select count(*)::int from app.parent where code like 'PH-T962-%'), 3, 'Xem trước không xoá gì');

-- Mã xác nhận của danh sách khác (một cơ sở) không dùng được cho danh sách này, và ngược lại.
select is(pg_temp.err(format($$select app.purge_branches_run('CS4,CS5', %L, 'test')$$, app.purge_confirm_code('CS4'))), 'HMT_DON_DU_LIEU_MA_XAC_NHAN', 'Mã của danh sách khác: chặn');
select is(pg_temp.err(format($$select app.purge_branches_run('CS4', %L, 'test')$$, app.purge_confirm_code('CS4'))), 'HMT_DON_DU_LIEU_CHUA_XEM_TRUOC',
          'Xem trước của danh sách CS4,CS5 không thay cho xem trước của riêng CS4');

-- ================= Chạy thật =================
create temp table rn (j jsonb);
insert into rn select app.purge_branches_run('CS5,CS4', app.purge_confirm_code('CS4-CS5'), 'test-962');
select is((select count(*)::int from app.parent where branch_id in (select id from app.branch where code in ('CS4', 'CS5'))), 0, 'Hết phụ huynh CS4, CS5');
select is((select count(*)::int from app.student where branch_id in (select id from app.branch where code in ('CS4', 'CS5'))), 0, 'Hết học sinh CS4, CS5');
select is((select count(*)::int from app.parent where branch_id = (select id from app.branch where code = 'CS1')), (select cs1_parent_n::int from base), 'Cơ sở ngoài danh sách còn nguyên');
select is((select count(*)::int from app.user_account), (select users_n::int from base), 'Tài khoản còn nguyên');
select is((select count(*)::int from app.purge_log where kind = 'CHAY_THAT' and requested_by = 'test-962' and ok), 1, 'Có biên bản chạy thật');
select is((select (j ->> 'total_rows')::bigint from rn), (select total_rows from app.purge_log where kind = 'CHAY_THAT' and requested_by = 'test-962'), 'Biên bản ghi đúng tổng');
select is((select count(*)::int from pg_trigger where tgrelid = 'app.student'::regclass and tgenabled = 'D'), 0, 'Trigger được bật lại sau khi dọn');
select is((select count(*)::int from app.purge_protected_branch where branch_code = 'CS9'), 1, 'CS9 nằm trong danh sách cấm dọn');

-- ================= Hàm một cơ sở cũ vẫn chạy (gọi bản danh sách) =================
select is(app.purge_pred('app.parent'::regclass, (select id from app.branch where code = 'CS1')),
          app.purge_pred_set('app.parent'::regclass, array[(select id from app.branch where code = 'CS1')]), 'purge_pred một cơ sở = bản danh sách một phần tử');

select * from finish();
rollback;
