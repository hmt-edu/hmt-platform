-- Migration 785: quà tặng theo mức 5–95%. Chính sách hệ thống QUA_TANG_MUC; trigger ép biên [5, 95], bước 5 ở dòng ưu đãi của báo giá và đơn
-- (INSERT và UPDATE đổi mức); mức tính vào trần như ưu đãi thường (không phải dòng tặng); dòng cũ giữ nguyên. Dữ liệu giả.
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
grant execute on all functions in schema pg_temp to public;

-- Chính sách hệ thống.
select results_eq($$select kind, max_value, fixed_value, requires_approval, is_gift, is_flexible, min_value, step_value, is_active,
                           package_type_codes = '{}'::text[] from app.discount_policy where code = 'QUA_TANG_MUC'$$,
                  $$values ('PERCENT', 95.00::numeric, false, false, false, false, 5.00::numeric, 5.00::numeric, true, true)$$,
                  'QUA_TANG_MUC: giảm %, nhập tay, tối đa 95, nhỏ nhất 5, bước 5, không cần duyệt, không phải Tặng, mọi loại gói');
select is((select count(*)::int from app.discount_policy where min_value is not null or step_value is not null), 1, 'Chỉ chính sách mới có min/step; các chính sách khác giữ null (hành vi cũ)');
select is(pg_temp.err($$update app.discount_policy set min_value = 99 where code = 'QUA_TANG_MUC'$$), '23514', 'Ràng buộc cột: min_value không quá max_value');
select is(pg_temp.err($$update app.discount_policy set step_value = 0 where code = 'QUA_TANG_MUC'$$), '23514', 'Ràng buộc cột: step_value phải lớn hơn 0');
select is(pg_temp.err($$update app.discount_policy set min_value = 0 where code = 'QUA_TANG_MUC'$$), '23514', 'Ràng buộc cột: min_value phải lớn hơn 0');

-- Hàm tính giá không đổi: mức quà TÍNH VÀO trần (percent), không vào phần Tặng (gift_policy_percent).
create temp table pol as select id from app.discount_policy where code = 'QUA_TANG_MUC';
grant select on pol to public;
select is((app.price_apply_discounts(1, 'LC', null, current_date, jsonb_build_array(jsonb_build_object('policy_id', (select id from pol), 'value', 50)))
           ->> 'percent')::numeric, 50::numeric, 'Mức 50% tính vào tổng ưu đãi (trần 20%)');
select is((app.price_apply_discounts(1, 'LC', null, current_date, jsonb_build_array(jsonb_build_object('policy_id', (select id from pol), 'value', 50)))
           ->> 'gift_policy_percent')::numeric, 0::numeric, 'Mức 50% KHÔNG vào phần chính sách Tặng (không như dòng tặng 100%)');
select is(pg_temp.err($$select app.price_apply_discounts(1, 'LC', null, current_date, jsonb_build_array(jsonb_build_object('policy_id', (select id from pol), 'value', 100)))$$),
          'HMT_CHIET_KHAU_VUOT_MUC', 'Mức 100 không đi đường QUA_TANG_MUC (100% là chính sách Tặng)');

-- Dòng ưu đãi: bỏ khoá ngoại và các trigger khác (trong giao dịch này, rollback cuối bài), chỉ giữ trigger ép biên.
do $$ declare r record; t text; begin
  foreach t in array array['quotation_line_discount', 'sales_order_line_discount'] loop
    for r in select conname from pg_constraint where conrelid = ('app.' || t)::regclass and contype = 'f' loop
      execute format('alter table app.%I drop constraint %I', t, r.conname);
    end loop;
    execute format('alter table app.%I disable trigger user', t);
    execute format('alter table app.%I enable trigger %I', t, t || '_range');
  end loop;
end $$;
create function pg_temp.ins(p_table text, p_value numeric) returns uuid language plpgsql as $$
declare v_id uuid;
begin
  execute format('insert into app.%I (line_id, branch_id, policy_id, policy_code, policy_name, kind, applied_value) select gen_random_uuid(), gen_random_uuid(), id, %L, %L, %L, %s from pol returning id',
                 p_table, 'QUA_TANG_MUC', 'Quà tặng theo mức', 'PERCENT', p_value) into v_id;
  return v_id;
end $$;
grant execute on all functions in schema pg_temp to public;

-- Biên, ở cả báo giá và đơn: 5 và 95 đạt; 0, 4, 96, 100, 7 (không chia hết 5), 5,5 bị chặn.
select is(pg_temp.err($$select pg_temp.ins('quotation_line_discount', 5)$$), null, 'Báo giá: mức 5 đạt');
select is(pg_temp.err($$select pg_temp.ins('quotation_line_discount', 95)$$), null, 'Báo giá: mức 95 đạt');
select is(pg_temp.err($$select pg_temp.ins('sales_order_line_discount', 5)$$), null, 'Đơn: mức 5 đạt');
select is(pg_temp.err($$select pg_temp.ins('sales_order_line_discount', 95)$$), null, 'Đơn: mức 95 đạt');
select is(pg_temp.err($$select pg_temp.ins('quotation_line_discount', 50)$$), null, 'Báo giá: mức 50 đạt');
select is(pg_temp.err($$select pg_temp.ins('sales_order_line_discount', 50)$$), null, 'Đơn: mức 50 đạt');
select is(pg_temp.err($$select pg_temp.ins('quotation_line_discount', 4)$$), 'HMT_QUA_TANG_MUC_SAI', 'Báo giá: mức 4 bị chặn');
select is(pg_temp.err($$select pg_temp.ins('quotation_line_discount', 96)$$), 'HMT_QUA_TANG_MUC_SAI', 'Báo giá: mức 96 bị chặn');
select is(pg_temp.err($$select pg_temp.ins('quotation_line_discount', 100)$$), 'HMT_QUA_TANG_MUC_SAI', 'Báo giá: mức 100 bị chặn (đi đường chính sách Tặng)');
select is(pg_temp.err($$select pg_temp.ins('quotation_line_discount', 7)$$), 'HMT_QUA_TANG_MUC_SAI', 'Báo giá: mức 7 (không chia hết 5) bị chặn');
select is(pg_temp.err($$select pg_temp.ins('quotation_line_discount', 5.5)$$), 'HMT_QUA_TANG_MUC_SAI', 'Báo giá: mức 5,5 bị chặn');
select is(pg_temp.err($$select pg_temp.ins('sales_order_line_discount', 4)$$), 'HMT_QUA_TANG_MUC_SAI', 'Đơn: mức 4 bị chặn');
select is(pg_temp.err($$select pg_temp.ins('sales_order_line_discount', 96)$$), 'HMT_QUA_TANG_MUC_SAI', 'Đơn: mức 96 bị chặn');
select is(pg_temp.err($$select pg_temp.ins('sales_order_line_discount', 100)$$), 'HMT_QUA_TANG_MUC_SAI', 'Đơn: mức 100 bị chặn');
select is(pg_temp.err($$select pg_temp.ins('sales_order_line_discount', 7)$$), 'HMT_QUA_TANG_MUC_SAI', 'Đơn: mức 7 bị chặn');
select is(pg_temp.err($$select pg_temp.ins('sales_order_line_discount', 0.01)$$), 'HMT_QUA_TANG_MUC_SAI', 'Đơn: mức 0,01 bị chặn (dưới mức nhỏ nhất)');
select is(pg_temp.err($$select pg_temp.ins('sales_order_line_discount', 0)$$), '23514', 'Đơn: mức 0 chặn bởi ràng buộc cột applied_value > 0 (trước khi tới ép biên)');

-- UPDATE (đơn Nháp sửa mức): 50 → 55 đạt; 50 → 7 và 50 → 100 bị chặn; đổi cột khác không bị kiểm lại.
create temp table u as select pg_temp.ins('sales_order_line_discount', 50) as oid, pg_temp.ins('quotation_line_discount', 50) as qid;
grant select on u to public;
select is(pg_temp.err($$update app.sales_order_line_discount set applied_value = 55 where id = (select oid from u)$$), null, 'Đơn: sửa 50 → 55 đạt');
select is(pg_temp.err($$update app.sales_order_line_discount set applied_value = 7 where id = (select oid from u)$$), 'HMT_QUA_TANG_MUC_SAI', 'Đơn: sửa 55 → 7 bị chặn');
select is(pg_temp.err($$update app.sales_order_line_discount set applied_value = 100 where id = (select oid from u)$$), 'HMT_QUA_TANG_MUC_SAI', 'Đơn: sửa → 100 qua đường quà theo mức bị chặn');
select is(pg_temp.err($$update app.quotation_line_discount set applied_value = 7 where id = (select qid from u)$$), 'HMT_QUA_TANG_MUC_SAI', 'Báo giá: sửa 50 → 7 bị chặn');
select is((select applied_value from app.sales_order_line_discount where id = (select oid from u)), 55.00::numeric, 'Sửa bị chặn thì mức giữ nguyên (55)');

-- Dòng cũ giữ nguyên: dòng có mức lệch bước (viết lúc nạp, cờ migration) không bị kiểm khi chỉ đổi cột khác.
select set_config('hmt.migration', 'on', true);
create temp table old_row as select pg_temp.ins('sales_order_line_discount', 7) as id;
grant select on old_row to public;
select set_config('hmt.migration', '', true);
select is(pg_temp.err($$update app.sales_order_line_discount set requires_approval = true where id = (select id from old_row)$$), null, 'Dòng cũ mức 7: đổi cột khác không bị kiểm lại');
select is((select applied_value from app.sales_order_line_discount where id = (select id from old_row)), 7.00::numeric, 'Dòng cũ giữ nguyên mức 7');

-- Chính sách khác không bị ép biên (hành vi cũ): mức 7 trên chính sách không có min/step đạt.
insert into app.discount_policy (code, name, kind, max_value, fixed_value, requires_approval, valid_from)
  values ('E785_THUONG', 'Giảm thường 785', 'PERCENT', 20, false, false, date '2026-01-01');
select is(pg_temp.err($$insert into app.sales_order_line_discount (line_id, branch_id, policy_id, policy_code, policy_name, kind, applied_value)
  select gen_random_uuid(), gen_random_uuid(), id, 'E785_THUONG', 'Giảm thường 785', 'PERCENT', 7 from app.discount_policy where code = 'E785_THUONG'$$), null,
  'Chính sách thường: mức 7 vẫn đạt (không ép biên)');

-- Chạy migration lần hai: không nhân đôi chính sách.
select is((select count(*)::int from app.discount_policy where code = 'QUA_TANG_MUC'), 1, 'Chỉ một chính sách QUA_TANG_MUC (on conflict do nothing)');
select ok(not has_function_privilege('authenticated', 'app.tg_line_discount_range()', 'execute'), 'Hàm trigger không cấp cho người dùng đăng nhập');

select * from finish();
rollback;
