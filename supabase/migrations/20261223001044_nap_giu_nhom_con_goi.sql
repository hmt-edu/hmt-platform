-- Migration 1044 (Chat 13:46 23/12, cấp số 1044; rủi ro CAO: nạp dữ liệu Cơ hội, đổi luật nhóm con lúc nạp). Làm lại ý mig 1000 (đã bỏ,
-- chỉ ở máy) trên THÂN ĐANG CHẠY: bản 1000 chép thân import_one_opportunity của mig 936 nên sẽ đè vá ngày VN của mig 1006.
-- Quyết định: Q-149 đọc lại (QUYET-DINH-ANH, Chat 23/12): nhóm con phải đúng nghĩa của Excel. «Huỷ test» giữ L5M, «Đã test chưa có kết
-- quả» giữ L6A, không để hệ thống đổi thành L5A, L6B lúc nạp. Sau nạp, thao tác thật (tạo, nộp, chấm, huỷ phiếu; đổi giai đoạn; gộp trùng)
-- vẫn chuyển như luật 08/12. Thay câu 5 của mig 815 cho L5, L6.
-- Trước mig này: app.import_one_opportunity bỏ nhóm con L5, L6 của file (chữ vào ghi chú «Nhóm con cũ»), rồi app.import_opp_refresh_substage
-- tính theo phiếu test: cơ hội chưa có phiếu thì L5 thành L5A, L6 thành L6B (vòng 6: 212 dòng đổi).
-- Sửa:
--   (1) Hàm mới app.opp_keep_substage_without_test: cơ hội L5 hoặc L6, CHƯA có phiếu test nào (kể cả phiếu Huỷ), đang có nhóm con → giữ.
--   (2) Vá app.import_opp_refresh_substage (chỉ các hàm nạp gọi): áp (1) trước khi tính. Có phiếu thật (kể cả phiếu nạp sau) thì tính như cũ.
--   (3) Vá app.import_one_opportunity: L5, L6 giữ mã nhom_con của file khi có trong danh mục và thuộc đúng giai đoạn. Mã trống hoặc sai:
--       như cũ (hệ thống tính, chữ cũ vào ghi chú; không chặn dòng). L8 giữ như cũ: theo tiến độ đơn (mig 789), trừ L8D (mig 851).
-- Không đổi: app.refresh_opportunity_l5_substage và mọi hàm thao tác thật; lịch đêm chỉ tính L8. Không hồi tố dữ liệu đã nạp.
-- Cách vá: pg_get_functiondef trên thân đang chạy; mỗi chỗ thay phải khớp đúng một lần, không thì dừng. SQL động có chủ đích (bài học #1733).
-- Chỉ mục: không thêm (tra app.student_test theo opportunity_id đã có chỉ mục khoá ngoại). Quyền: hàm mới không cấp cho người dùng.
select set_config('hmt.migration', 'on', false);

-- (1) app.opp_keep_substage_without_test(cơ hội): true = giữ nhóm con đang có, không tính lại.
-- Ai gọi: app.import_opp_refresh_substage (nội bộ, definer). Luật Q-149 đọc lại: L5, L6 chưa có phiếu test nào mà đang có nhóm con thì giữ.
create or replace function app.opp_keep_substage_without_test(p_opportunity_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select from app.opportunity o
     where o.id = p_opportunity_id and o.stage_code in ('L5', 'L6') and o.substage_code is not null
       and not exists (select from app.student_test t where t.opportunity_id = o.id));
$$;
revoke execute on function app.opp_keep_substage_without_test(uuid) from public, anon, authenticated;

-- (2) app.import_opp_refresh_substage: thêm luật giữ ở đầu hàm.
do $$
declare
  v_fn regprocedure := 'app.import_opp_refresh_substage(uuid)'::regprocedure;
  v_def text := pg_get_functiondef(v_fn);
  v_old constant text := $o$begin
  select stage_code into v_stage from app.opportunity where id = p_opportunity_id;$o$;
  v_new constant text := $n$begin
  -- Mig 1044 (Q-149 đọc lại): L5, L6 chưa có phiếu test mà đang có nhóm con (của file nạp) thì giữ, không tính lại.
  if app.opp_keep_substage_without_test(p_opportunity_id) then
    return;
  end if;
  select stage_code into v_stage from app.opportunity where id = p_opportunity_id;$n$;
  v_n integer := (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1044: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', v_fn, v_n;
  end if;
  execute replace(v_def, v_old, v_new);
end $$;

-- (3) app.import_one_opportunity: L5, L6 giữ nhóm con hợp lệ của file; L8 như cũ.
do $$
declare
  v_fn regprocedure := 'app.import_one_opportunity(jsonb)'::regprocedure;
  v_def text := pg_get_functiondef(v_fn);
  v_old constant text := $o$  if v_stage in ('L5', 'L6', 'L8') and v_substage is distinct from 'L8D' then
    v_old_substage := app.import_text(p_row ->> 'nhom_con');
    v_substage := null;
  end if;$o$;
  v_new constant text := $n$  -- Mig 1044 (Q-149 đọc lại): L8 (trừ L8D) vẫn do hệ thống đặt theo tiến độ đơn; chữ cũ vào ghi chú.
  if v_stage = 'L8' and v_substage is distinct from 'L8D' then
    v_old_substage := app.import_text(p_row ->> 'nhom_con');
    v_substage := null;
  -- Mig 1044: L5, L6 giữ mã nhóm con của file khi có trong danh mục và thuộc đúng giai đoạn (L5M «Huỷ test», L6A «chưa có kết quả»).
  -- Mã sai thì như cũ: hệ thống tính, chữ cũ vào ghi chú, không chặn dòng. Mã trống: hệ thống tính như cũ.
  elsif v_stage in ('L5', 'L6') and v_substage is not null and not exists (
          select from app.catalog_item c join app.catalog_item s on s.id = c.parent_id
           where c.catalog_code = 'OPP_SUBSTAGE' and c.code = v_substage and c.is_active
             and s.catalog_code = 'OPP_STAGE' and s.code = v_stage) then
    v_old_substage := app.import_text(p_row ->> 'nhom_con');
    v_substage := null;
  end if;$n$;
  v_n integer := (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1044: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', v_fn, v_n;
  end if;
  execute replace(v_def, v_old, v_new);
end $$;

select set_config('hmt.migration', '', false);
