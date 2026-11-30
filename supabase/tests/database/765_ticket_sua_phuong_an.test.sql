-- C-30-31 (migration 765): sửa chung ticket (CSN03), phương án nội bộ (giáo viên không thấy, R-GV-13/R-GV-25), đổi loại kèm lý do (CSN04),
-- get_ticket trả ticket liên kết (CSN03_de_nghi_con). Dữ liệu giả.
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
-- Đọc dòng nhật ký mới nhất của ticket (bỏ qua RLS để kiểm đúng dữ liệu đã ghi).
create function pg_temp.last_event(p_id uuid) returns record language sql security definer as $$
  select e.event_type, e.note, e.visibility from app.ticket_event e where e.ticket_id = p_id order by e.seq desc limit 1 $$;
create function pg_temp.event_count(p_id uuid) returns bigint language sql security definer as $$
  select count(*) from app.ticket_event e where e.ticket_id = p_id $$;
create function pg_temp.plan_of(p_id uuid) returns text language sql security definer as $$
  select t.solution_plan from app.ticket t where t.id = p_id $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('cskh5'), ('cskh1'), ('gv5'), ('gvcs5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t765.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@t765.hoamatoan.invalid',
       (select id from app.branch where code = case when u.key = 'cskh1' then 'CS1' else 'CS5' end), false from u;
insert into app.user_role (user_id, role_code)
select id, case when key like 'cskh%' then 'CSKH' else 'TEACHER' end from u;
-- gvcs5: giáo viên kiêm CSKH (giữ vai nhân viên khác nên vẫn thấy phương án).
insert into app.user_role (user_id, role_code) select id, 'CSKH' from u where key = 'gvcs5';
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH765A', 'Phụ huynh giả 765', '0900007651', (select id from app.branch where code = 'CS5'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  values ('HS765A', (select id from app.parent where code = 'PH765A'), 'Học sinh giả 765', 2013, (select id from app.branch where code = 'CS5'))$$);
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH765B', 'Phụ huynh giả 765 CS1', '0900007652', (select id from app.branch where code = 'CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  values ('HS765B', (select id from app.parent where code = 'PH765B'), 'Học sinh giả 765 CS1', 2013, (select id from app.branch where code = 'CS1'))$$);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'AFTERSALE', id, true from app.branch where code in ('CS5', 'CS1')
  on conflict (module_code, branch_id) do update set enabled = true$$);
grant execute on all functions in schema pg_temp to public;

create function pg_temp.mk(p_type text, p_cat text, p_extra jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('ticket_type', p_type, 'branch_id', (select id from app.branch where code = 'CS5'), 'title', 'Tiêu đề giả', 'description', 'Mô tả giả',
    'channel_code', 'GOI_DIEN', 'category_code', p_cat, 'parent_id', (select id from app.parent where code = 'PH765A')) || p_extra $$;
-- Nhóm con đòi học sinh nhưng không đòi lớp (đề nghị có nghiệp vụ).
create function pg_temp.cat_student() returns text language sql security definer as $$
  select c.code from app.ticket_category c where c.kind = 'SUBGROUP' and c.ticket_type = 'DN' and c.is_active and c.requires_student and not c.requires_class order by c.code limit 1 $$;
grant execute on all functions in schema pg_temp to public;

create temp table t (k text primary key, id uuid);
grant all on t to public;
create temp table n (k text primary key, v bigint);
grant all on n to public;

set local role authenticated;

-- Cột phương án không cấp quyền đọc cho authenticated (đọc qua hàm).
select ok(not has_column_privilege('authenticated', 'app.ticket', 'solution_plan', 'select'),
  'R-GV-25: vai authenticated không đọc thẳng được cột phương án');

-- Dựng ticket: khiếu nại (KN), ticket giáo viên gv5 tạo (GV), đề nghị có nghiệp vụ gắn học sinh (DN).
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
insert into t select 'kn', (app.create_ticket(pg_temp.mk('KN', 'KN_02_02')) ->> 'id')::uuid;
insert into t select 'dn', (app.create_ticket(pg_temp.mk('DN', pg_temp.cat_student(),
  jsonb_build_object('student_id', (select id from app.student where code = 'HS765A')))) ->> 'id')::uuid;
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
insert into t select 'gv', (app.create_ticket(jsonb_build_object('ticket_type', 'GV', 'title', 'Giả', 'description', 'Giả', 'channel_code', 'GIAO_VIEN_BAO', 'category_code', 'GV_01_10')) ->> 'id')::uuid;

-- Đúng: CSKH sửa tiêu đề và phương án; nhật ký ghi tên ô (nội bộ), không chép giá trị.
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select is(pg_temp.err($$select app.update_ticket((select id from t where k = 'kn'), jsonb_build_object('title', 'Tiêu đề mới giả', 'solution_plan', 'PA_NOI_BO_GIA đổi giáo viên'))$$),
  null, 'Sửa ticket: CSKH đúng cơ sở sửa được tiêu đề và phương án');
select is((app.get_ticket((select id from t where k = 'kn')) -> 'ticket' ->> 'title'), 'Tiêu đề mới giả', 'Sửa ticket: tiêu đề lưu đúng');
select is((app.get_ticket((select id from t where k = 'kn')) -> 'ticket' ->> 'solution_plan'), 'PA_NOI_BO_GIA đổi giáo viên', 'Phương án: nhân viên đọc được qua get_ticket');
select is((app.get_ticket((select id from t where k = 'kn')) -> 'ticket' ->> 'parent_code'), 'PH765A', 'get_ticket trả mã phụ huynh cho nhân viên (điền sẵn ticket đề nghị con)');
select is((select e.event_type from pg_temp.last_event((select id from t where k = 'kn')) as e(event_type text, note text, visibility text)), 'SUA_TICKET',
  'Luật AS-02: sửa ticket ghi nhật ký SUA_TICKET');
select is((select e.note from pg_temp.last_event((select id from t where k = 'kn')) as e(event_type text, note text, visibility text)), 'Sửa tiêu đề, phương án.',
  'Nhật ký sửa chỉ ghi tên ô, không chép giá trị phương án');
select is((select e.visibility from pg_temp.last_event((select id from t where k = 'kn')) as e(event_type text, note text, visibility text)), 'NOI_BO',
  'R-GV-25: dòng nhật ký sửa ticket là nội bộ');

-- Không đổi gì: không ghi thêm dòng nhật ký.
insert into n select 'truoc', pg_temp.event_count((select id from t where k = 'kn'));
select app.update_ticket((select id from t where k = 'kn'), jsonb_build_object('title', 'Tiêu đề mới giả'));
select is(pg_temp.event_count((select id from t where k = 'kn')), (select v from n where k = 'truoc'), 'Sửa ticket không đổi ô nào thì không ghi nhật ký');

-- Bị chặn: thiếu tiêu đề; kênh không có; học sinh khác cơ sở; bỏ học sinh ở nhóm con bắt buộc học sinh.
select is(pg_temp.err($$select app.update_ticket((select id from t where k = 'kn'), jsonb_build_object('title', '   '))$$),
  'HMT_THIEU_THONG_TIN', 'Sửa ticket bị chặn: tiêu đề trống');
select is(pg_temp.err($$select app.update_ticket((select id from t where k = 'kn'), jsonb_build_object('channel_code', 'KENH_KHONG_CO'))$$) is not null,
  true, 'Sửa ticket bị chặn: kênh không có trong danh mục');
select is(pg_temp.err($$select app.update_ticket((select id from t where k = 'kn'), jsonb_build_object('student_id', (select id from app.student where code = 'HS765B')))$$),
  'HMT_TICKET_LIEN_KET_SAI', 'Sửa ticket bị chặn: học sinh thuộc cơ sở khác');
-- Ra soát #1006: học sinh mới phải là con của phụ huynh người gửi (cùng cơ sở nhưng nhà khác thì chặn; hồ sơ phụ huynh cùng số điện thoại thì được).
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH765C', 'Phụ huynh giả nhà khác', '0900007653', (select id from app.branch where code = 'CS5'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  values ('HS765C', (select id from app.parent where code = 'PH765C'), 'Học sinh giả 765', 2013, (select id from app.branch where code = 'CS5'))$$);
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH765D', 'Phụ huynh giả cùng số', '0900007651', (select id from app.branch where code = 'CS5'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  values ('HS765D', (select id from app.parent where code = 'PH765D'), 'Học sinh giả 765 anh chị em', 2015, (select id from app.branch where code = 'CS5'))$$);
select is(pg_temp.err($$select app.update_ticket((select id from t where k = 'kn'), jsonb_build_object('student_id', (select id from app.student where code = 'HS765C')))$$),
  'HMT_TICKET_LIEN_KET_SAI', 'Sửa ticket bị chặn: học sinh cùng cơ sở nhưng không phải con của phụ huynh gửi ticket');
select is(pg_temp.err($$select app.create_ticket(pg_temp.mk('DN', pg_temp.cat_student(), jsonb_build_object('student_id', (select id from app.student where code = 'HS765C'))))$$),
  'HMT_TICKET_LIEN_KET_SAI', 'Tạo ticket bị chặn: học sinh không phải con của phụ huynh người gửi');
select is(pg_temp.err($$select app.update_ticket((select id from t where k = 'kn'), jsonb_build_object('student_id', (select id from app.student where code = 'HS765D')))$$),
  null, 'Sửa ticket: học sinh của hồ sơ phụ huynh cùng số điện thoại được chọn');
select is(pg_temp.err($$select app.update_ticket((select id from t where k = 'kn'), jsonb_build_object('student_id', (select id from app.student where code = 'HS765A')))$$),
  null, 'Sửa ticket: học sinh là con của phụ huynh gửi ticket được chọn');
select is(pg_temp.err($$select app.update_ticket((select id from t where k = 'dn'), jsonb_build_object('student_id', ''))$$),
  'HMT_TICKET_THIEU_HOC_SINH', 'Luật AS-10: nhóm con bắt buộc học sinh thì không bỏ trống học sinh được');

-- Ra soát #1006 (THẤP b): ticket đã gắn buổi thì đổi sang lớp khác bị chặn; giữ đúng lớp của buổi thì được. Lớp, buổi giả ở CS5.
select pg_temp.sudo($$insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions)
  select v.code, (select id from app.branch where code = 'CS5'), '2627', 'TOAN', 'K08', 'CB', 'A', current_date, 5
    from (values ('LOP765A'), ('LOP765B')) v(code)$$);
select pg_temp.sudo($$insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time)
  values ((select id from app.class where code = 'LOP765A'), (select id from app.branch where code = 'CS5'), 1, current_date, '18:00', '19:30')$$);
select pg_temp.sudo($$update app.ticket set session_id = (select cs.id from app.class_session cs where cs.class_id = (select id from app.class where code = 'LOP765A'))
  where id = (select id from t where k = 'kn')$$);
select is(pg_temp.err($$select app.update_ticket((select id from t where k = 'kn'), jsonb_build_object('class_id', (select id from app.class where code = 'LOP765B')))$$),
  'HMT_TICKET_LIEN_KET_SAI', 'Sửa ticket bị chặn: ticket đã gắn buổi, đổi sang lớp không chứa buổi đó');
select is(pg_temp.err($$select app.update_ticket((select id from t where k = 'kn'), jsonb_build_object('class_id', (select id from app.class where code = 'LOP765A')))$$),
  null, 'Sửa ticket: đặt lớp đúng lớp của buổi đã gắn thì được');

-- Bị chặn theo quyền: CSKH cơ sở khác, giáo viên (không có Ticket · Sửa).
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(pg_temp.err($$select app.update_ticket((select id from t where k = 'kn'), jsonb_build_object('title', 'Giả CS1'))$$),
  'HMT_KHONG_CO_QUYEN', 'Sửa ticket bị chặn: CSKH cơ sở khác');
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
select is(pg_temp.err($$select app.update_ticket((select id from t where k = 'gv'), jsonb_build_object('title', 'Giáo viên sửa'))$$),
  'HMT_KHONG_CO_QUYEN', 'Sửa ticket bị chặn: giáo viên không có quyền sửa ticket ở CRM');

-- R-GV-13/R-GV-25: phương án của ticket giáo viên: giáo viên tạo ticket không thấy, giáo viên kiêm CSKH thấy.
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select app.update_ticket((select id from t where k = 'gv'), jsonb_build_object('solution_plan', 'PA_NOI_BO_GIA cho ticket giáo viên'));
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
select is((app.get_ticket((select id from t where k = 'gv')) -> 'ticket' ->> 'solution_plan'), null,
  'R-GV-25: giáo viên không thấy phương án qua get_ticket');
select is((app.teacher_ticket_detail((select id from t where k = 'gv')) -> 'ticket' ->> 'solution_plan'), null,
  'R-GV-25: giáo viên không thấy phương án qua chi tiết ticket cổng Giáo viên');
select ok(position('PA_NOI_BO_GIA' in app.teacher_ticket_detail((select id from t where k = 'gv'))::text) = 0,
  'R-GV-25: chi tiết ticket cổng Giáo viên không chứa chữ phương án ở bất kỳ ô nào (kể cả nhật ký)');
select is(pg_temp.err($$select solution_plan from app.ticket where id = (select id from t where k = 'gv')$$), '42501',
  'R-GV-25: giáo viên đọc thẳng cột phương án bị từ chối');
select is(app.ticket_solution_plan((select id from t where k = 'gv')), null, 'R-GV-25: hàm phương án trả null cho người chỉ là giáo viên');
select is((app.teacher_ticket_detail((select id from t where k = 'gv')) -> 'ticket' ->> 'parent_id'), null,
  'R-GV-13: chi tiết ticket cổng Giáo viên không trả id phụ huynh');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(app.ticket_solution_plan((select id from t where k = 'kn')), null, 'Phương án: nhân viên không thấy ticket (cơ sở khác) nhận null');
select pg_temp.claims(pg_temp.uid('gvcs5'), 'aal1');
select is(app.ticket_solution_plan((select id from t where k = 'gv')), 'PA_NOI_BO_GIA cho ticket giáo viên',
  'Phương án: giáo viên kiêm CSKH (vai nhân viên) thấy');

-- Danh sách vẫn chạy sau khi thêm cột (ticket_rows_redacted dựng đủ kiểu dòng), phương án để null ở nguồn dòng chung.
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select ok((select count(*) from app.ticket_rows_redacted() r where r.id in (select id from t)) = 3, 'ticket_rows_redacted đọc được sau khi thêm cột phương án');
select is((select r.solution_plan from app.ticket_rows_redacted() r where r.id = (select id from t where k = 'kn')), null,
  'ticket_rows_redacted để null cột phương án');
select is(pg_temp.err($$select app.list_tickets('{}'::jsonb, 10, 0)$$), null, 'list_tickets chạy được sau khi thêm cột');

-- Đổi loại kèm lý do (CSN04_doi_loai): lý do vào nhật ký; lời gọi ba tham số cũ vẫn chạy.
select is(pg_temp.err($$select app.change_ticket_type((select id from t where k = 'kn'), 'DN', (select c.code from app.ticket_category c where c.kind = 'SUBGROUP' and c.ticket_type = 'DN' and c.is_active and not c.requires_student and not c.requires_class order by c.code limit 1), 'Phụ huynh chỉ hỏi thông tin, không khiếu nại')$$),
  null, 'Đổi loại kèm lý do: chạy được khi ticket đang tiếp nhận');
select ok((select e.note from pg_temp.last_event((select id from t where k = 'kn')) as e(event_type text, note text, visibility text)) like 'Đổi loại: KN → DN. Lý do: Phụ huynh chỉ hỏi thông tin, không khiếu nại',
  'Đổi loại: nhật ký ghi lý do');
select is(pg_temp.err($$select app.change_ticket_type((select id from t where k = 'kn'), 'KN', 'KN_02_02')$$), null,
  'Đổi loại: lời gọi ba tham số (không lý do) vẫn chạy');
select is(pg_temp.err($$select app.change_ticket_type((select id from t where k = 'gv'), 'DN', 'DN_04_01', 'Thử')$$), 'HMT_TICKET_LOAI_SAI',
  'Luật AS-05: ticket giáo viên không đổi loại (kể cả có lý do)');

-- Ticket liên kết (CSN03_de_nghi_con): đề nghị sinh từ khiếu nại trả thông tin khiếu nại gốc.
insert into t select 'con', (app.create_ticket(pg_temp.mk('DN', (select c.code from app.ticket_category c where c.kind = 'SUBGROUP' and c.ticket_type = 'DN' and c.is_active and not c.requires_student and not c.requires_class order by c.code limit 1),
  jsonb_build_object('related_ticket_id', (select id from t where k = 'kn')))) ->> 'id')::uuid;
select is((app.get_ticket((select id from t where k = 'con')) -> 'ticket' -> 'related_ticket' ->> 'id'), (select id from t where k = 'kn')::text,
  'get_ticket trả ticket liên kết (khiếu nại gốc) của đề nghị con');
select ok((app.get_ticket((select id from t where k = 'con')) -> 'ticket' -> 'related_ticket') ?& array['code', 'ticket_type', 'status_code', 'category_name'],
  'Ticket liên kết có mã, loại, trạng thái, nhóm con');
select is((app.get_ticket((select id from t where k = 'kn')) -> 'ticket' -> 'related_ticket'), 'null'::jsonb, 'Ticket không liên kết: related_ticket là null');

-- Bị chặn: ticket đã huỷ không sửa được (AS-02).
select app.change_ticket_status((select id from t where k = 'dn'), 'DA_HUY', 'Huỷ giả');
select is(pg_temp.err($$select app.update_ticket((select id from t where k = 'dn'), jsonb_build_object('title', 'Sửa sau huỷ'))$$),
  'HMT_TICKET_TRANG_THAI_SAI', 'Luật AS-02: ticket đã huỷ không sửa được');

select * from finish();
rollback;
