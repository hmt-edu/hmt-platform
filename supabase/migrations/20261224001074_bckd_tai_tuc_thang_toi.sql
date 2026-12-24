-- Migration 1074 (code-b, 24/12/2026; Chat 09:39 cấp số; anh yêu cầu 09:37, BC-2): chuỗi tỉ lệ tái tục thêm hai tháng TỚI (T+1, T+2) để xem
-- tái tục sớm. Anh đã duyệt giao diện «Tái tục T+2» (thư Chat 09:56, bản mẫu HOP-THU/BAN-MAU-BAO-CAO-24-12.html).
-- Luật (thư Chat 09:39):
--   • Hai tháng sau tháng của ngày cuối kỳ (p_to) trả ở khoá riêng «series_future» (chuỗi 12 tháng «series» giữ nguyên), CHỈ khi tháng đó còn ở tương lai (sau tháng hiện tại,
--     giờ Việt Nam). Tháng đã qua và tháng hiện tại giữ luật cũ (app.bckd_e_renew_months: phiếu kết thúc trong tháng, Chốt ÷ (Chốt + Mất)).
--   • Tháng tương lai: tử = phiếu đến hạn tháng đó ĐÃ CHỐT sớm; mẫu = mọi em đến lượt tháng đó, gồm em chưa có phiếu
--     (cùng cách đếm chỉ số 9 «Phiếu đến lượt», app.bckd_e_due: Chốt, Mất/Quá hạn, Đang mở, Chưa có phiếu).
--     Phiếu dừng học (L5 lý do DUNG_HOC, Q-84) KHÔNG vào mẫu, như luật cũ: em đã dừng thì không còn đến lượt tái tục.
--   • Mỗi điểm tương lai trả riêng: chot (số đã chốt), due (số đến lượt), future = true; value = Chốt ÷ Đến lượt (%), n = due.
-- Áp cho: M10 tỉ lệ tái tục (app.bckd_e_m10, bản mig 967) và chuỗi theo cơ sở của T1 (app.bckd_t1_renew_series, bản mig 929).
-- Hàm mới app.bckd_e_renew_future (nội bộ, thu quyền như các hàm con khác). Các hàm khác không đổi.
-- VÁ TRÊN THÂN ĐANG CHẠY (pg_get_functiondef): mỗi chỗ thay khớp đúng 1 lần, không khớp thì dừng; SQL động vì lý do này.
-- Chỉ mục: không thêm. app.bckd_e_due đã dùng các chỉ mục của mig 929 (upsale_ticket theo cơ sở, enrollment_class, class_session).

select set_config('hmt.migration', 'on', false);

-- (1) Hai tháng tới. Làm gì: số đã chốt và số đến lượt của tháng p_to + 1, + 2 còn ở tương lai, theo cơ sở và tổng (branch_id null).
-- Ai gọi: app.bckd_e_m10, app.bckd_t1_renew_series (nội bộ). k = 12, 13 (nối sau k 0..11 của app.bckd_e_months).
create or replace function app.bckd_e_renew_future(p_branches uuid[], p_to date)
returns table (k integer, m date, branch_id uuid, chot bigint, due bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with mo as (
    select 11 + i as k, (date_trunc('month', p_to::timestamp) + make_interval(months => i))::date as m -- allow-number: nối sau k 0..11 của chuỗi 12 tháng
      from generate_series(1, 2) i -- allow-number: hai tháng tới (T+1, T+2), anh yêu cầu 09:37
  )
  select mo.k, mo.m, d.branch_id, d.chot,
         -- Mẫu: mọi em đến lượt (Chốt, Mất/Quá hạn, Đang mở, Chưa có phiếu); dừng học không tính (Q-84).
         d.chot + d.lost + d.open_cnt + d.no_ticket
    from mo
    cross join lateral app.bckd_e_due(p_branches, mo.m) d
   -- Luật: chỉ tháng còn ở tương lai (sau tháng hiện tại, giờ Việt Nam).
   where mo.m > date_trunc('month', (now() at time zone 'Asia/Ho_Chi_Minh'))::date;
$$;
revoke all on function app.bckd_e_renew_future(uuid[], date) from public, anon, authenticated;

drop function if exists pg_temp.patch_fn(regprocedure, text[]);
create function pg_temp.patch_fn(p_fn regprocedure, p_pairs text[]) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int;
begin
  for i in 1 .. array_length(p_pairs, 1) / 2 loop -- allow-number: mảng xếp cặp (chữ cũ, chữ mới)
    v_n := (length(v_def) - length(replace(v_def, p_pairs[2 * i - 1], ''))) / length(p_pairs[2 * i - 1]); -- allow-number: chữ cũ ở vị trí lẻ
    if v_n <> 1 then
      raise exception 'Mig 1074: % chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, i, v_n;
    end if;
    v_def := replace(v_def, p_pairs[2 * i - 1], p_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  execute v_def;
end $f$;

-- (2) M10: hai điểm tương lai (tổng các cơ sở đang xem) ở khoá riêng «series_future»; «series» 12 tháng giữ nguyên (màn, bài cũ đọc 12 điểm).
select pg_temp.patch_fn('app.bckd_e_m10(text,date,date,date,date,uuid[])'::regprocedure, array[
  $o1$jsonb_build_object('partial', coalesce(v_partial, 0)));$o1$,
  $n1$jsonb_build_object('partial', coalesce(v_partial, 0),
             -- Mig 1074 (BC-2): hai tháng tới, tử = đã chốt sớm, mẫu = mọi em đến lượt; trả riêng chot, due, future.
             'series_future', coalesce((
               select jsonb_agg(jsonb_build_object('month', f.m, 'value', app.bckd_pct(f.chot, f.due), 'n', f.due,
                                                   'chot', f.chot, 'due', f.due, 'future', true) order by f.k)
                 from app.bckd_e_renew_future(p_branches, p_to) f where f.branch_id is null), '[]'::jsonb)));$n1$]);

-- (3) Chuỗi theo cơ sở của T1: hai tháng tới tính MỘT lần (CTE), mỗi cơ sở thêm khoá «series_future» cạnh «series».
select pg_temp.patch_fn('app.bckd_t1_renew_series(date,uuid[])'::regprocedure, array[
  $o2$       r as (select x.k, x.m, x.branch_id, x.chot, x.lost from app.bckd_e_renew_months(p_branches, p_to) x where x.branch_id is not null)$o2$,
  $n2$       r as (select x.k, x.m, x.branch_id, x.chot, x.lost from app.bckd_e_renew_months(p_branches, p_to) x where x.branch_id is not null),
       -- Mig 1074 (BC-2): hai tháng tới theo cơ sở, tính một lần.
       fu as materialized (select * from app.bckd_e_renew_future(p_branches, p_to) x where x.branch_id is not null)$n2$,
  $o3$             from mo left join r on r.k = mo.k and r.branch_id = b.id))), '{}'::jsonb)$o3$,
  $n3$             from mo left join r on r.k = mo.k and r.branch_id = b.id),
           'series_future', coalesce((select jsonb_agg(jsonb_build_object('month', f.m, 'value', app.bckd_pct(f.chot, f.due), 'n', f.due,
                                                                          'chot', f.chot, 'due', f.due, 'future', true) order by f.k)
                                        from fu f where f.branch_id = b.id), '[]'::jsonb))), '{}'::jsonb)$n3$]);

drop function pg_temp.patch_fn(regprocedure, text[]);

select set_config('hmt.migration', '', false);
