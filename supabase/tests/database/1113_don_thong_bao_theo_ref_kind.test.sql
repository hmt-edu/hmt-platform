-- Mig 1113 (Chat 17:29 25/12): dọn cơ sở xoá cả thông báo không có entity_type, đi theo ref_kind (ticket, hoàn phí, dừng học, bảo lưu,
-- chuyển lớp, yêu cầu buổi, phiếu nghiệp vụ). Dữ liệu giả.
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
insert into app.branch (code, name) select 'CS9', 'Cơ sở thử 1113' where not exists (select from app.branch where code = 'CS9');

-- Người nhận thông báo giả (tài khoản không bị dọn).
insert into auth.users (id, aud, role, email)
values ('11111111-1113-4000-8000-000000000001', 'authenticated', 'authenticated', 'nhan@tb1113.hoamatoan.invalid');
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
values ('11111111-1113-4000-8000-000000000001', 'Giả 1113', 'nhan@tb1113.hoamatoan.invalid', pg_temp.br('CS1'), false);

-- Nền giả: một khiếu nại ở CS4 (cơ sở đang dọn), một khiếu nại ở CS1 (cơ sở khác).
insert into app.parent (id, code, full_name, phone, branch_id)
values ('11111111-1113-4000-8000-000000000011', 'PH-T1113-4', 'Phụ huynh giả CS4', '0900111304', pg_temp.br('CS4')),
       ('11111111-1113-4000-8000-000000000012', 'PH-T1113-1', 'Phụ huynh giả CS1', '0900111301', pg_temp.br('CS1'));
insert into app.ticket (id, code, ticket_type, branch_id, title, description, channel_code, category_code, priority_code, response_due_at,
                        resolve_due_at, parent_id)
values ('11111111-1113-4000-8000-000000000021', 'KN-T1113-4', 'KN', pg_temp.br('CS4'), 'Giả', 'Giả', 'DIEN_THOAI', 'KN_01_01', 'THUONG',
        now() + interval '1 hour', now() + interval '2 hours', '11111111-1113-4000-8000-000000000011'),
       ('11111111-1113-4000-8000-000000000022', 'KN-T1113-1', 'KN', pg_temp.br('CS1'), 'Giả', 'Giả', 'DIEN_THOAI', 'KN_01_01', 'THUONG',
        now() + interval '1 hour', now() + interval '2 hours', '11111111-1113-4000-8000-000000000012');

-- Thông báo giả (tiêu đề đánh dấu từng ca):
--   T4: ref_kind TICKET, không entity_type, trỏ khiếu nại CS4 → xoá (luật D1).
--   T1: ref_kind TICKET, trỏ khiếu nại CS1 → giữ (luật D1, cơ sở khác).
--   LA: ref_kind lạ, trỏ khiếu nại CS4 → giữ (luật D3).
--   PH: entity_type PARENT, trỏ phụ huynh CS4 → xoá như cũ (luật D2).
insert into app.notification (user_id, kind, title, entity_type, entity_id, ref_kind)
values ('11111111-1113-4000-8000-000000000001', 'TICKET_MOI', 'T1113-T4', null, '11111111-1113-4000-8000-000000000021', 'TICKET'),
       ('11111111-1113-4000-8000-000000000001', 'TICKET_MOI', 'T1113-T1', null, '11111111-1113-4000-8000-000000000022', 'TICKET'),
       ('11111111-1113-4000-8000-000000000001', 'TICKET_MOI', 'T1113-LA', null, '11111111-1113-4000-8000-000000000021', 'KHONG_CO_1113'),
       ('11111111-1113-4000-8000-000000000001', 'TICKET_MOI', 'T1113-PH', 'PARENT', '11111111-1113-4000-8000-000000000011', null);
create function pg_temp.n(p_title text) returns integer language sql stable as $$ select count(*)::int from app.notification where title = p_title $$;

-- ================= Điều kiện dọn =================
select ok(app.purge_pred_set('app.notification'::regclass, array[pg_temp.br('CS4')]) like '%ref_kind = ''TICKET''%',
          'Điều kiện dọn thông báo có nhánh theo ref_kind (luật D1)');
select ok(app.purge_pred_set('app.notification'::regclass, array[pg_temp.br('CS4')]) like '%ref_kind = ''PHIEU_NGHIEP_VU''%',
          'Điều kiện dọn thông báo có đủ loại phiếu (phiếu nghiệp vụ)');
select ok(app.purge_pred_set('app.notification'::regclass, array[pg_temp.br('CS4')]) like '%note_id in (select id from app.note%',
          'Điều kiện dọn thông báo vẫn giữ nhánh theo ghi chú (luật D2)');

-- ================= Xem trước =================
create temp table pv (j jsonb);
insert into pv select app.purge_branches_preview('CS4', 'test-1113');
select is((select j ->> 'delete_check' from pv), 'OK', 'Xem trước CS4 có thông báo theo ref_kind: chạy thử xoá đạt');
select is(pg_temp.n('T1113-T4'), 1, 'Xem trước không xoá thông báo nào');
select is(pg_temp.err($$select app.purge_branches_preview('CS9', 'test')$$), 'HMT_DON_DU_LIEU_CO_SO_CAM', 'CS9 vẫn từ chối xem trước');

-- ================= Chạy thật =================
create temp table rn (j jsonb);
insert into rn select app.purge_branches_run('CS4', app.purge_confirm_code('CS4'), 'test-1113');
select is(pg_temp.n('T1113-T4'), 0, 'Thông báo ticket (không entity_type) của cơ sở đang dọn: bị xoá');
select is(pg_temp.n('T1113-T1'), 1, 'Thông báo ticket của cơ sở khác: giữ');
select is(pg_temp.n('T1113-LA'), 1, 'Thông báo ref_kind lạ: không xoá theo ref_kind (luật D3)');
select is(pg_temp.n('T1113-PH'), 0, 'Thông báo có entity_type của cơ sở đang dọn: vẫn xoá như cũ (luật D2)');
select is((select count(*)::int from app.ticket where code = 'KN-T1113-1'), 1, 'Khiếu nại cơ sở khác còn nguyên');

select * from finish();
rollback;
