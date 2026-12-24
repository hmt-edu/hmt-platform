-- Mig 1085 (Chat 10:22 24/12): dọn cơ sở giữ hồ sơ học sinh còn ghi danh ở cơ sở ngoài danh sách, và phụ huynh của em đó. Dữ liệu giả.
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
create function pg_temp.br(p_code text) returns uuid language sql stable as $$ select id from app.branch where code = p_code $$;

delete from app.deployment_env;
insert into app.deployment_env (env_code) values ('STAGING');
insert into app.branch (code, name) select 'CS9', 'Cơ sở thử 1085' where not exists (select from app.branch where code = 'CS9');

-- Nền giả ở CS4:
--   PH-A, em A (CS4): có ghi danh ở CS4 VÀ ghi danh ở CS2 (em có mã ở hai cơ sở) → giữ em A, giữ PH-A.
--   PH-A còn em A2 (CS4) chỉ học ở CS4 → em A2 bị xoá, PH-A vẫn giữ vì em A.
--   PH-B, em B (CS4): chỉ ghi danh ở CS4 → xoá cả hai.
--   PH-C (CS4) không có em CS4, nhưng có ghi danh ở CS1 trỏ thẳng tới PH-C (em C ở CS1) → giữ PH-C.
insert into app.parent (code, full_name, phone, branch_id)
values ('PH-T1085-A', 'Phụ huynh giả A', '0900108501', pg_temp.br('CS4')),
       ('PH-T1085-B', 'Phụ huynh giả B', '0900108502', pg_temp.br('CS4')),
       ('PH-T1085-C', 'Phụ huynh giả C', '0900108503', pg_temp.br('CS4'));
insert into app.student (code, parent_id, full_name, birth_year, branch_id)
values ('HS-T1085-A', (select id from app.parent where code = 'PH-T1085-A'), 'Em giả A', 2012, pg_temp.br('CS4')),
       ('HS-T1085-A2', (select id from app.parent where code = 'PH-T1085-A'), 'Em giả A2', 2014, pg_temp.br('CS4')),
       ('HS-T1085-B', (select id from app.parent where code = 'PH-T1085-B'), 'Em giả B', 2013, pg_temp.br('CS4')),
       ('HS-T1085-C', (select id from app.parent where code = 'PH-T1085-C'), 'Em giả C', 2011, pg_temp.br('CS1'));
insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
select x.ma, s.id, s.parent_id, pg_temp.br(x.cs), 'TOAN'
  from (values ('GD-T1085-A4', 'HS-T1085-A', 'CS4'), ('GD-T1085-A2', 'HS-T1085-A', 'CS2'),
               ('GD-T1085-A24', 'HS-T1085-A2', 'CS4'), ('GD-T1085-B4', 'HS-T1085-B', 'CS4'),
               ('GD-T1085-C1', 'HS-T1085-C', 'CS1')) x(ma, hs, cs)
  join app.student s on s.code = x.hs;

create temp table base as
  select (select count(*) from app.enrollment where branch_id = pg_temp.br('CS2')) as cs2_enr_n,
         (select count(*) from app.enrollment where branch_id = pg_temp.br('CS1')) as cs1_enr_n,
         (select count(*) from app.user_account) as users_n;

-- ================= Xem trước =================
create temp table pv (j jsonb);
insert into pv select app.purge_branches_preview('CS4', 'test-1085');
select diag('Xem trước CS4: ' || (select j ->> 'delete_check' from pv) || ' | vướng=' || coalesce((select (j -> 'blocker')::text from pv), '-'));
select is((select j ->> 'delete_check' from pv), 'OK', 'Em CS4 có ghi danh ở cơ sở khác: không còn vướng khoá ngoại');
select ok((select (j ->> 'kept_students')::int from pv) >= 1, 'Xem trước báo số học sinh giữ lại');
select ok((select (j ->> 'kept_parents')::int from pv) >= 2, 'Xem trước báo số phụ huynh giữ lại');
select is((select count(*)::int from app.student where code like 'HS-T1085-%'), 4, 'Xem trước không xoá gì');
select is((select (result ->> 'kept_students')::int from app.purge_log where requested_by = 'test-1085' and kind = 'XEM_TRUOC'),
          (select (j ->> 'kept_students')::int from pv), 'Biên bản xem trước ghi số học sinh giữ lại');

-- Bị chặn như cũ: CS9 vẫn cấm dọn; chưa xem trước đạt thì không chạy thật.
select is(pg_temp.err($$select app.purge_branches_preview('CS9', 'test')$$), 'HMT_DON_DU_LIEU_CO_SO_CAM', 'CS9 vẫn từ chối xem trước');
select is(pg_temp.err(format($$select app.purge_branches_run('CS1', %L, 'test')$$, app.purge_confirm_code('CS1'))), 'HMT_DON_DU_LIEU_CHUA_XEM_TRUOC',
          'Chưa xem trước đúng danh sách: vẫn chặn chạy thật');

-- ================= Chạy thật =================
create temp table rn (j jsonb);
insert into rn select app.purge_branches_run('CS4', app.purge_confirm_code('CS4'), 'test-1085');
select is((select count(*)::int from app.student where code = 'HS-T1085-A'), 1, 'Giữ hồ sơ em còn ghi danh ở cơ sở khác');
select is((select count(*)::int from app.parent where code = 'PH-T1085-A'), 1, 'Giữ phụ huynh của em đó');
select is((select count(*)::int from app.parent where code = 'PH-T1085-C'), 1, 'Giữ phụ huynh mà ghi danh ở cơ sở khác trỏ tới');
select is((select count(*)::int from app.student where code = 'HS-T1085-A2'), 0, 'Em anh chị em chỉ học ở cơ sở đang dọn: vẫn xoá');
select is((select count(*)::int from app.student where code = 'HS-T1085-B'), 0, 'Em chỉ học ở cơ sở đang dọn: xoá');
select is((select count(*)::int from app.parent where code = 'PH-T1085-B'), 0, 'Phụ huynh chỉ có em ở cơ sở đang dọn: xoá');
select is((select count(*)::int from app.enrollment where branch_id = pg_temp.br('CS4')), 0, 'Hết ghi danh của cơ sở đang dọn, kể cả ghi danh CS4 của em giữ lại');
select is((select count(*)::int from app.enrollment where branch_id = pg_temp.br('CS2')), (select cs2_enr_n::int from base), 'Ghi danh ở cơ sở ngoài danh sách còn nguyên');
select is((select count(*)::int from app.enrollment where branch_id = pg_temp.br('CS1')), (select cs1_enr_n::int from base), 'Ghi danh CS1 còn nguyên');
select is((select count(*)::int from app.student where branch_id = pg_temp.br('CS4')),
          (select (j ->> 'kept_students')::int from rn), 'Học sinh còn lại ở CS4 đúng bằng số giữ lại trong biên bản');
select is((select count(*)::int from app.user_account), (select users_n::int from base), 'Tài khoản còn nguyên');
select is((select count(*)::int from pg_trigger where tgrelid = 'app.student'::regclass and tgenabled = 'D'), 0, 'Trigger được bật lại sau khi dọn');

select * from finish();
rollback;
