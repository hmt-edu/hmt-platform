-- Mig 1077 (Chat 09:39, 09:56 24/12): BC-1 báo cáo Thu nợ. Số khớp màn Công nợ, tuổi nợ, nhân viên, nợ thu được, thu đúng hạn, quyền.
-- Dữ liệu giả. So theo phần chênh trước/sau khi thêm đơn giả (cơ sở có thể có sẵn đơn mẫu). Ngày tính theo hôm nay (giờ Việt Nam).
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

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale77'), ('ke77'), ('gv77');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t1077.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@t1077.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('sale77', 'SALES'), ('ke77', 'ACCOUNTANT'), ('gv77', 'TEACHER')) as v (key, role) on v.key = u.key;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs5() returns uuid language sql stable security definer as $$ select id from app.branch where code = 'CS5' $$;
create function pg_temp.today() returns date language sql stable as $$ select (now() at time zone 'Asia/Ho_Chi_Minh')::date $$;
grant execute on all functions in schema pg_temp to public;

create temp table r (k text primary key, j jsonb);
grant all on r to public;
create function pg_temp.n(p_k text, p_path text[]) returns bigint language sql stable as
  $$ select coalesce((select (j #>> p_path)::bigint from r where k = p_k), 0) $$;
create function pg_temp.d(p_path text[]) returns bigint language sql stable as
  $$ select pg_temp.n('sau', p_path) - pg_temp.n('truoc', p_path) $$;
create function pg_temp.band(p_k text, p_band text) returns bigint language sql stable as
  $$ select coalesce((select (a ->> 'owed')::bigint from r, jsonb_array_elements(j -> 'aging') a where k = p_k and a ->> 'band' = p_band), 0) $$;
create function pg_temp.staff(p_k text, p_name text) returns jsonb language sql stable as
  $$ select s from r, jsonb_array_elements(j -> 'by_staff') s where k = p_k and s ->> 'staff_name' = p_name $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
insert into r select 'truoc', app.report_debt('T2', pg_temp.cs5());
insert into r select 'cn_truoc', jsonb_build_object('owed_sum', app.list_receivables(jsonb_build_object('branch_id', pg_temp.cs5())) -> 'owed_sum');
reset role;

-- Đơn giả (dựng như bài 122: tắt trigger để không phải đi đủ luồng đơn). Hôm nay = T.
--   DH-1077-A (sale77): 4 đợt 1.000.000, hạn T-70, T-40, T-10, T+5. Thu 1.500.000 ngày T-75, 200.000 ngày T.
--     → đợt 1 đủ (đúng hạn), đợt 2: 500.000 đúng hạn + 200.000 trễ (nợ thu được hôm nay), còn 300.000 (40 ngày, nhóm 31–60);
--       đợt 3 còn 1.000.000 (10 ngày, nhóm 1–30), đợt 4 còn 1.000.000 (chưa đến hạn).
--   DH-1077-B (ke77 tạo, phiếu tái tục do sale77 phụ trách): 1 đợt 400.000 hạn T-90, chưa thu (nhóm trên 60).
--   DH-1077-C (sale77): Nháp: không tính (như Công nợ).
--   DH-1077-D (sale77): 1 đợt 1.000.000 hạn T-60. Thu 1.000.000 ngày T-40, đảo khoản đó, thu lại 1.000.000 ngày T
--     → hết nợ; nợ thu được chỉ 1.000.000 (hôm nay), không tính hai lần (Tester 10:36, Chat 11:00).
--   DH-1077-E (sale77): 1 đợt 500.000 hạn T+10. Cấn số dư 400.000 ngày T-5 (không phiếu thu, mig 454), thu phiếu 100.000 ngày T
--     → hết nợ, chưa đến hạn nên không là nợ thu được; tổng phần chia = số đã thu (Ra soát 11:13, Chat 11:15).
create function pg_temp.seed() returns void language plpgsql security definer as $$
declare v_p uuid; v_o record; v_r uuid;
begin
  set local session_replication_role = 'replica';
  insert into app.parent (code, full_name, phone, branch_id) values ('PH1077', 'Phụ huynh giả 1077', '0900107701', pg_temp.cs5()) returning id into v_p;
  insert into app.student (code, parent_id, full_name, birth_year, branch_id) values ('HS1077', v_p, 'Em Giả 1077', 2014, pg_temp.cs5());
  for v_o in select * from (values ('DH-1077-A', 'DA_DUYET', 4000000, 'sale77'), ('DH-1077-B', 'DA_DUYET', 400000, 'ke77'),
                                   ('DH-1077-C', 'NHAP', 900000, 'sale77'), ('DH-1077-D', 'DA_DUYET', 1000000, 'sale77'),
                                   ('DH-1077-E', 'DA_DUYET', 500000, 'sale77')) as t (code, st, total, who) loop
    insert into app.sales_order (code, branch_id, renewal_ticket_id, parent_id, status_code, priced_on, total_amount, created_by)
    values (v_o.code, pg_temp.cs5(), gen_random_uuid(), v_p, v_o.st, pg_temp.today(), v_o.total, pg_temp.uid(v_o.who));
  end loop;
  -- Phiếu tái tục của đơn B có người phụ trách (khoá ngoại không kiểm ở chế độ replica).
  insert into app.upsale_ticket (id, code, branch_id, student_id, parent_id, class_id, origin_code, owner_id)
  select o.renewal_ticket_id, 'TT-1077-B', o.branch_id, gen_random_uuid(), v_p, gen_random_uuid(), 'TAY', pg_temp.uid('sale77')
    from app.sales_order o where o.code = 'DH-1077-B';
  insert into app.sales_order_line (order_id, branch_id, line_no, student_id, package_id, package_code, package_name, package_type_code,
                                    delivery_mode_code, unit_code, quantity, unit_price, gross_amount, line_total)
  select o.id, o.branch_id, 1, (select id from app.student where code = 'HS1077'), p.id, p.code, p.name, 'GIO', 'OFF', 'GIO', 10, 100000, 1000000, 1000000
    from app.sales_order o, (select * from app.sales_package order by code limit 1) p where o.code like 'DH-1077-%';
  insert into app.sales_order_installment (order_id, branch_id, seq, due_days, amount, due_date)
  select o.id, o.branch_id, t.seq, 0, t.amount, pg_temp.today() + t.shift
    from app.sales_order o join (values ('DH-1077-E', 1, 500000, 10), ('DH-1077-D', 1, 1000000, -60), ('DH-1077-A', 1, 1000000, -70), ('DH-1077-A', 2, 1000000, -40), ('DH-1077-A', 3, 1000000, -10),
                                        ('DH-1077-A', 4, 1000000, 5), ('DH-1077-B', 1, 400000, -90), ('DH-1077-C', 1, 900000, -50))
      as t (code, seq, amount, shift) on t.code = o.code;
  for v_o in select * from (values ('KTV-1077-1', 1500000, -75), ('KTV-1077-2', 200000, 0)) as t (code, amount, shift) loop
    insert into app.receipt (code, order_id, parent_id, branch_id, collect_branch_id, status_code, amount, payment_method_code, paid_on)
    select 'PT-' || v_o.code, o.id, o.parent_id, o.branch_id, o.branch_id, 'DA_DUYET', v_o.amount, 'TIEN_MAT', pg_temp.today() + v_o.shift
      from app.sales_order o where o.code = 'DH-1077-A' returning id into v_r;
    insert into app.money_in (code, receipt_id, order_id, parent_id, branch_id, amount, created_at)
    select v_o.code, v_r, o.id, o.parent_id, o.branch_id, v_o.amount, now() from app.sales_order o where o.code = 'DH-1077-A';
  end loop;
  -- Đơn D: thu, đảo trọn khoản (mig 180: khoản âm không phiếu thu, trỏ về khoản gốc), thu lại.
  for v_o in select * from (values ('KTV-1077-3', 1000000, -40), ('KTV-1077-5', 1000000, 0)) as t (code, amount, shift) loop
    insert into app.receipt (code, order_id, parent_id, branch_id, collect_branch_id, status_code, amount, payment_method_code, paid_on)
    select 'PT-' || v_o.code, o.id, o.parent_id, o.branch_id, o.branch_id, 'DA_DUYET', v_o.amount, 'TIEN_MAT', pg_temp.today() + v_o.shift
      from app.sales_order o where o.code = 'DH-1077-D' returning id into v_r;
    insert into app.money_in (code, receipt_id, order_id, parent_id, branch_id, amount, created_at)
    select v_o.code, v_r, o.id, o.parent_id, o.branch_id, v_o.amount, now() from app.sales_order o where o.code = 'DH-1077-D';
  end loop;
  insert into app.money_in (code, receipt_id, order_id, parent_id, branch_id, amount, created_at, reversal_of, reason_code)
  select 'KTV-1077-4', null, o.id, o.parent_id, o.branch_id, -1000000, now(), (select id from app.money_in where code = 'KTV-1077-3'), 'NHAP_SAI_SO_TIEN'
    from app.sales_order o where o.code = 'DH-1077-D';
  -- Đơn E: cấn số dư (dòng sổ âm DUNG_CHO_DON + khoản tiền vào không phiếu, như app.apply_balance_to_order) rồi thu phiếu.
  insert into app.customer_balance_entry (parent_id, branch_id, entry_type, amount, entry_date, source_ref, note)
  select o.parent_id, o.branch_id, 'DUNG_CHO_DON', -400000, pg_temp.today() - 5, 'KTV-1077-6', 'Cấn vào đơn DH-1077-E'
    from app.sales_order o where o.code = 'DH-1077-E' returning id into v_r;
  insert into app.money_in (code, receipt_id, balance_entry_id, order_id, parent_id, branch_id, amount, created_at)
  select 'KTV-1077-6', null, v_r, o.id, o.parent_id, o.branch_id, 400000, now() from app.sales_order o where o.code = 'DH-1077-E';
  insert into app.receipt (code, order_id, parent_id, branch_id, collect_branch_id, status_code, amount, payment_method_code, paid_on)
  select 'PT-KTV-1077-7', o.id, o.parent_id, o.branch_id, o.branch_id, 'DA_DUYET', 100000, 'TIEN_MAT', pg_temp.today()
    from app.sales_order o where o.code = 'DH-1077-E' returning id into v_r;
  insert into app.money_in (code, receipt_id, order_id, parent_id, branch_id, amount, created_at)
  select 'KTV-1077-7', v_r, o.id, o.parent_id, o.branch_id, 100000, now() from app.sales_order o where o.code = 'DH-1077-E';
  set local session_replication_role = 'origin';
end $$;
select pg_temp.seed();

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
insert into r select 'sau', app.report_debt('T2', pg_temp.cs5());
insert into r select 'cn_sau', jsonb_build_object('owed_sum', app.list_receivables(jsonb_build_object('branch_id', pg_temp.cs5())) -> 'owed_sum');

-- Luật N1: khớp màn Công nợ.
select is(pg_temp.n('sau', '{totals,owed}'), pg_temp.n('cn_sau', '{owed_sum}'), 'Còn phải thu bằng tổng còn nợ của màn Công nợ (cùng cơ sở)');
select is(pg_temp.n('truoc', '{totals,owed}'), pg_temp.n('cn_truoc', '{owed_sum}'), 'Khớp màn Công nợ cả trước khi thêm đơn');
select is(pg_temp.d('{totals,owed}'), 2700000::bigint, 'Còn phải thu tăng 2.300.000 (đơn A) + 400.000 (đơn B); đơn Nháp không tính');
select is(pg_temp.d('{totals,overdue}'), 1700000::bigint, 'Quá hạn: 300.000 + 1.000.000 + 400.000');
-- Luật N2: tuổi nợ.
select is(pg_temp.band('sau', 'CHUA_DEN_HAN') - pg_temp.band('truoc', 'CHUA_DEN_HAN'), 1000000::bigint, 'Chưa đến hạn: đợt 4 đơn A');
select is(pg_temp.band('sau', 'MOC_1') - pg_temp.band('truoc', 'MOC_1'), 1000000::bigint, 'Quá hạn 1–30 ngày: đợt 3 đơn A (10 ngày)');
select is(pg_temp.band('sau', 'MOC_2') - pg_temp.band('truoc', 'MOC_2'), 300000::bigint, 'Quá hạn 31–60 ngày: phần còn của đợt 2 (40 ngày)');
select is(pg_temp.band('sau', 'TREN_MOC_2') - pg_temp.band('truoc', 'TREN_MOC_2'), 400000::bigint, 'Quá hạn trên 60 ngày: đơn B (90 ngày)');
select is((select sum((a ->> 'owed')::bigint)::bigint from r, jsonb_array_elements(j -> 'aging') a where k = 'sau'), pg_temp.n('sau', '{totals,owed}'),
  'Bốn nhóm tuổi nợ cộng đúng bằng còn phải thu');
-- Luật N3: theo người phụ trách đơn, trống thì người tạo.
select is((pg_temp.staff('sau', 'Giả sale77') ->> 'owed')::bigint, 2700000::bigint,
  'Phụ trách: đơn A không có người phụ trách nên lấy người tạo; đơn B theo người phụ trách phiếu tái tục (2.300.000 + 400.000)');
select is((pg_temp.staff('sau', 'Giả sale77') -> 'bands' ->> 'TREN_MOC_2')::bigint, 400000::bigint, 'Nợ trên 60 ngày của đơn B về người phụ trách');
select is(pg_temp.staff('sau', 'Giả ke77'), null, 'Người tạo đơn B không giữ nợ khi đơn có người phụ trách');
-- Luật N4: nợ thu được = phần tiền vào rơi vào đợt đã quá hạn lúc thu.
select is(pg_temp.d('{totals,collected}'), 1200000::bigint, 'Nợ thu được tháng này: 200.000 (đơn A, đợt 2) + 1.000.000 thu lại hôm nay (đơn D)');
select is((select (c ->> 'amount')::bigint from r, jsonb_array_elements(j -> 'collected_months') c where k = 'sau' and (c ->> 'month')::date = date_trunc('month', pg_temp.today())::date)
          - (select (c ->> 'amount')::bigint from r, jsonb_array_elements(j -> 'collected_months') c where k = 'truoc' and (c ->> 'month')::date = date_trunc('month', pg_temp.today())::date),
          1200000::bigint, 'Chuỗi tháng: tháng này cộng đúng 1.200.000');
select is(jsonb_array_length((select j -> 'collected_months' from r where k = 'sau')), app.get_setting_int('debt_report_months')::int, 'Chuỗi đủ số tháng theo tham số');
reset role;
select is((select sum(amount)::bigint from app.debt_payment_slices(array[pg_temp.cs5()]) s join app.sales_order o on o.id = s.order_id
            where o.code = 'DH-1077-A' and s.seq = 2 and s.paid_on <= s.due_date), 500000::bigint,
  'Chia tiền theo thứ tự đợt: 1.500.000 thu sớm đủ đợt 1, 500.000 vào đợt 2 (đúng hạn)');
select is((select sum(amount)::bigint from app.debt_payment_slices(array[pg_temp.cs5()]) s join app.sales_order o on o.id = s.order_id
            where o.code = 'DH-1077-A' and s.due_date < s.paid_on), 200000::bigint, 'Khoản thu hôm nay rơi vào đợt 2, là thu nợ quá hạn');
select is((select sum(amount)::bigint from app.debt_payment_slices(array[pg_temp.cs5()]) s join app.sales_order o on o.id = s.order_id
            where o.code = 'DH-1077-D'), 1000000::bigint, 'Thu, đảo, thu lại: chỉ tính khoản thu lại, không tính hai lần');
select is((select sum(amount)::bigint from app.debt_payment_slices(array[pg_temp.cs5()]) s join app.sales_order o on o.id = s.order_id
            where o.code = 'DH-1077-D' and s.paid_on = pg_temp.today()), 1000000::bigint, 'Khoản thu lại tính vào ngày thu lại');
select is((select sum(i.due_amount - i.paid_amount)::bigint from app.debt_installments(array[pg_temp.cs5()]) i join app.sales_order o on o.id = i.order_id
            where o.code = 'DH-1077-D'), 0::bigint, 'Đơn D đã hết nợ (khớp Công nợ: 1.000.000 − 1.000.000 + 1.000.000)');
select is((select sum(amount)::bigint from app.debt_payment_slices(array[pg_temp.cs5()]) s join app.sales_order o on o.id = s.order_id
            where o.code = 'DH-1077-E'),
          (select sum(i.paid_amount)::bigint from app.debt_installments(array[pg_temp.cs5()]) i join app.sales_order o on o.id = i.order_id
            where o.code = 'DH-1077-E'),
  'Cấn số dư vào đơn: tổng phần chia bằng số đã thu của đơn (khớp Công nợ)');
select is((select sum(amount)::bigint from app.debt_payment_slices(array[pg_temp.cs5()]) s join app.sales_order o on o.id = s.order_id
            where o.code = 'DH-1077-E' and s.paid_on = pg_temp.today() - 5), 400000::bigint,
  'Khoản cấn số dư (không phiếu thu) lấy ngày của dòng sổ số dư');
set local role authenticated;
-- Luật N5: thu đúng hạn là tỉ lệ 0..1 hoặc trống khi tháng không có đợt đến hạn.
select ok((select j #>> '{totals,ontime_rate}' from r where k = 'sau') is null
          or (select (j #>> '{totals,ontime_rate}')::numeric between 0 and 1 from r where k = 'sau'), 'Thu đúng hạn là tỉ lệ 0–1 hoặc trống');
-- Luật N7: khoản cần gọi trước sắp quá hạn lâu nhất trước, không quá số dòng tham số.
select ok(jsonb_array_length((select j -> 'top_overdue' from r where k = 'sau')) <= app.get_setting_int('debt_report_top_rows'), 'Không quá số khoản theo tham số');
select ok((select bool_and(x.d1 >= x.d2) from (
            select (t ->> 'overdue_days')::int as d1, lead((t ->> 'overdue_days')::int) over (order by o) as d2
              from r, jsonb_array_elements(j -> 'top_overdue') with ordinality as e(t, o) where k = 'sau') x where x.d2 is not null) is not false,
  'Khoản cần gọi trước sắp quá hạn lâu nhất trước');
select is(jsonb_array_length((select j -> 'by_branch' from r where k = 'sau')), 1, 'Chi tiết cơ sở: một cơ sở');

-- Quyền và đầu vào bị chặn.
select throws_like($$select app.report_debt('T2', null)$$, '%Chọn một cơ sở%', 'Chặn: Chi tiết cơ sở phải chọn cơ sở');
select throws_like($$select app.report_debt('T9', null)$$, '%Loại báo cáo không hợp lệ%', 'Chặn: tầng sai');
select pg_temp.claims(pg_temp.uid('gv77'), 'aal2');
select throws_like(format($$select app.report_debt('T2', %L)$$, pg_temp.cs5()), '%không có quyền%', 'Chặn: giáo viên không xem báo cáo Thu nợ');

select * from finish();
rollback;
