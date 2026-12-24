-- Mig 1072: thẻ M12 «Tiềm năng tháng sau» tính app.bckd_e_due, app.bckd_e_renew, app.bckd_e_tickets một lần cho cả phạm vi.
-- Kết quả phải y hệt bản mig 918 (gọi app.bckd_e_potential cho cả phạm vi và cho từng cơ sở). Bản cũ chép vào pg_temp để so.
-- Dữ liệu: seed của CI. Thử cả hai nhánh tỉ lệ (của cơ sở, của hệ thống) bằng cách đổi bc_min_sample.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- Bản mig 918 của app.bckd_e_m12 (mốc so).
create function pg_temp.m12_cu(p_tier text, p_to date, p_branches uuid[]) returns jsonb language plpgsql stable as $$
declare
  v_b uuid := case when p_tier = 'T2' then p_branches[1] end;
  v_p jsonb := app.bckd_e_potential(p_branches, p_to);
  v_pct numeric := app.bckd_pct((v_p ->> 'value')::numeric, nullif((v_p ->> 'target')::numeric, 0));
begin
  return app.bckd_e_pack(p_tier, (v_p ->> 'value')::numeric, null, null,
           app.bckd_rate_status(v_pct, null::integer, app.get_setting_int('bc_pace_good_pct', v_b), app.get_setting_int('bc_pace_warn_pct', v_b), true, v_b),
           (select jsonb_agg(app.bckd_e_potential(array[b], p_to) || jsonb_build_object('branch_id', b)) from unnest(p_branches) b),
           null, '{}', null,
           jsonb_build_object('target', (v_p ->> 'target')::numeric, 'detail', v_p - 'value' - 'target'));
end $$;

-- Bản mig 918 của app.bckd_e_m09 (mốc so): hai lần app.bckd_e_due.
create function pg_temp.m09_cu(p_tier text, p_to date, p_branches uuid[]) returns jsonb language plpgsql stable as $$
declare
  v_m date := date_trunc('month', p_to)::date;
  v_next date := (date_trunc('month', p_to) + interval '1 month')::date;
  v_cur jsonb;
  v_nx jsonb;
begin
  select jsonb_object_agg(coalesce(d.branch_id::text, 'TONG'), to_jsonb(d) - 'branch_id') into v_cur from app.bckd_e_due(p_branches, v_m) d;
  select jsonb_object_agg(coalesce(d.branch_id::text, 'TONG'), to_jsonb(d) - 'branch_id') into v_nx from app.bckd_e_due(p_branches, v_next) d;
  return app.bckd_e_pack(
    p_tier,
    (select coalesce(sum(x::bigint), 0) from jsonb_each_text(coalesce(v_cur -> 'TONG', '{}')) as j (k, x)),
    null, null, null,
    (select jsonb_agg(jsonb_build_object('branch_id', b, 'this_month', v_cur -> b::text, 'next_month', v_nx -> b::text))
       from unnest(p_branches) b),
    null, '{}', null,
    jsonb_build_object('month', v_m, 'this_month', v_cur -> 'TONG', 'next_month_start', v_next, 'next_month', v_nx -> 'TONG'));
end $$;

create temp table b as select array(select id from app.branch order by code) as a;
create temp table m as
  select (g + interval '1 month - 1 day')::date as d from generate_series(date '2026-01-01', date '2026-12-01', interval '1 month') g;

-- Đếm số tháng mà bản mới khác bản cũ (T1 cả phạm vi, T2 từng cơ sở).
create function pg_temp.khac() returns bigint language sql stable as $$
  select count(*) from m
   where app.bckd_e_m12('T1', m.d, (select a from b)) is distinct from pg_temp.m12_cu('T1', m.d, (select a from b))
      or exists (select from unnest((select a from b)) x
                  where app.bckd_e_m12('T2', m.d, array[x]) is distinct from pg_temp.m12_cu('T2', m.d, array[x])) $$;

select is(pg_temp.khac(), 0::bigint, 'Mig 1072: M12 y hệt bản cũ ở 12 tháng, T1 và T2 từng cơ sở (tham số mẫu mặc định)');

-- M09 và hàm đếm nhiều tháng.
select is((select count(*) from m
            where app.bckd_e_m09('T1', m.d, (select a from b)) is distinct from pg_temp.m09_cu('T1', m.d, (select a from b))
               or exists (select from unnest((select a from b)) x
                           where app.bckd_e_m09('T2', m.d, array[x]) is distinct from pg_temp.m09_cu('T2', m.d, array[x]))),
          0::bigint, 'Mig 1072: M09 y hệt bản cũ ở 12 tháng, T1 và T2 từng cơ sở');
select is((select count(*) from m, lateral (select date_trunc('month', m.d)::date as mo) z
            where (select coalesce(jsonb_agg(to_jsonb(dm.*) - 'month' order by dm.branch_id nulls first), '[]')
                     from app.bckd_e_due_months((select a from b), array[z.mo]) dm)
                  is distinct from
                  (select coalesce(jsonb_agg(to_jsonb(de.*) order by de.branch_id nulls first), '[]')
                     from app.bckd_e_due((select a from b), z.mo) de)),
          0::bigint, 'Mig 1072: bckd_e_due_months một tháng y hệt bckd_e_due (từng cơ sở và dòng tổng)');
select is((select count(*) from app.bckd_e_due_months((select a from b), array[date '2031-01-01']) dm where dm.branch_id is null and dm.chot = 0
             and dm.lost = 0 and dm.stopped = 0 and dm.open_cnt = 0 and dm.no_ticket = 0),
          1::bigint, 'Mig 1072 chặn: tháng không có phiếu vẫn có dòng tổng, mọi số là 0');
select ok(not has_function_privilege('authenticated', 'app.bckd_e_due_months(uuid[], date[])', 'execute'),
          'Mig 1072: authenticated không gọi thẳng được bckd_e_due_months');

-- Nhánh tỉ lệ hệ thống: mẫu tối thiểu rất lớn thì mọi cơ sở dùng tỉ lệ hệ thống.
update app.setting_def set value = '1000' where key = 'bc_min_sample'; -- allow-number: mức trần của tham số, ép nhánh tỉ lệ hệ thống
select is(pg_temp.khac(), 0::bigint, 'Mig 1072: M12 y hệt bản cũ khi mọi cơ sở dùng tỉ lệ hệ thống');
select ok((select bool_and(e ->> 'note' = 'DUNG_TI_LE_HE_THONG')
             from jsonb_array_elements(app.bckd_e_m12('T1', date '2026-12-31', (select a from b)) -> 'by_branch') e),
          'Mig 1072: mẫu nhỏ hơn bc_min_sample thì từng cơ sở ghi chú dùng tỉ lệ hệ thống');

-- Nhánh tỉ lệ của cơ sở: mẫu tối thiểu ở mức sàn.
update app.setting_def set value = '1' where key = 'bc_min_sample'; -- allow-number: mức sàn của tham số
select is(pg_temp.khac(), 0::bigint, 'Mig 1072: M12 y hệt bản cũ khi mẫu tối thiểu là mức sàn');

-- Khuôn: T1 có by_branch đủ cơ sở theo thứ tự phạm vi.
select is((select array_agg((e ->> 'branch_id')::uuid order by o)
             from jsonb_array_elements(app.bckd_e_m12('T1', date '2026-12-31', (select a from b)) -> 'by_branch') with ordinality as x(e, o)),
          (select a from b), 'Mig 1072: by_branch đủ mọi cơ sở, đúng thứ tự phạm vi');

select ok(not has_function_privilege('authenticated', 'app.bckd_e_m12(text, date, uuid[])', 'execute'),
          'Mig 1072: authenticated không gọi thẳng được hàm con');

select * from finish();
rollback;
