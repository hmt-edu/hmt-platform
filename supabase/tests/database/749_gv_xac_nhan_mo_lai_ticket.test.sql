-- C-30-18 GV2-06 c (migration 749): giáo viên trả lời, xác nhận đã ổn, mở lại ticket ở cổng Giáo viên (khung GV2-06_chi_tiet_ticket). Phần dựng chép từ bài 740. Dữ liệu giả.
-- Luật: R-GV-25 (trao đổi với giáo viên), AS-02 (cặp chuyển trạng thái), AS-07 (dời hạn khi ra khỏi Chờ thông tin), AS-04 (khiếu nại không đóng ở đây).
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
create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('cskh5'), ('cskh1'), ('gv5'), ('gv5b'), ('qlcs5'), ('gvcs5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@as.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@as.hoamatoan.invalid',
       (select id from app.branch where code = case when u.key = 'cskh1' then 'CS1' else 'CS5' end), false from u;
insert into app.user_role (user_id, role_code)
select id, case when key = 'admin' then 'ADMIN' when key like 'cskh%' then 'CSKH' when key like 'gv%' then 'TEACHER' else 'BRANCH_MANAGER' end from u;
-- gvcs5: giáo viên kiêm CSKH (giữ vai nhân viên khác nên không bị ẩn).
insert into app.user_role (user_id, role_code) select id, 'CSKH' from u where key = 'gvcs5';
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHAS501', 'Phụ huynh giả ticket', '0900002001', (select id from app.branch where code = 'CS5'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  values ('HSAS501', (select id from app.parent where code = 'PHAS501'), 'Học sinh giả ticket', 2013, (select id from app.branch where code = 'CS5'))$$);
grant execute on all functions in schema pg_temp to public;

create function pg_temp.mk(p_type text, p_cat text, p_extra jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('ticket_type', p_type, 'branch_id', (select id from app.branch where code = 'CS5'), 'title', 'Tiêu đề giả', 'description', 'Mô tả giả',
    'channel_code', 'GOI_DIEN', 'category_code', p_cat, 'parent_id', (select id from app.parent where code = 'PHAS501')) || p_extra $$;
grant execute on function pg_temp.mk(text, text, jsonb) to public;

select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'AFTERSALE', id, true from app.branch where code in ('CS5', 'CS1')
  on conflict (module_code, branch_id) do update set enabled = true$$);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
create temp table t (k text primary key, id uuid);
grant all on t to public;
-- Ticket giáo viên gv5 tự tạo; CSKH ghi chú nội bộ và đổi trạng thái có kèm chữ.
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
insert into t select 'gv', (app.create_ticket(jsonb_build_object('ticket_type', 'GV', 'title', 'Giả', 'description', 'Giả', 'channel_code', 'GIAO_VIEN_BAO', 'category_code', 'GV_01_10')) ->> 'id')::uuid;
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select app.add_ticket_note((select id from t where k = 'gv'), 'NOI_BO_GIA: ghi chú nội bộ giả');
select app.add_ticket_note((select id from t where k = 'gv'), 'Trao đổi giả với giáo viên', 'GIAO_VIEN');
select app.assign_ticket((select id from t where k = 'gv'), 'CSKH', pg_temp.uid('cskh5'));
select pg_temp.err($$select app.change_ticket_status((select id from t where k = 'gv'), 'DANG_XU_LY', 'NOI_BO_GIA: chữ trên dòng đổi trạng thái')$$) as doi_trang_thai;
-- Khiếu nại có ô xử lý, giao cho gv5 (nếu hàm giao cho phép).
insert into t select 'kn', (app.create_ticket(pg_temp.mk('KN', 'KN_02_02')) ->> 'id')::uuid;
select app.update_ticket_complaint((select id from t where k = 'kn'), jsonb_build_object('customer_wish', 'Đổi giáo viên', 'root_cause', 'NOI_BO_GIA nguyên nhân', 'compensation_note', 'NOI_BO_GIA đền bù', 'accused_user_id', pg_temp.uid('gv5')));
select app.assign_ticket((select id from t where k = 'kn'), 'CSKH', pg_temp.uid('gv5'));
-- Hàm bọc đọc bằng quyền chủ (tạo ngoài vai authenticated) để kiểm dữ liệu thật, không qua RLS của người đang thử.
reset role;
create function pg_temp.id(p_k text) returns uuid language sql stable as $$ select id from t where k = p_k $$;
create function pg_temp.st(p_k text) returns text language sql stable security definer as $$ select status_code from app.ticket where id = pg_temp.id(p_k) $$;
create function pg_temp.due(p_k text) returns timestamptz language sql stable security definer as $$ select resolve_due_at from app.ticket where id = pg_temp.id(p_k) $$;
create function pg_temp.last_ev(p_k text) returns app.ticket_event language sql stable security definer as $$
  select * from app.ticket_event where ticket_id = pg_temp.id(p_k) order by seq desc limit 1 $$;
create function pg_temp.ev_note(p_k text, p_offset integer) returns text language sql stable security definer as $$
  select note from app.ticket_event where ticket_id = pg_temp.id(p_k) order by seq desc offset p_offset limit 1 $$;
grant execute on all functions in schema pg_temp to public;
create temp table due0 (v timestamptz);
grant all on due0 to public;
set local role authenticated;

-- ================= Trả lời khi Chờ thông tin =================
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select app.change_ticket_status(pg_temp.id('gv'), 'CHO_THONG_TIN', 'Cần thêm ảnh');
-- Đã chờ 2 giờ (lùi mốc bắt đầu chờ).
select pg_temp.sudo($$update app.ticket set paused_at = now() - interval '2 hours' where id = pg_temp.id('gv')$$);
insert into due0 select pg_temp.due('gv');
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
select is(app.teacher_reply_ticket(pg_temp.id('gv'), 'Em gửi thêm thông tin giả'), 'DANG_XU_LY', 'Giáo viên trả lời khi Chờ thông tin: quay về Đang xử lý');
select is(pg_temp.st('gv'), 'DANG_XU_LY', 'Trạng thái ticket đã đổi');
select ok(pg_temp.due('gv') - (select v from due0) between interval '119 minutes' and interval '121 minutes', 'Hạn dời bằng thời gian đã chờ (AS-07)');
select is((pg_temp.last_ev('gv')).event_type, 'DOI_TRANG_THAI', 'Ghi dòng đổi trạng thái');
select is((select visibility from app.ticket_event where ticket_id = pg_temp.id('gv') and note = 'Em gửi thêm thông tin giả'), 'GIAO_VIEN',
          'Phản hồi là dòng Trao đổi với giáo viên (R-GV-25)');
select is(app.teacher_reply_ticket(pg_temp.id('gv'), 'Trả lời thêm'), 'DANG_XU_LY', 'Trả lời khi Đang xử lý: giữ trạng thái');
select is(pg_temp.err($$select app.teacher_reply_ticket(pg_temp.id('gv'), '  ')$$), 'HMT_THIEU_THONG_TIN', 'Chặn: phản hồi rỗng');
select is(pg_temp.err($$select app.teacher_confirm_ticket(pg_temp.id('gv'))$$), 'HMT_TICKET_TRANG_THAI_SAI', 'Chặn: xác nhận khi chưa Đã xử lý');
select is(pg_temp.err($$select app.teacher_reopen_ticket(pg_temp.id('gv'), 'x')$$), 'HMT_TICKET_TRANG_THAI_SAI', 'Chặn: mở lại khi chưa Đã xử lý');
-- Người được giao (gv5 được giao khiếu nại) trả lời được; không xác nhận được ticket mình không tạo.
select is(app.teacher_reply_ticket(pg_temp.id('kn'), 'Giáo viên được giao trả lời'), 'DA_GIAO', 'Người được giao trả lời được');
select is(pg_temp.err($$select app.teacher_confirm_ticket(pg_temp.id('kn'))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: xác nhận ticket không phải mình tạo');
select pg_temp.claims(pg_temp.uid('gv5b'), 'aal1');
select is(pg_temp.err($$select app.teacher_reply_ticket(pg_temp.id('gv'), 'x')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên khác trả lời');
select is(pg_temp.err($$select app.teacher_reply_ticket(gen_random_uuid(), 'x')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: ticket không có (cùng lỗi)');

-- ================= Trang chi tiết: cờ nút theo người xem =================
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
select is((app.teacher_ticket_detail(pg_temp.id('gv')) -> 'viewer') - 'created_by_name',
          '{"is_creator": true, "can_reply": true, "can_confirm": false}'::jsonb, 'Người tạo: trả lời được, chưa xác nhận được');
select is(app.teacher_ticket_detail(pg_temp.id('gv')) -> 'viewer' ->> 'created_by_name', 'Giả gv5', 'Hiện người tạo');
select is((app.teacher_ticket_detail(pg_temp.id('kn')) -> 'viewer') - 'created_by_name',
          '{"is_creator": false, "can_reply": true, "can_confirm": false}'::jsonb, 'Người được giao: trả lời được, không xác nhận');
select is(app.teacher_ticket_detail(pg_temp.id('kn')) -> 'ticket' ->> 'root_cause', null, 'Chi tiết vẫn che ô khiếu nại (R-GV-25)');
select pg_temp.claims(pg_temp.uid('gv5b'), 'aal1');
select is(pg_temp.err($$select app.teacher_ticket_detail(pg_temp.id('gv'))$$), 'HMT_KHONG_TIM_THAY', 'Chặn: giáo viên khác không mở được chi tiết');

-- ================= Mở lại =================
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select app.change_ticket_status(pg_temp.id('gv'), 'DA_XU_LY', null, null, 'Đã sửa giả');
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
select is(app.teacher_ticket_detail(pg_temp.id('gv')) -> 'viewer' ->> 'can_confirm', 'true', 'Đã xử lý: người tạo thấy nút xác nhận');
select is(pg_temp.err($$select app.teacher_reopen_ticket(pg_temp.id('gv'), ' ')$$), 'HMT_TICKET_THIEU_LY_DO', 'Chặn: mở lại thiếu lý do');
select pg_temp.claims(pg_temp.uid('gv5b'), 'aal1');
select is(pg_temp.err($$select app.teacher_reopen_ticket(pg_temp.id('gv'), 'x')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên khác mở lại');
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select is(pg_temp.err($$select app.teacher_confirm_ticket(pg_temp.id('gv'))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: nhân viên không tạo ticket không dùng nút của người tạo');
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
select app.teacher_reopen_ticket(pg_temp.id('gv'), 'Máy vẫn tắt giả');
select is(pg_temp.st('gv'), 'DANG_XU_LY', 'Chưa ổn, mở lại: về Đang xử lý');
select is((pg_temp.last_ev('gv')).note, null, 'Dòng đổi trạng thái không kèm chữ');
select is(pg_temp.ev_note('gv', 1), 'Chưa ổn, mở lại: Máy vẫn tắt giả', 'Lý do là dòng Trao đổi');
select ok(exists (select from jsonb_array_elements(app.get_ticket(pg_temp.id('gv')) -> 'events') x where x ->> 'note' = 'Chưa ổn, mở lại: Máy vẫn tắt giả'),
          'Giáo viên thấy lý do mình ghi trong lịch sử');
select is((select resolved_at from app.ticket_rows_redacted() r where r.id = pg_temp.id('gv')), null, 'Mở lại xoá mốc xử lý xong');
select is((select count(*)::int from jsonb_array_elements(app.get_ticket(pg_temp.id('gv')) -> 'events') x where x ->> 'note' like 'NOI_BO_GIA%'), 0,
          'Giáo viên vẫn không thấy ghi chú nội bộ (R-GV-25)');

-- ================= Xác nhận đã ổn =================
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select app.change_ticket_status(pg_temp.id('gv'), 'DA_XU_LY', null, null, 'Đã thay dây giả');
select pg_temp.claims(pg_temp.uid('gv5b'), 'aal1');
select is(pg_temp.err($$select app.teacher_confirm_ticket(pg_temp.id('gv'))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên khác xác nhận');
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
select app.teacher_confirm_ticket(pg_temp.id('gv'));
select is(pg_temp.st('gv'), 'DA_DONG', 'Xác nhận đã ổn: Đã đóng');
select is(app.teacher_ticket_detail(pg_temp.id('gv')) -> 'viewer' ->> 'can_reply', 'false', 'Đã đóng: hết trả lời');
select ok((select closed_at from app.ticket_rows_redacted() r where r.id = pg_temp.id('gv')) is not null, 'Ghi mốc đóng');
select is(pg_temp.err($$select app.teacher_reply_ticket(pg_temp.id('gv'), 'x')$$), 'HMT_TICKET_TRANG_THAI_SAI', 'Chặn: trả lời ticket đã đóng');
select is(pg_temp.err($$select app.teacher_confirm_ticket(pg_temp.id('gv'))$$), 'HMT_TICKET_TRANG_THAI_SAI', 'Chặn: xác nhận lần hai');

-- ================= Khiếu nại, hàm nội bộ, chưa đăng nhập =================
-- Giả lập khiếu nại do gv5 tạo, đã xử lý (tắt trigger cột chuẩn trong lệnh dựng để đổi người tạo).
select pg_temp.sudo($$set local session_replication_role = 'replica';
  update app.ticket set status_code = 'DA_XU_LY', created_by = pg_temp.uid('gv5') where id = pg_temp.id('kn');
  set local session_replication_role = 'origin'$$);
select is(pg_temp.err($$select app.teacher_confirm_ticket(pg_temp.id('kn'))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: khiếu nại không xác nhận ở cổng Giáo viên (AS-04, chỉ ticket GV)');
select is(pg_temp.err($$select app.teacher_reopen_ticket(pg_temp.id('kn'), 'x')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: khiếu nại không mở lại ở cổng Giáo viên');
-- RS-30-42 (5): nhân viên tự tạo ticket đề nghị không dùng nút của giáo viên để đóng (bỏ qua ghi chú làm tay AS-03, R-V2-24).
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
insert into t select 'dn', (app.create_ticket(pg_temp.mk('DN', 'DN_01_01', jsonb_build_object('student_id', (select id from app.student where code = 'HSAS501')))) ->> 'id')::uuid;
select pg_temp.sudo($$update app.ticket set status_code = 'DA_XU_LY' where id = pg_temp.id('dn')$$);
select is(pg_temp.err($$select app.teacher_confirm_ticket(pg_temp.id('dn'))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: ticket đề nghị do nhân viên tạo không đóng bằng nút của giáo viên');
select is(pg_temp.st('dn'), 'DA_XU_LY', 'Ticket đề nghị giữ nguyên trạng thái');
-- Ticket chưa giao người (đề nghị trên): cờ của người không tạo là false, không phải null.
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(app.teacher_ticket_detail(pg_temp.id('dn')) -> 'viewer' -> 'can_reply', 'false'::jsonb, 'Ticket chưa giao người: cờ trả lời false, không null');
select is(app.teacher_ticket_detail(pg_temp.id('dn')) -> 'viewer' -> 'can_confirm', 'false'::jsonb, 'Ticket không phải GV: không có nút xác nhận');
select is(pg_temp.err($$select app.ticket_move_status(pg_temp.id('kn'), 'DA_DONG')$$), '42501', 'Chặn: hàm đổi trạng thái nội bộ không gọi thẳng được');
select is(pg_temp.err($$select app.teacher_ticket_for_action(pg_temp.id('kn'), true)$$), '42501', 'Chặn: hàm kiểm nội bộ không gọi thẳng được');
reset role;
set local role anon;
select is(pg_temp.err($$select app.teacher_confirm_ticket(gen_random_uuid())$$), '42501', 'Chặn: chưa đăng nhập');

select * from finish();
rollback;
