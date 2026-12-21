-- 12.1 (mig 910): lịch sử giai đoạn cơ hội, đổ lại từ nhật ký thao tác, view «đã từng đạt Lk». Dữ liệu giả.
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
-- Đổi giai đoạn trực tiếp (bỏ qua luật chỉ đi tới bằng cờ migration) để dựng ca rơi nhánh L3 sau L6.
create function pg_temp.move(p_code text, p_stage text, p_sub text default null) returns void language plpgsql security definer as $$
begin
  perform set_config('hmt.migration', 'on', true);
  update app.opportunity set stage_code = p_stage, substage_code = p_sub where code = p_code;
  perform set_config('hmt.migration', '', true);
end $$;
create function pg_temp.backfill() returns integer language plpgsql security definer as $$
begin return app.backfill_opportunity_stage_history(); end $$;
create function pg_temp.hcount(p_code text) returns integer language sql security definer as $$
  select count(*)::integer from app.opportunity_stage_history h join app.opportunity o on o.id = h.opportunity_id where o.code = p_code $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable as $$ select id from app.branch where code = p_code $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('sale5'), ('sale4');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@ls910.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@ls910.hoamatoan.invalid', pg_temp.cs(case u.key when 'sale5' then 'CS5' else 'CS4' end), false from u;
insert into app.user_role (user_id, role_code) select id, 'SALES' from u;

-- Phụ huynh và cơ hội giả: CO910A (CS5), CO910B (CS4).
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH910A', 'Phụ huynh giả 910', '0900910001', pg_temp.cs('CS5'))$$);
select pg_temp.sudo($$insert into app.opportunity (code, parent_id, branch_id, owner_id, source_type_code, source_code)
  values ('CO910A', (select id from app.parent where code = 'PH910A'), pg_temp.cs('CS5'), pg_temp.uid('sale5'), 'MARKETING', 'FACEBOOK_ADS'),
         ('CO910B', (select id from app.parent where code = 'PH910A'), pg_temp.cs('CS4'), pg_temp.uid('sale4'), 'MARKETING', 'FACEBOOK_ADS')$$);

-- ================= Ghi lịch sử =================
select is(pg_temp.hcount('CO910A'), 1, 'Lịch sử: tạo cơ hội ghi một dòng «tạo»');
select ok((select h.from_stage is null and h.to_stage = 'L1' and h.source = 'TAO' and h.changed_at = o.created_at
             from app.opportunity_stage_history h join app.opportunity o on o.id = h.opportunity_id where o.code = 'CO910A'),
          'Lịch sử: dòng tạo có giai đoạn lúc tạo và changed_at = created_at');

select pg_temp.move('CO910A', 'L4', 'L4A');
select is(pg_temp.hcount('CO910A'), 2, 'Lịch sử: đổi giai đoạn ghi thêm một dòng');
select ok((select h.from_stage = 'L1' and h.to_stage = 'L4' and h.to_substage = 'L4A' and h.source = 'DOI'
             from app.opportunity_stage_history h join app.opportunity o on o.id = h.opportunity_id
            where o.code = 'CO910A' order by h.id desc limit 1),
          'Lịch sử: dòng đổi ghi giai đoạn, nhóm con cũ và mới');
select pg_temp.move('CO910A', 'L4', 'L4B');
select is(pg_temp.hcount('CO910A'), 3, 'Lịch sử: chỉ đổi nhóm con cũng ghi một dòng');
select pg_temp.sudo($$update app.opportunity set need = 'Nhu cầu giả 910' where code = 'CO910A'$$);
select is(pg_temp.hcount('CO910A'), 3, 'Lịch sử: sửa cột khác không ghi lịch sử');

-- ================= Đã từng đạt Lk =================
select pg_temp.move('CO910A', 'L6');
select pg_temp.move('CO910A', 'L3');
select ok((select max_stage = 'L6' and current_stage = 'L3' and reached_l4_at is not null and reached_l5_at is not null
                  and reached_l6_at is not null and reached_l7_at is null and reached_l8_at is null
             from report.opportunity_reached r join app.opportunity o on o.id = r.opportunity_id where o.code = 'CO910A'),
          'Đã đạt: lên L6 rồi rơi về L3 vẫn tính đã đạt L6 (và L4, L5 đi qua); chưa đạt L7, L8');
select ok((select reached_l5_at = reached_l6_at
             from report.opportunity_reached r join app.opportunity o on o.id = r.opportunity_id where o.code = 'CO910A'),
          'Đã đạt: nhảy thẳng L4 → L6 thì ngày đạt L5 = ngày đạt L6 (đường chuẩn)');
select ok((select max_stage = 'L1' and reached_l4_at is null
             from report.opportunity_reached r join app.opportunity o on o.id = r.opportunity_id where o.code = 'CO910B'),
          'Đã đạt: cơ hội mới ở L1 chưa đạt mốc nào');

-- ================= Cơ hội nạp: đổi giai đoạn trong giao dịch nạp tính tại ngày gốc =================
-- Như hàm nạp: đặt ngày gốc, chèn với imported_at = giờ nạp (now()), rồi nâng giai đoạn trong cùng giao dịch.
create function pg_temp.import_like(p_code text) returns void language plpgsql security definer as $$
begin
  perform set_config('app.import_created_at', '2026-09-15 00:00:00+07', true);
  insert into app.opportunity (code, parent_id, branch_id, owner_id, source_type_code, source_code, imported_at)
  values (p_code, (select id from app.parent where code = 'PH910A'), pg_temp.cs('CS5'), pg_temp.uid('sale5'), 'MARKETING', 'FACEBOOK_ADS', now());
  perform set_config('app.import_created_at', '', true);
  perform pg_temp.move(p_code, 'L6');
end $$;
grant execute on all functions in schema pg_temp to public;
select pg_temp.import_like('CO910N');
select ok((select bool_and(h.changed_at = timestamptz '2026-09-15 00:00:00+07') and count(*) = 2
             from app.opportunity_stage_history h join app.opportunity o on o.id = h.opportunity_id where o.code = 'CO910N'),
          'Cơ hội nạp: dòng tạo và lần nâng giai đoạn lúc nạp đều tính tại ngày gốc');
select is((select reached_l6_at from report.opportunity_reached r join app.opportunity o on o.id = r.opportunity_id where o.code = 'CO910N'),
          timestamptz '2026-09-15 00:00:00+07', 'Cơ hội nạp: mốc đã đạt L6 là ngày gốc, không phải ngày nạp');

-- ================= Không sửa, không xoá =================
select is(pg_temp.err($$select pg_temp.sudo('update app.opportunity_stage_history set to_stage = ''L8''')$$), 'HMT_LICH_SU_KHONG_SUA',
          'Không sửa: sửa dòng lịch sử bị chặn');
select is(pg_temp.err($$select pg_temp.sudo('delete from app.opportunity_stage_history')$$), 'HMT_LICH_SU_KHONG_SUA',
          'Không xoá: xoá dòng lịch sử bị chặn');

-- ================= Đổ lại từ nhật ký =================
-- Dựng cơ hội «cũ» chưa có lịch sử: tắt trigger lịch sử lúc tạo và đổi giai đoạn (nhật ký thao tác vẫn ghi).
select pg_temp.sudo($$alter table app.opportunity disable trigger opportunity_stage_history$$);
select pg_temp.sudo($$insert into app.opportunity (code, parent_id, branch_id, owner_id, source_type_code, source_code)
  values ('CO910C', (select id from app.parent where code = 'PH910A'), pg_temp.cs('CS5'), pg_temp.uid('sale5'), 'MARKETING', 'FACEBOOK_ADS')$$);
select pg_temp.move('CO910C', 'L4', 'L4A');
select pg_temp.sudo($$update app.opportunity set branch_id = pg_temp.cs('CS4') where code = 'CO910C'$$);
select pg_temp.move('CO910C', 'L5');
select pg_temp.import_like('CO910M');
select pg_temp.sudo($$alter table app.opportunity enable trigger opportunity_stage_history$$);
select is(pg_temp.hcount('CO910C'), 0, 'Đổ lại: dựng được cơ hội chưa có lịch sử');

select ok(pg_temp.backfill() >= 5, 'Đổ lại: thêm dòng cho cơ hội chưa có lịch sử');
select is(pg_temp.hcount('CO910C'), 3, 'Đổ lại: một dòng tạo + một dòng mỗi lần đổi trong nhật ký');
select ok((select h.to_stage = 'L1' and h.from_stage is null and h.changed_at = o.created_at
             from app.opportunity_stage_history h join app.opportunity o on o.id = h.opportunity_id
            where o.code = 'CO910C' order by h.changed_at, h.id limit 1),
          'Đổ lại: giai đoạn lúc tạo lấy giá trị cũ của lần đổi đầu tiên, tại created_at');
select ok((select h.from_stage = 'L4' and h.to_stage = 'L5' and h.from_substage = 'L4A' and h.to_substage is null and h.audit_log_id is not null
             from app.opportunity_stage_history h join app.opportunity o on o.id = h.opportunity_id
            where o.code = 'CO910C' order by h.changed_at desc, h.id desc limit 1),
          'Đổ lại: dòng đổi giữ từ/đến và trỏ về dòng nhật ký');
select ok((select bool_and(h.changed_at = timestamptz '2026-09-15 00:00:00+07') and count(*) = 2
             from app.opportunity_stage_history h join app.opportunity o on o.id = h.opportunity_id where o.code = 'CO910M'),
          'Đổ lại: cơ hội nạp, lần nâng giai đoạn lúc nạp tính tại ngày gốc');
select ok((select array_agg(b.code order by h.changed_at, h.id) = array['CS5', 'CS5', 'CS4']
             from app.opportunity_stage_history h join app.opportunity o on o.id = h.opportunity_id join app.branch b on b.id = h.branch_id
            where o.code = 'CO910C'),
          'Đổ lại: cơ sở mỗi dòng là cơ sở lúc đó (chuyển CS5 sang CS4 trước khi lên L5)');
select is(pg_temp.hcount('CO910A'), 5, 'Đổ lại: cơ hội đã có lịch sử không bị thêm');
select is(pg_temp.backfill(), 0, 'Đổ lại: chạy lần hai không thêm dòng nào (không nhân đôi)');
select is(pg_temp.hcount('CO910C'), 3, 'Đổ lại: chạy lần hai số dòng giữ nguyên');

-- ================= Công cụ dọn dữ liệu cơ sở (staging) =================
select is((select action || '/' || phase from app.purge_scope where table_name = 'app.opportunity_stage_history'::regclass), 'XOA/1',
          'Dọn cơ sở: bảng lịch sử đã phân loại XOA (không làm hỏng xem trước của công cụ dọn)');
select is((select confdeltype::text from pg_constraint where conname = 'opportunity_stage_history_opportunity_id_fkey'), 'c',
          'Dọn cơ sở: xoá cơ hội (chỉ công cụ dọn) kéo theo lịch sử của nó');
select is(pg_temp.err($$select pg_temp.sudo('delete from app.opportunity_stage_history where true')$$), 'HMT_LICH_SU_KHONG_SUA',
          'Dọn cơ sở: ngoài công cụ dọn, xoá lịch sử vẫn bị chặn');

-- ================= RLS theo cơ sở =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sale5'), 'aal2');
select ok((select count(*) from app.opportunity_stage_history h join app.opportunity o on o.id = h.opportunity_id where o.code = 'CO910A') > 0,
          'RLS: Sale CS5 đọc được lịch sử cơ hội CS5');
select is((select count(*)::integer from app.opportunity_stage_history h
            where h.branch_id = pg_temp.cs('CS4')), 0,
          'RLS: Sale CS5 không đọc được lịch sử cơ hội CS4');
select is((select count(*)::integer from report.opportunity_reached where branch_id = pg_temp.cs('CS4')), 0,
          'RLS: view đã đạt cũng không lộ cơ hội CS4 cho Sale CS5');
select is(pg_temp.err($$insert into app.opportunity_stage_history (opportunity_id, branch_id, to_stage, changed_at, source)
  values ((select id from app.opportunity where code = 'CO910A'), pg_temp.cs('CS5'), 'L8', now(), 'DOI')$$), '42501',
          'RLS: người dùng không tự ghi lịch sử được');
select pg_temp.claims(pg_temp.uid('sale4'), 'aal2');
select ok((select count(*) from report.opportunity_reached where branch_id = pg_temp.cs('CS4')) > 0,
          'RLS: Sale CS4 đọc được cơ hội CS4 ở view đã đạt');
reset role;

select * from finish();
rollback;
