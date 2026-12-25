-- Mig 1106 (Q-197, anh OK 13:11 25/12): chuông thông báo, phần máy chủ. Cấu hình theo loại, tuỳ chọn cá nhân, hàm chung app.notify,
-- trigger tạo thông báo, hàm đọc của chuông app.notification_poll (tự sinh chờ duyệt, lịch hẹn, ticket sắp quá hạn). Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;
create function pg_temp.err(p_sql text) returns text language plpgsql security definer as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return 'KHONG_LOI';
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm4'), ('sale4'), ('sale4b'), ('cskh4'), ('cskh5'), ('gv'), ('khoa');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@tb1106.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@tb1106.hoamatoan.invalid',
       (select id from app.branch where code = case when u.key in ('cskh5') then 'CS5' else 'CS4' end), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm4', 'BRANCH_MANAGER'), ('sale4', 'SALES'), ('sale4b', 'SALES'), ('cskh4', 'CSKH'),
                                        ('cskh5', 'CSKH'), ('gv', 'TEACHER'), ('khoa', 'CSKH')) v(key, role) on v.key = u.key;
update app.user_account set is_locked = true where id = pg_temp.uid('khoa');

create function pg_temp.n(p_key text, p_kind text) returns integer language sql stable security definer as $$
  select count(*)::int from app.notification where user_id = pg_temp.uid(p_key) and kind = p_kind $$;
create function pg_temp.title(p_key text, p_kind text) returns text language sql stable security definer as $$
  select title from app.notification where user_id = pg_temp.uid(p_key) and kind = p_kind order by created_at desc limit 1 $$;
create function pg_temp.title_of(p_key text, p_kind text, p_entity uuid) returns text language sql stable security definer as $$
  select title from app.notification where user_id = pg_temp.uid(p_key) and kind = p_kind and entity_id = p_entity limit 1 $$;
grant execute on all functions in schema pg_temp to public;

-- ---------------------------------------------------------------------------
-- Cấu hình mặc định (Q-197)
-- ---------------------------------------------------------------------------
select is((select count(*)::int from app.notification_kind_config), 13, 'Cấu hình: mỗi loại thông báo một dòng (13 loại)');
select is((select count(*)::int from app.catalog_item ci where ci.catalog_code = 'NOTIFICATION_KIND'
            and not exists (select from app.notification_kind_config k where k.kind = ci.code)), 0, 'Cấu hình: loại nào trong danh mục cũng có dòng cấu hình');
select is((select array_agg(kind order by kind) from app.notification_kind_config where play_sound),
          '{CHO_DUYET,CO_HOI_MOI,GIAO_CO_HOI,GIAO_LEAD,GIAO_TICKET,LICH_HEN_SAP_TOI,PH_KHONG_DONG_Y,TICKET_MOI}'::text[],
          'Q-197: đúng các loại KÊU');
select is((select array_agg(kind order by kind) from app.notification_kind_config where not play_sound),
          '{KET_QUA_DUYET,MENTION,NHAC_HOAN_TAT_BUOI,PHIEU_DA_DUYET,TICKET_SAP_QUA_HAN}'::text[], 'Q-197: đúng các loại KHÔNG KÊU');
select is((select recipient_roles from app.notification_kind_config where kind = 'CO_HOI_MOI'), '{BRANCH_MANAGER,SALES}'::text[],
          'Q-197: cơ hội mới dự phòng Trưởng cơ sở + Tuyển sinh');
select is((select recipient_roles from app.notification_kind_config where kind = 'TICKET_MOI'), '{CSKH}'::text[], 'Q-197: ticket mới báo CSKH cơ sở');

-- ---------------------------------------------------------------------------
-- Quyền: hàm trong không cấp cho người dùng; bảng không ghi thẳng
-- ---------------------------------------------------------------------------
select ok(not has_function_privilege('authenticated', 'app.notify(text, uuid[], text, text, uuid, uuid, text, uuid, text)', 'execute'),
          'Quyền: người dùng không gọi thẳng app.notify');
select ok(not has_function_privilege('authenticated', 'app.notification_generate_mine()', 'execute'), 'Quyền: không gọi thẳng hàm tự sinh');
select ok(not has_function_privilege('authenticated', 'app.notify_role_users(text, uuid)', 'execute'), 'Quyền: không gọi thẳng hàm chọn người nhận');
select ok(not has_function_privilege('anon', 'app.notification_poll(timestamptz)', 'execute'), 'Quyền: khách không gọi hàm đọc của chuông');
select ok(not has_table_privilege('authenticated', 'app.notification_kind_config', 'update'), 'Quyền: không sửa thẳng bảng cấu hình');
select ok(not has_table_privilege('authenticated', 'app.notification_pref', 'insert'), 'Quyền: không ghi thẳng tuỳ chọn cá nhân');
select ok(not has_table_privilege('authenticated', 'app.notification_generate_state', 'select'), 'Quyền: không đọc bảng kỹ thuật tự sinh');
select ok((select relrowsecurity from pg_class where oid = 'app.notification_kind_config'::regclass)
      and (select relrowsecurity from pg_class where oid = 'app.notification_pref'::regclass)
      and (select relrowsecurity from pg_class where oid = 'app.notification_generate_state'::regclass), 'RLS bật cho cả ba bảng mới');

-- ---------------------------------------------------------------------------
-- app.notify: luật chung
-- ---------------------------------------------------------------------------
select pg_temp.claims(pg_temp.uid('bm4'), 'aal1');
select is(app.notify('TICKET_MOI', array[pg_temp.uid('cskh4'), pg_temp.uid('cskh4'), pg_temp.uid('khoa'), pg_temp.uid('bm4')],
                     'Ticket thử 0901234567', null, '00000000-0000-4000-8000-000000001106'), 1,
          'notify: bỏ trùng, bỏ tài khoản khoá, bỏ chính người thao tác');
select is(pg_temp.title('cskh4', 'TICKET_MOI'), 'Ticket thử …', 'notify: che SĐT trong tiêu đề');
select is(app.notify('TICKET_MOI', array[pg_temp.uid('cskh4')], 'Ticket thử', null, '00000000-0000-4000-8000-000000001106'), 0,
          'notify: cùng loại + bản ghi + người còn chưa đọc thì không tạo thêm');
update app.notification set read_at = now() where user_id = pg_temp.uid('cskh4') and kind = 'TICKET_MOI';
select is(app.notify('TICKET_MOI', array[pg_temp.uid('cskh4')], 'Ticket thử', null, '00000000-0000-4000-8000-000000001106'), 1,
          'notify: dòng cũ đã đọc thì việc mới tạo dòng mới');
select is(app.notify('CHO_DUYET', array[pg_temp.uid('cskh4')], 'Chờ duyệt thử', null, '00000000-0000-4000-8000-000000001107', null, 'K:1'), 1,
          'notify: loại có khoá phụ tạo lần đầu');
update app.notification set read_at = now() where user_id = pg_temp.uid('cskh4') and kind = 'CHO_DUYET';
select is(app.notify('CHO_DUYET', array[pg_temp.uid('cskh4')], 'Chờ duyệt thử', null, '00000000-0000-4000-8000-000000001107', null, 'K:1'), 0,
          'notify: khoá phụ đã có (kể cả đã đọc) thì không tạo lại');
update app.notification_kind_config set is_enabled = false where kind = 'GIAO_LEAD';
select is(app.notify('GIAO_LEAD', array[pg_temp.uid('cskh4')], 'Lead thử'), 0, 'notify: loại đang tắt thì không tạo');
update app.notification_kind_config set is_enabled = true where kind = 'GIAO_LEAD';
select is(app.notify('MENTION', array[pg_temp.uid('cskh4')], 'Lỗi thử', 'KHONG_CO_LOAI_NAY', gen_random_uuid()), 0,
          'notify: lỗi khi ghi (loại bản ghi sai) không văng lỗi ra nghiệp vụ gốc');
select is(app.notify('GIAO_LEAD', array[pg_temp.uid('cskh4')], 'Lead thử'), 1, 'notify: không có bản ghi gắn thì vẫn tạo');

-- Nạp dữ liệu, dữ liệu mẫu: không tạo.
select set_config('hmt.import_run', gen_random_uuid()::text, true);
select is(app.notify('GIAO_LEAD', array[pg_temp.uid('sale4')], 'Nạp thử'), 0, 'Nạp dữ liệu (lần nạp đang chạy): không tạo thông báo');
select set_config('hmt.import_run', '', true);
select set_config('hmt.import_gate', 'on', true);
select is(app.notify('GIAO_LEAD', array[pg_temp.uid('sale4')], 'Nạp thử'), 0, 'Nạp dữ liệu (cổng nạp): không tạo thông báo');
select set_config('hmt.import_gate', '', true);
select set_config('hmt.demo_sales', 'on', true);
select is(app.notify('GIAO_LEAD', array[pg_temp.uid('sale4')], 'Mẫu thử'), 0, 'Dữ liệu mẫu: không tạo thông báo');
select set_config('hmt.demo_sales', '', true);
create function app.import_zz_1106_thu() returns integer language sql security definer as $$
  select app.notify('GIAO_LEAD', array[(select id from app.user_account where login_name = 'sale4@tb1106.hoamatoan.invalid')], 'Nạp thử') $$;
select is(app.import_zz_1106_thu(), 0, 'Nạp dữ liệu (gọi từ trong hàm app.import_*, không cờ): không tạo thông báo');
drop function app.import_zz_1106_thu();
select is(pg_temp.n('sale4', 'GIAO_LEAD'), 0, 'Nạp dữ liệu: người nhận không có dòng nào');

-- ---------------------------------------------------------------------------
-- Cấu hình: Quản trị sửa, ghi nhật ký; người khác chỉ đọc
-- ---------------------------------------------------------------------------
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sale4'), 'aal1');
select is((select jsonb_array_length(app.notification_kind_configs())), 13, 'Cấu hình: nhân sự đọc được bảng cấu hình (13 loại)');
select is(pg_temp.err($$select app.save_notification_kind_config('CO_HOI_MOI', true, '{SALES}', true, 'DING')$$), 'HMT_KHONG_CO_QUYEN',
          'Cấu hình: Tuyển sinh không sửa được');
select throws_ok($$update app.notification_kind_config set play_sound = false$$, '42501', null, 'Cấu hình: không sửa thẳng bảng');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((select x ->> 'sound_code' from (select app.save_notification_kind_config('CO_HOI_MOI', true, '{BRANCH_MANAGER,SALES}', true, 'DING') x) s),
          'DING', 'Cấu hình: Quản trị đổi tiếng của «Cơ hội mới»');
select is((select count(*)::int from app.notification_kind_config where is_mandatory), 0, 'Chat 13:41: mặc định không loại nào bắt buộc');
select pg_temp.sudo($$update app.notification_kind_config set is_mandatory = true where kind in ('CHO_DUYET', 'PH_KHONG_DONG_Y')$$);
select is(pg_temp.err($$select app.save_notification_kind_config('CHO_DUYET', false, '{}', true, 'CHUONG')$$), 'HMT_THONG_BAO_BAT_BUOC',
          'Cấu hình: loại bắt buộc không tắt được');
select is(pg_temp.err($$select app.save_notification_kind_config('GIAO_LEAD', true, '{CSKH}', true, 'DING')$$), 'HMT_THONG_BAO_KHONG_DOI_VAI',
          'Cấu hình: loại báo đúng người được giao không chọn vai nhận');
select is(pg_temp.err($$select app.save_notification_kind_config('TICKET_MOI', true, '{}', true, 'GAP')$$), 'HMT_THIEU_THONG_TIN',
          'Cấu hình: loại báo theo vai phải có ít nhất một vai');
select is(pg_temp.err($$select app.save_notification_kind_config('TICKET_MOI', true, '{KHONG_CO_VAI}', true, 'GAP')$$), 'HMT_VAI_KHONG_CO',
          'Cấu hình: vai nhận phải có thật');
select is(pg_temp.err($$select app.save_notification_kind_config('TICKET_MOI', true, '{CSKH}', true, 'KHONG_CO_TIENG')$$), 'HMT_DANH_MUC_KHONG_CO',
          'Cấu hình: tiếng phải trong danh mục tiếng cố định');
select is(pg_temp.err($$select app.save_notification_kind_config('TICKET_MOI', false, '{CSKH}', true, 'GAP', true)$$), 'HMT_THONG_BAO_BAT_BUOC',
          'Cấu hình: đặt Bắt buộc cho loại đang tắt bị chặn');
select is((select x ->> 'is_mandatory' from (select app.save_notification_kind_config('TICKET_MOI', true, '{CSKH}', true, 'GAP', true) x) s), 'true',
          'Cấu hình: Quản trị đặt Bắt buộc cho loại đang bật');
select is((select x ->> 'is_mandatory' from (select app.save_notification_kind_config('TICKET_MOI', true, '{CSKH}', true, 'GAP') x) s), 'true',
          'Cấu hình: không gửi Bắt buộc thì giữ như cũ');
select is((select x ->> 'is_mandatory' from (select app.save_notification_kind_config('TICKET_MOI', true, '{CSKH}', true, 'GAP', false) x) s), 'false',
          'Cấu hình: bỏ Bắt buộc');
select is(pg_temp.err($$select app.save_notification_kind_config('KET_QUA_DUYET', true, '{}', true, 'NHE')$$), 'KHONG_LOI',
          'Cấu hình: bật kêu cho loại không kêu mặc định');
reset role;
select ok(exists (select from app.audit_log a join app.audited_table t on t.id = a.table_id
                   where t.table_name = 'app.notification_kind_config' and a.action = 'U'),
          'Cấu hình: sửa có ghi nhật ký thao tác');
update app.notification_kind_config set play_sound = false where kind = 'KET_QUA_DUYET';

-- ---------------------------------------------------------------------------
-- Tuỳ chọn cá nhân
-- ---------------------------------------------------------------------------
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh4'), 'aal1');
select is(pg_temp.err($$select app.save_notification_pref(120)$$), 'HMT_AM_LUONG_SAI', 'Tuỳ chọn: âm lượng quá 100 bị chặn');
select is(pg_temp.err($$select app.save_notification_pref(50, now() - interval '1 minute')$$), 'HMT_TAT_TIENG_SAI', 'Tuỳ chọn: tắt tiếng tới giờ đã qua bị chặn');
select is(pg_temp.err($$select app.save_notification_pref(40, now() + interval '30 minutes')$$), 'KHONG_LOI', 'Tuỳ chọn: tắt tiếng 30 phút');
select is((select volume from app.notification_pref), 40, 'Tuỳ chọn: đọc được của mình');
select pg_temp.claims(pg_temp.uid('sale4'), 'aal1');
select is((select count(*)::int from app.notification_pref), 0, 'Tuỳ chọn: không đọc được của người khác');
select throws_ok($$insert into app.notification_pref (user_id, volume) values (auth.uid(), 10)$$, '42501', null, 'Tuỳ chọn: không ghi thẳng bảng');
reset role;

-- ---------------------------------------------------------------------------
-- Hàm đọc của chuông: kêu, tắt tiếng, loại bắt buộc
-- ---------------------------------------------------------------------------
select pg_temp.claims(pg_temp.uid('bm4'), 'aal1');
select app.notify('PH_KHONG_DONG_Y', array[pg_temp.uid('cskh4')], 'Phụ huynh không đồng ý phương án thử', null, gen_random_uuid());
select app.notify('GIAO_TICKET', array[pg_temp.uid('cskh4')], 'Bạn được giao ticket thử', null, gen_random_uuid());
create function pg_temp.item(p_res jsonb, p_kind text, p_key text) returns text language sql as
  $$ select x ->> p_key from jsonb_array_elements(p_res -> 'items') x where x ->> 'kind' = p_kind order by x ->> 'title' limit 1 $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh4'), 'aal1');
create temp table p1 as select app.notification_poll(null) as r;
select is((select jsonb_array_length(r -> 'items') from p1), 0, 'Chuông: lần hỏi đầu (không mốc) chỉ trả số, không trả dòng');
select is((select (r ->> 'unread')::int from p1), (select count(*)::int from app.notification where read_at is null), 'Chuông: số chưa đọc đúng');
create temp table p2 as select app.notification_poll(now() - interval '1 minute') as r;
select is((select pg_temp.item(r, 'GIAO_TICKET', 'play_sound') from p2), 'false', 'Chuông: đang tắt tiếng thì loại thường không kêu');
select is((select pg_temp.item(r, 'PH_KHONG_DONG_Y', 'play_sound') from p2), 'true', 'Chuông: loại bắt buộc vẫn kêu khi đang tắt tiếng');
select is((select pg_temp.item(r, 'PH_KHONG_DONG_Y', 'sound_code') from p2), 'GAP', 'Chuông: trả mã tiếng của loại');
select ok((select (r ->> 'mute_until') is not null and (r ->> 'volume')::int = 40 from p2), 'Chuông: trả âm lượng, giờ hết tắt tiếng');
select is(app.save_notification_pref(40, null) ->> 'mute_until', null, 'Tuỳ chọn: bỏ tắt tiếng');
create temp table p3 as select app.notification_poll(now() - interval '1 minute') as r;
select is((select pg_temp.item(r, 'GIAO_TICKET', 'play_sound') from p3), 'true', 'Chuông: hết tắt tiếng thì loại kêu được kêu');
select is((select pg_temp.item(r, 'GIAO_LEAD', 'play_sound') from p3), 'true', 'Chuông: «Được giao lead» kêu');
select pg_temp.claims(pg_temp.uid('sale4'), 'aal1');
select is((select jsonb_array_length(app.notification_poll(now() - interval '1 minute') -> 'items')), 0, 'Chuông: không thấy thông báo của người khác');
select set_config('request.jwt.claims', '', true);
select is(pg_temp.err($$select app.notification_poll(null)$$), 'HMT_KHONG_CO_QUYEN', 'Chuông: chưa đăng nhập thì không hỏi được');
reset role;

-- ---------------------------------------------------------------------------
-- Trigger: cơ hội, lead, ticket (dữ liệu giả ở CS4)
-- ---------------------------------------------------------------------------
select pg_temp.claims(pg_temp.uid('bm4'), 'aal1');
insert into app.parent (id, code, full_name, phone, branch_id)
values ('11111111-1106-4000-8000-000000000001', 'PH1106', 'Phụ huynh giả', '0900001106', (select id from app.branch where code = 'CS4'));
insert into app.opportunity (id, code, parent_id, branch_id, owner_id, source_type_code, source_code, channel_code)
values ('11111111-1106-4000-8000-000000000002', 'CO1106', '11111111-1106-4000-8000-000000000001', (select id from app.branch where code = 'CS4'),
        pg_temp.uid('sale4'), 'MARKETING', 'FACEBOOK_ADS', 'FACEBOOK_ADS_LEAD_FORM');
select is(pg_temp.title('sale4', 'CO_HOI_MOI'), 'Cơ hội mới CO1106: Phụ huynh giả, CS4', 'Cơ hội mới: báo người phụ trách, tiêu đề không SĐT');
select is(pg_temp.n('bm4', 'CO_HOI_MOI') + pg_temp.n('sale4b', 'CO_HOI_MOI'), 0, 'Cơ hội mới có người phụ trách: không báo cả cơ sở');
update app.opportunity set owner_id = pg_temp.uid('sale4b') where id = '11111111-1106-4000-8000-000000000002';
select is(pg_temp.n('sale4b', 'GIAO_CO_HOI'), 1, 'Giao cơ hội: báo người mới phụ trách');
update app.user_account set is_locked = true where id = pg_temp.uid('sale4b');
insert into app.opportunity (code, parent_id, branch_id, owner_id, source_type_code, source_code, channel_code)
values ('CO1106B', '11111111-1106-4000-8000-000000000001', (select id from app.branch where code = 'CS4'),
        pg_temp.uid('sale4b'), 'MARKETING', 'FACEBOOK_ADS', 'FACEBOOK_ADS_LEAD_FORM');
update app.user_account set is_locked = false where id = pg_temp.uid('sale4b');
select is(pg_temp.n('sale4', 'CO_HOI_MOI'), 2, 'Cơ hội mới, người phụ trách bị khoá: báo Tuyển sinh của cơ sở');
select is(pg_temp.n('bm4', 'CO_HOI_MOI'), 0, 'Cơ hội mới: không báo lại chính người thao tác (Trưởng cơ sở tạo)');
select is(pg_temp.n('cskh5', 'CO_HOI_MOI'), 0, 'Cơ hội mới: không báo người cơ sở khác');
-- Chat 14:42: tư vấn của chính cơ sở tự tạo cho mình thì không báo ai.
select pg_temp.claims(pg_temp.uid('sale4'), 'aal1');
insert into app.opportunity (code, parent_id, branch_id, owner_id, source_type_code, source_code, channel_code)
values ('CO1106C', '11111111-1106-4000-8000-000000000001', (select id from app.branch where code = 'CS4'),
        pg_temp.uid('sale4'), 'MARKETING', 'FACEBOOK_ADS', 'FACEBOOK_ADS_LEAD_FORM');
select is(pg_temp.n('sale4', 'CO_HOI_MOI') + pg_temp.n('sale4b', 'CO_HOI_MOI') + pg_temp.n('bm4', 'CO_HOI_MOI'), 2,
          'Cơ hội mới: Tuyển sinh của cơ sở tự tạo cho mình thì không báo ai');
-- Người không mang «Vai nhận» ở cơ sở (ví dụ người cơ sở khác nhập hộ) tự tạo cho mình: báo «Vai nhận» của cơ sở.
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
insert into app.opportunity (code, parent_id, branch_id, owner_id, source_type_code, source_code, channel_code)
values ('CO1106D', '11111111-1106-4000-8000-000000000001', (select id from app.branch where code = 'CS4'),
        pg_temp.uid('cskh5'), 'MARKETING', 'FACEBOOK_ADS', 'FACEBOOK_ADS_LEAD_FORM');
select is(array[pg_temp.n('sale4', 'CO_HOI_MOI'), pg_temp.n('sale4b', 'CO_HOI_MOI'), pg_temp.n('bm4', 'CO_HOI_MOI'), pg_temp.n('cskh5', 'CO_HOI_MOI')],
          array[3, 1, 1, 0], 'Cơ hội mới: người tạo không mang Vai nhận ở cơ sở thì báo Trưởng cơ sở và Tuyển sinh của cơ sở');
select pg_temp.claims(pg_temp.uid('bm4'), 'aal1');

insert into app.lead (id, code, parent_name, parent_phone, branch_id, owner_id, source_type_code, source_code, channel_code)
values ('11111111-1106-4000-8000-000000000003', 'LD1106', 'Phụ huynh giả', '0900001106', (select id from app.branch where code = 'CS4'),
        pg_temp.uid('sale4'), 'MARKETING', 'FACEBOOK_ADS', 'FACEBOOK_ADS_LEAD_FORM');
select is(pg_temp.n('sale4', 'GIAO_LEAD'), 0, 'Lead mới: không báo «được giao» (chỉ báo khi đổi người phụ trách)');
update app.lead set owner_id = pg_temp.uid('sale4b') where id = '11111111-1106-4000-8000-000000000003';
select is(pg_temp.title('sale4b', 'GIAO_LEAD'), 'Bạn được giao lead LD1106: Phụ huynh giả', 'Giao lead: báo người mới phụ trách');

insert into app.ticket (id, code, ticket_type, branch_id, title, description, channel_code, category_code, priority_code, response_due_at, resolve_due_at, parent_id)
values ('11111111-1106-4000-8000-000000000004', 'KN1106', 'KN', (select id from app.branch where code = 'CS4'), 'Giả', 'Giả', 'DIEN_THOAI', 'KN_01_01',
        'THUONG', now() + interval '1 hour', now() + interval '2 hours', '11111111-1106-4000-8000-000000000001');
select is(pg_temp.title_of('cskh4', 'TICKET_MOI', '11111111-1106-4000-8000-000000000004'), 'Khiếu nại mới KN1106', 'Khiếu nại mới: báo CSKH của cơ sở');
select is(pg_temp.n('cskh5', 'TICKET_MOI') + pg_temp.n('khoa', 'TICKET_MOI'), 0, 'Khiếu nại mới: không báo CSKH cơ sở khác, tài khoản khoá');
update app.ticket set assignee_id = pg_temp.uid('cskh4') where id = '11111111-1106-4000-8000-000000000004';
select is(pg_temp.title_of('cskh4', 'GIAO_TICKET', '11111111-1106-4000-8000-000000000004'), 'Bạn được giao khiếu nại KN1106', 'Giao ticket: báo người được giao');

-- Lỗi trong trigger thông báo không làm hỏng thao tác gốc.
update app.notification_kind_config set is_enabled = true where kind = 'GIAO_LEAD';
select pg_temp.sudo($$alter table app.notification add constraint tmp_1106_chan check (kind <> 'GIAO_LEAD') not valid$$);
select is(pg_temp.err($$update app.lead set owner_id = pg_temp.uid('sale4') where id = '11111111-1106-4000-8000-000000000003'$$), 'KHONG_LOI',
          'Ghi thông báo lỗi: đổi người phụ trách lead vẫn lưu');
select is((select owner_id from app.lead where id = '11111111-1106-4000-8000-000000000003'), pg_temp.uid('sale4'), 'Ghi thông báo lỗi: thao tác gốc giữ nguyên kết quả');
select pg_temp.sudo($$alter table app.notification drop constraint tmp_1106_chan$$);

-- ---------------------------------------------------------------------------
-- Kết quả duyệt (đơn hàng)
-- ---------------------------------------------------------------------------
-- Đơn giả chờ duyệt (dựng thẳng, bỏ trigger kiểm dòng đơn), người tạo Tuyển sinh CS4, tuyến Trưởng cơ sở.
set local session_replication_role = replica;
insert into app.sales_order (id, code, branch_id, parent_id, priced_on, status_code, created_by, approval_route, opportunity_id)
values ('22222222-1106-4000-8000-000000000001', 'DH1106', (select id from app.branch where code = 'CS4'), '11111111-1106-4000-8000-000000000001',
        current_date, 'DA_TRINH', pg_temp.uid('sale4'), 'TRUONG_CS', '11111111-1106-4000-8000-000000000002');
create temp table so as select id from app.sales_order where id = '22222222-1106-4000-8000-000000000001';
set local session_replication_role = origin;
select is((select count(*)::int from so), 1, 'Kết quả duyệt: dựng được một đơn chờ duyệt giả');
update app.sales_order set status_code = 'NHAP' where id = '22222222-1106-4000-8000-000000000001';
select is(pg_temp.title('sale4', 'KET_QUA_DUYET'), 'Đơn hàng DH1106 bị trả lại', 'Kết quả duyệt: trả lại báo người tạo');
update app.sales_order set status_code = 'DA_TRINH' where id = '22222222-1106-4000-8000-000000000001';
select is(pg_temp.n('sale4', 'KET_QUA_DUYET'), 1, 'Kết quả duyệt: trình lại không báo');

-- ---------------------------------------------------------------------------
-- Chuông tự sinh: chờ duyệt, lịch hẹn sắp tới, ticket sắp quá hạn
-- ---------------------------------------------------------------------------
create function pg_temp.poll(p_key text) returns jsonb language plpgsql as $$
begin
  perform pg_temp.claims(pg_temp.uid(p_key), 'aal1');
  return app.notification_poll(now() - interval '1 hour');
end $$;
create function pg_temp.reset_gen() returns void language sql security definer as $$ delete from app.notification_generate_state $$;
grant execute on all functions in schema pg_temp to public;
select pg_temp.reset_gen();
set local role authenticated;
select ok(pg_temp.poll('bm4') -> 'items' @> '[{"kind": "CHO_DUYET", "ref_kind": "DON_HANG"}]'::jsonb, 'Chờ duyệt: Trưởng cơ sở thấy đơn chờ mình duyệt');
reset role;
select is(pg_temp.n('bm4', 'CHO_DUYET'), 1, 'Chờ duyệt: một dòng cho đơn ở cấp hiện tại');
select is(pg_temp.n('bm4', 'CHO_DUYET'), 1, 'Chờ duyệt: hỏi lại không tạo thêm');
select is(pg_temp.n('sale4', 'CHO_DUYET') + pg_temp.n('cskh5', 'CHO_DUYET'), 0, 'Chờ duyệt: không báo người không có quyền duyệt, cơ sở khác');
update app.sales_order set status_code = 'DA_DUYET' where id = '22222222-1106-4000-8000-000000000001';
select ok(exists (select from app.notification where user_id = pg_temp.uid('sale4') and kind = 'KET_QUA_DUYET' and title = 'Đơn hàng DH1106 đã được duyệt')
      and pg_temp.n('sale4', 'KET_QUA_DUYET') = 2, 'Kết quả duyệt: đã duyệt báo người tạo (sau lần trả lại vẫn báo)');
select pg_temp.reset_gen();
set local role authenticated;
select pg_temp.poll('bm4');
reset role;
select is((select count(*)::int from app.notification where user_id = pg_temp.uid('bm4') and kind = 'CHO_DUYET' and read_at is null), 0,
          'Chờ duyệt: việc đã xong thì dòng chờ duyệt tự thành đã đọc');

insert into app.appointment (activity_catalog, activity_code, scheduled_at, title, owner_id, branch_id, lead_id)
values ('ACTIVITY_TYPE', 'GOI_DIEN', now() + interval '10 minutes', 'Gọi 0900001106', pg_temp.uid('sale4'), (select id from app.branch where code = 'CS4'),
        '11111111-1106-4000-8000-000000000003'),
       ('ACTIVITY_TYPE', 'GOI_DIEN', now() + interval '3 hours', 'Gọi sau', pg_temp.uid('sale4'), (select id from app.branch where code = 'CS4'),
        '11111111-1106-4000-8000-000000000003');
set local role authenticated;
select pg_temp.poll('sale4');
reset role;
select is(pg_temp.n('sale4', 'LICH_HEN_SAP_TOI'), 1, 'Lịch hẹn: chỉ báo lịch trong 15 phút tới (lịch 3 giờ nữa chưa báo)');
select ok(pg_temp.title('sale4', 'LICH_HEN_SAP_TOI') !~ '[0-9]{9}', 'Lịch hẹn: tiêu đề không chép SĐT trong nội dung lịch');
insert into app.appointment (activity_catalog, activity_code, scheduled_at, title, owner_id, branch_id, lead_id)
values ('ACTIVITY_TYPE', 'GOI_DIEN', now() + interval '5 minutes', 'Gọi gấp', pg_temp.uid('sale4'), (select id from app.branch where code = 'CS4'),
        '11111111-1106-4000-8000-000000000003');
set local role authenticated;
select pg_temp.poll('sale4');
reset role;
select is(pg_temp.n('sale4', 'LICH_HEN_SAP_TOI'), 1, 'Chuông: hỏi liền nhau trong khoảng cách tự sinh thì không quét lại');
select pg_temp.reset_gen();
set local role authenticated;
select pg_temp.poll('sale4');
reset role;
select is(pg_temp.n('sale4', 'LICH_HEN_SAP_TOI'), 2, 'Chuông: hết khoảng cách thì quét lại, báo lịch mới');
select pg_temp.reset_gen();
set local role authenticated;
select pg_temp.poll('sale4');
reset role;
select is(pg_temp.n('sale4', 'LICH_HEN_SAP_TOI'), 2, 'Lịch hẹn: mỗi lịch chỉ báo một lần');
-- Chat 14:42: lịch gắn cơ hội (không có lead) hỏi nhiều lượt vẫn một dòng, mở được cơ hội, có tên phụ huynh.
insert into app.appointment (activity_catalog, activity_code, scheduled_at, title, owner_id, branch_id, opportunity_id)
values ('ACTIVITY_TYPE', 'GOI_DIEN', now() + interval '8 minutes', 'Gọi cơ hội', pg_temp.uid('sale4'), (select id from app.branch where code = 'CS4'),
        '11111111-1106-4000-8000-000000000002');
select pg_temp.reset_gen();
set local role authenticated;
select pg_temp.poll('sale4');
reset role;
select pg_temp.reset_gen();
set local role authenticated;
select pg_temp.poll('sale4');
reset role;
select is((select count(*)::int from app.notification where user_id = pg_temp.uid('sale4') and kind = 'LICH_HEN_SAP_TOI'
             and entity_id = '11111111-1106-4000-8000-000000000002'), 1, 'Lịch hẹn gắn cơ hội: hỏi hai lượt chỉ một dòng');
select is((select entity_type from app.notification where user_id = pg_temp.uid('sale4') and kind = 'LICH_HEN_SAP_TOI'
             and entity_id = '11111111-1106-4000-8000-000000000002'), 'OPPORTUNITY', 'Lịch hẹn gắn cơ hội: mở đúng cơ hội');
select ok((select title from app.notification where user_id = pg_temp.uid('sale4') and kind = 'LICH_HEN_SAP_TOI'
             and entity_id = '11111111-1106-4000-8000-000000000002') like '%Phụ huynh giả', 'Lịch hẹn gắn cơ hội: tiêu đề có tên phụ huynh');
select is(app.notify('GIAO_LEAD', array[pg_temp.uid('cskh4')], 'Không gắn bản ghi', null, null, null, 'K:NULL'), 1, 'Khoá phụ, không gắn bản ghi: lần đầu tạo');
select is(app.notify('GIAO_LEAD', array[pg_temp.uid('cskh4')], 'Không gắn bản ghi', null, null, null, 'K:NULL'), 0,
          'Khoá phụ, không gắn bản ghi: lần sau không tạo lặp (NULL coi như bằng nhau)');

set local role authenticated;
select pg_temp.poll('cskh4');
reset role;
select ok(pg_temp.title('cskh4', 'TICKET_SAP_QUA_HAN') like 'Ticket KN1106 sắp quá hạn xử lý (%', 'Ticket sắp quá hạn: báo người được giao, kèm giờ hạn');
update app.ticket set status_code = 'DA_DONG' where id = '11111111-1106-4000-8000-000000000004';
select is(pg_temp.n('cskh5', 'TICKET_SAP_QUA_HAN'), 0, 'Ticket sắp quá hạn: không báo người không được giao');

-- ---------------------------------------------------------------------------
-- Bảng cấu hình: tên luật nhận, loại sửa được vai (Chat 13:41)
-- ---------------------------------------------------------------------------
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sale4'), 'aal1');
select is((select array_agg(x ->> 'kind' order by x ->> 'kind') from jsonb_array_elements(app.notification_kind_configs()) x where (x ->> 'roles_editable')::boolean),
          '{CO_HOI_MOI,PH_KHONG_DONG_Y,TICKET_MOI}'::text[], 'Cấu hình: chỉ 3 loại gửi theo vai sửa được «Vai nhận»');
select is((select x ->> 'recipient_rule_name' from jsonb_array_elements(app.notification_kind_configs()) x where x ->> 'kind' = 'GIAO_TICKET'),
          'Người được giao', 'Cấu hình: trả tên tiếng Việt của luật nhận');
select is((select count(*)::int from jsonb_array_elements(app.notification_kind_configs()) x where x ->> 'recipient_rule_name' is null), 0,
          'Cấu hình: loại nào cũng có tên luật nhận');

-- ---------------------------------------------------------------------------
-- Danh sách Thông báo của tôi
-- ---------------------------------------------------------------------------
select pg_temp.claims(pg_temp.uid('cskh4'), 'aal1');
create temp table l1 as select app.list_my_notifications() as r;
select is((select (r ->> 'total')::int from l1), (select count(*)::int from app.notification), 'Danh sách: đếm đúng thông báo của chính mình');
select ok((select bool_and(x ->> 'kind_name' is not null) from l1, jsonb_array_elements(r -> 'rows') x), 'Danh sách: có tên loại');
select is((select x ->> 'actor_name' from l1, jsonb_array_elements(r -> 'rows') x where x ->> 'kind' = 'GIAO_TICKET' and x ->> 'title' like '%KN1106%'),
          'Giả bm4', 'Danh sách: có tên người làm (CSKH không đọc được bảng tài khoản vẫn thấy)');
select is((select x ->> 'actor_name' from l1, jsonb_array_elements(r -> 'rows') x where x ->> 'kind' = 'TICKET_SAP_QUA_HAN'), null,
          'Danh sách: hệ thống tạo thì không có người làm');
select is((select jsonb_array_length(app.list_my_notifications(false, null, null, null, 0, 2) -> 'rows')), 2, 'Danh sách: phân trang theo số dòng');
select is((select (app.list_my_notifications(true, '{GIAO_TICKET}') ->> 'total')::int),
          (select count(*)::int from app.notification where read_at is null and kind = 'GIAO_TICKET'), 'Danh sách: lọc chưa đọc và loại');
select is((select (app.list_my_notifications(false, null, current_date - 2, current_date - 1) ->> 'total')::int), 0, 'Danh sách: lọc theo ngày');
select is(pg_temp.err($$select app.list_my_notifications(false, null, null, null, -1, 10)$$), 'HMT_THAM_SO_SAI', 'Danh sách: vị trí âm bị chặn');
select is((select jsonb_array_length(app.list_my_notifications(false, null, null, null, 0, 1000) -> 'rows')) <= 100, true,
          'Danh sách: số dòng không vượt mức tối đa');
select pg_temp.claims(pg_temp.uid('sale4b'), 'aal1');
select ok(not (app.list_my_notifications() -> 'rows' @> '[{"kind": "TICKET_MOI"}]'::jsonb), 'Danh sách: không thấy thông báo của người khác');
reset role;

select * from finish();
rollback;
