-- Mig 1119 (Code D, 26/12/2026; Chat 10:20 OK đề xuất 10:19; MỨC CAO vì chạm hàm tính số báo cáo, số liệu KHÔNG đổi).
-- Lỗi: màn Tổng quan công ty (BC-11) tải chậm (Tester đo staging 25/12: lần đầu ~12 giây, tải lại ~5 giây). Đếm theo hàm trên DB local dữ liệu giả lớn:
--   (1) app.bckd_cohort_rows: CTE opp chỉ dùng một chỗ nên Postgres gộp vào lateral, tính lại cho từng cặp cơ sở × kỳ
--       (bckd_cohort_period gọi 88.860 lần cho một lần report_cohort).
--   (2) app.bckd_ts có SET search_path nên không gộp được vào câu: gọi lại từng dòng ở điều kiện ngày (hơn 60.000 lần), và điều kiện tính từng
--       dòng thì không dùng được chỉ mục ngày. Sáu hàm: bckd_cohort, bckd_cohort_reach, bckd_kq_raw, bckd_orders, bckd_sale_staff_test, bckd_tested.
--   (3) app.bckd_kq_raw, khối L8D: mỗi cơ hội chạy hai câu con min(changed_at) trên lịch sử giai đoạn.
--   (4) Màn gọi app.get_setting_numeric 10 lần (10 lượt HTTP) cho tham số ngưỡng.
-- Sửa (không đổi kết quả):
--   (1) opp as materialized: tính một lần.
--   (2) app.bckd_ts(x) thành (select app.bckd_ts(x)): tính một lần mỗi câu (initplan), so sánh ngày dùng được chỉ mục.
--   (3) L8D: ngày L8D sớm nhất gom một lần theo cơ hội (group by) rồi nối với cơ hội; cùng điều kiện, cùng ranh giới [p_from, p_to + 1).
--   (4) Hàm mới app.get_settings_numeric(p_keys text[]): một lần gọi trả {khoá: giá trị chung}; CHỈ khoá module BAO_CAO kiểu INT, NUMERIC,
--       khoá khác thì báo HMT_KHONG_CO_QUYEN (không dùng hàm này để đọc tham số ngoài báo cáo).
-- Đo local (seed-lon, seed-lon-lop-buoi, seed-lon-phieu-thu; Admin; tháng này so kỳ trước; nhanh nhất 3 lần): KET_QUA 259 → 43 ms; cohort NGAY 363 → 81,
-- TUAN 460 → 115, THANG 1108 → 262; TUYEN_SINH, TAI_TUC, LOP không đổi. Kết quả trước/sau giống hệt (bài pgTAP 1119 so từng lời gọi).
-- Cách sửa: vá trên THÂN ĐANG CHẠY (pg_get_functiondef), mỗi chỗ thay phải khớp ĐÚNG số lần đã đếm, không thì dừng. SQL động có chủ đích: execute thân
-- hàm đã thay, không có dữ liệu người dùng. Bản đang chạy: bckd_cohort_rows, bckd_cohort, bckd_cohort_reach, bckd_kq_raw, bckd_orders, bckd_tested,
-- bckd_sale_staff_test theo bản thay cả hàm mới nhất trên main 26/12 (đọc bằng pg_get_functiondef trên DB đã chạy đủ migration tới 1118).
-- Chỉ mục: không thêm; (2) giúp chỉ mục ngày sẵn có được dùng.
select set_config('hmt.migration', 'on', false);

drop function if exists pg_temp.patch_fn(regprocedure, text, text, integer);
create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text, p_times integer) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> p_times then
    raise exception 'Mig 1119: % chỗ thay «%» khớp % lần (phải đúng %): thân hàm đã khác, xem lại', p_fn, p_old, v_n, p_times;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- (1) Cohort: opp tính một lần.
select pg_temp.patch_fn('app.bckd_cohort_rows(uuid[],text,text,date,integer,integer,date)'::regprocedure,
  '  opp as (', '  opp as materialized (', 1);

-- (3) L8D: vá TRƯỚC (2) vì chuỗi gốc còn app.bckd_ts(...) chưa bọc.
select pg_temp.patch_fn('app.bckd_kq_raw(date,date,uuid[])'::regprocedure,
  $o$  from app.opportunity o2
              where o2.branch_id = any (p_branches) and o2.record_status = 'DANG_DUNG' and not o2.is_demo
                and (select min(h.changed_at) from app.opportunity_stage_history h
                      where h.opportunity_id = o2.id and h.to_substage = 'L8D') >= app.bckd_ts(p_from)
                and (select min(h.changed_at) from app.opportunity_stage_history h
                      where h.opportunity_id = o2.id and h.to_substage = 'L8D') < app.bckd_ts(p_to + 1)$o$,
  $n$  from (select h.opportunity_id, min(h.changed_at) as at from app.opportunity_stage_history h -- Mig 1119: gom một lần
                      where h.to_substage = 'L8D' group by h.opportunity_id) f
               join app.opportunity o2 on o2.id = f.opportunity_id
              where o2.branch_id = any (p_branches) and o2.record_status = 'DANG_DUNG' and not o2.is_demo
                and f.at >= app.bckd_ts(p_from) and f.at < app.bckd_ts(p_to + 1)$n$, 1);

-- (2) Mốc giờ tính một lần mỗi câu. Số lần khớp đếm trên thân đang chạy (sau (3) với bckd_kq_raw).
select pg_temp.patch_fn(f.fn, 'app.bckd_ts(p_from)', '(select app.bckd_ts(p_from))', f.n)
  from (values ('app.bckd_cohort(date,date,uuid[],boolean)'::regprocedure, 1),
               ('app.bckd_cohort_reach(date,date,uuid[],text)'::regprocedure, 1),
               ('app.bckd_kq_raw(date,date,uuid[])'::regprocedure, 1),
               ('app.bckd_orders(date,date,uuid[])'::regprocedure, 2),
               ('app.bckd_sale_staff_test(date,date,uuid[])'::regprocedure, 1),
               ('app.bckd_tested(date,date,uuid[])'::regprocedure, 2)) as f(fn, n);
select pg_temp.patch_fn(f.fn, 'app.bckd_ts(p_to + 1)', '(select app.bckd_ts(p_to + 1))', f.n)
  from (values ('app.bckd_cohort(date,date,uuid[],boolean)'::regprocedure, 1),
               ('app.bckd_cohort_reach(date,date,uuid[],text)'::regprocedure, 1),
               ('app.bckd_kq_raw(date,date,uuid[])'::regprocedure, 1),
               ('app.bckd_orders(date,date,uuid[])'::regprocedure, 2),
               ('app.bckd_sale_staff_test(date,date,uuid[])'::regprocedure, 1),
               ('app.bckd_tested(date,date,uuid[])'::regprocedure, 2)) as f(fn, n);

drop function pg_temp.patch_fn(regprocedure, text, text, integer);

-- (4) Đọc gộp tham số ngưỡng báo cáo.
-- app.get_settings_numeric(p_keys): làm gì: trả jsonb {khoá: giá trị chung dạng số} cho các khoá xin (giá trị chung, như get_setting_numeric(khoá)
-- không truyền cơ sở). Ai gọi: nhân viên (luật đọc tham số của app.get_setting: không phải nhân viên thì chặn).
-- Luật: chỉ khoá module BAO_CAO, kiểu INT hoặc NUMERIC; khoá khác (kể cả khoá không có) thì báo HMT_KHONG_CO_QUYEN, không trả gì.
create or replace function app.get_settings_numeric(p_keys text[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_bad text;
begin
  -- Luật: chỉ nhân viên đọc tham số báo cáo (cùng luật app.get_setting).
  if auth.uid() is null or not app.is_staff() then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền đọc tham số này.');
  end if;
  -- Luật: chỉ khoá báo cáo kiểu số; một khoá ngoài danh sách là chặn cả lần gọi.
  select k into v_bad
    from unnest(coalesce(p_keys, '{}')) as k
   where not exists (select from app.setting_def d where d.key = k and d.module = 'BAO_CAO' and d.value_type in ('INT', 'NUMERIC'))
   limit 1;
  if v_bad is not null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền đọc tham số này.');
  end if;
  return coalesce((select jsonb_object_agg(k, app.get_setting(k, null)::numeric)
                     from (select distinct k from unnest(p_keys) as k) x), '{}'::jsonb);
end;
$$;
comment on function app.get_settings_numeric(text[]) is
  'Mig 1119: giá trị chung của nhiều tham số báo cáo (module BAO_CAO, kiểu số) trong một lần gọi; khoá khác bị chặn.';
revoke execute on function app.get_settings_numeric(text[]) from public, anon;
grant execute on function app.get_settings_numeric(text[]) to authenticated;

select set_config('hmt.migration', '', false);
