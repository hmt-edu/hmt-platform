-- Mig 1097 (Chat 17:33 24/12 cấp số; anh chốt Q-191 cách (a); mức CAO: nạp dữ liệu, tiền đầu kỳ, hoàn phí).
-- Bối cảnh Q-191: em không có ở file Học phí mà có ở file doanh thu là em đã đóng tiền, chưa xếp lớp: nạp «Chờ xếp lớp», file không có giờ.
-- Trước: hàm nạp ghi danh đòi đủ ba cột giờ (trống là HMT_NAP_THIEU_COT) và chặn «còn tiền mà giờ còn lại 0» (HMT_NAP_TIEN_KHONG_GIO).
-- Luật (chỉ đổi luật 08/12 23:49 ở đúng điểm này; tiền vẫn KHÔNG gộp vào thu thừa của Số dư):
--   L1 Ghi danh Chờ xếp lớp để trống CẢ BA cột gio_du_kien, gio_da_hoc, gio_con_lai: nạp được, ghi 0 giờ, bật cờ giờ chưa rõ
--      (app.legacy_enrollment_check.hours_unknown, mig 1069), cảnh báo «[GIO_CHUA_RO]». Trống một hai cột vẫn LỖI như cũ.
--   L2 Ghi danh Chờ xếp lớp còn học phí dư mà giờ còn lại 0 (trống hoặc ghi 0): nạp được, đơn đầu kỳ 0 giờ, tiền = học phí còn dư,
--      bật cờ giờ chưa rõ, cảnh báo «[TIEN_CHO_GIO]». Tình trạng khác vẫn HMT_NAP_TIEN_KHONG_GIO.
--   L3 Dòng đơn: số lượng 0 chỉ cho dòng đơn đầu kỳ (opening_amount có giá trị); dòng bán thường vẫn phải > 0.
--   L4 Hoàn học phí (đã chặn ở mig 1069), Dừng học, Chuyển phí (app.compute_stop_balance) khoá khi giờ chưa rõ: HMT_GIO_CHUA_RO.
--   L6 (Q-192, anh OK 17:43, thay Q-143): giờ còn lại ÂM ở file không còn là lỗi HMT_NAP_GIO_AM. Nạp với sổ giờ 0, bật cờ giờ chưa rõ
--      («Cần kiểm giờ»), cảnh báo «[GIO_AM]», lưu số của file vào app.legacy_enrollment_check.file_hours_left (cột mới, chỉ nhân viên có
--      quyền duyệt điểm danh đọc qua RLS; không hàm nào của cổng học tập, phụ huynh trả cột này). Luật R-V2-32 vẫn kiểm trên số của file.
--      Còn học phí dư mà giờ âm: đơn đầu kỳ 0 giờ như L2 (Kế toán sửa tiền, cơ sở Điều chỉnh giờ theo Q-192).
--   L5 (Chat 17:45, thay L4 của mig 1069): Điều chỉnh giờ KHÔNG tự tắt cờ nữa (Q-192 cho cộng tạm 1–2 buổi khi chưa kiểm xong).
--   L7 Cờ chỉ tắt khi bấm «Đã kiểm giờ» (app.mark_enrollment_hours_checked, hàm mới): chốt giờ đầu kỳ = DAU_KY + mọi DIEU_CHINH tới lúc
--      bấm; có đơn đầu kỳ thì số giờ của dòng = số chốt (đơn giá đầu kỳ = tiền ÷ giờ); số chốt <= 0 mà có đơn đầu kỳ thì chặn.
--   L8 Dừng học, Chuyển phí của ghi danh có đơn đầu kỳ tính giờ đã mua theo số giờ của dòng đơn đầu kỳ (cùng cơ số với Hoàn học phí);
--      phép chia cho số giờ dòng đơn dùng nullif. Ghi danh thường (dòng bán) không đổi.
-- Cách sửa: hàm nạp và compute_stop_balance vá trên THÂN ĐANG CHẠY (pg_get_functiondef), mỗi chỗ thay khớp đúng một lần, không thì dừng
--   (bài học #1733). SQL động có chủ đích: execute thân hàm đã thay, không có dữ liệu người dùng.
--   app.import_one_enrollment_one: bản 997, vá 1069. app.compute_stop_balance: bản 814. compute_refund: bản 814, vá 1069. Trigger Điều chỉnh giờ tắt cờ (mig 1069): bỏ.
-- Chỉ mục: không thêm (đọc theo khoá có sẵn: enrollment.order_line_id, legacy_enrollment_check.enrollment_id unique).
select set_config('hmt.migration', 'on', false);

-- L6: số giờ còn lại đúng như file cũ (có thể âm).
alter table app.legacy_enrollment_check add column file_hours_left numeric(6, 2);
comment on column app.legacy_enrollment_check.file_hours_left is
  'Giờ còn lại đúng như file cũ (mig 1097, Q-192), có thể âm; null khi file để trống. Sổ giờ ghi 0 khi âm. Chỉ nhân viên đọc (RLS bảng).';

-- L3: dòng đơn đầu kỳ được 0 giờ.
alter table app.sales_order_line drop constraint sales_order_line_quantity_check;
alter table app.sales_order_line add constraint sales_order_line_quantity_check
  check (quantity > 0 or (quantity = 0 and opening_amount is not null));

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1097: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- L1, L2: app.import_one_enrollment_one.
select pg_temp.patch_fn('app.import_one_enrollment_one(jsonb)'::regprocedure,
  $o$  v_end date;
$o$,
  $n$  v_end date;
  v_hours_unknown boolean := false;
  v_file_left numeric;
$n$);
select pg_temp.patch_fn('app.import_one_enrollment_one(jsonb)'::regprocedure,
  $o$  v_planned := app.import_num(p_row, 'gio_du_kien');
  v_studied := app.import_num(p_row, 'gio_da_hoc');
  v_remaining := app.import_num(p_row, 'gio_con_lai');
$o$,
  $n$  -- Mig 1097 (L1, Q-191 a): Chờ xếp lớp để trống cả ba cột giờ thì ghi 0 giờ, bật cờ giờ chưa rõ; trống một hai cột vẫn lỗi như cũ.
  if v_status = 'CHO_XEP_LOP' and app.import_txt(p_row, 'gio_du_kien') is null and app.import_txt(p_row, 'gio_da_hoc') is null
     and app.import_txt(p_row, 'gio_con_lai') is null then
    v_planned := 0;
    v_studied := 0;
    v_remaining := 0;
    v_hours_unknown := true;
    v_warnings := v_warnings || to_jsonb('Cần xem: Chờ xếp lớp, file không ghi giờ; ghi 0 giờ, giờ chưa rõ tới khi cơ sở Điều chỉnh giờ [GIO_CHUA_RO].'::text);
  else
    v_planned := app.import_num(p_row, 'gio_du_kien');
    v_studied := app.import_num(p_row, 'gio_da_hoc');
    v_remaining := app.import_num(p_row, 'gio_con_lai');
  end if;
$n$);
-- L6 (Q-192): bỏ lỗi giờ âm; kiểm R-V2-32 trên số của file rồi mới đưa sổ giờ về 0.
select pg_temp.patch_fn('app.import_one_enrollment_one(jsonb)'::regprocedure,
  $o$  if v_remaining < 0 then
    perform app.raise_error('HMT_NAP_GIO_AM', 'Giờ còn lại không được âm. Sửa số dư trong file nguồn rồi nạp lại.');
  end if;
$o$,
  $n$  -- Mig 1097 (L6, Q-192 thay Q-143): giờ còn lại âm không còn là lỗi; xử lý sau bước kiểm R-V2-32 ngay dưới.
$n$);
select pg_temp.patch_fn('app.import_one_enrollment_one(jsonb)'::regprocedure,
  $o$    perform app.raise_error('HMT_NAP_GIO_LECH', 'Giờ còn lại phải bằng giờ dự kiến trừ giờ đã học.');
  end if;
$o$,
  $n$    perform app.raise_error('HMT_NAP_GIO_LECH', 'Giờ còn lại phải bằng giờ dự kiến trừ giờ đã học.');
  end if;
  -- Mig 1097 (L6, Q-192): giữ số giờ còn lại của file (trống thì null); âm thì sổ giờ 0, bật cờ «Cần kiểm giờ».
  v_file_left := case when v_hours_unknown then null else v_remaining end;
  if v_remaining < 0 then
    v_remaining := 0;
    v_hours_unknown := true;
    v_warnings := v_warnings || to_jsonb('Cần kiểm giờ: file ghi giờ còn lại âm; sổ giờ ghi 0, số của file giữ ở dòng đối chiếu [GIO_AM].'::text);
  end if;
$n$);
select pg_temp.patch_fn('app.import_one_enrollment_one(jsonb)'::regprocedure,
  $o$  elsif v_amount > 0 and v_remaining = 0 then
$o$,
  $n$  -- Mig 1097 (L2, Q-191 a): Chờ xếp lớp đã đóng tiền mà chưa có giờ: đơn đầu kỳ 0 giờ giữ tiền, giờ chưa rõ (hoàn, dừng, chuyển phí khoá).
  elsif v_amount > 0 and v_remaining = 0 and (v_status = 'CHO_XEP_LOP' or v_file_left < 0) then
    v_hours_unknown := true;
    v_warnings := v_warnings || to_jsonb('Cần xem: còn học phí dư nhưng chưa có giờ (Chờ xếp lớp, hoặc giờ âm); đơn đầu kỳ 0 giờ, cơ sở Điều chỉnh giờ [TIEN_CHO_GIO].'::text);
  elsif v_amount > 0 and v_remaining = 0 then
$n$);
select pg_temp.patch_fn('app.import_one_enrollment_one(jsonb)'::regprocedure,
  $o$          lower(coalesce(app.import_txt(p_row, 'gio_chua_ro'), '')) in ('có', 'co'));$o$,
  $n$          lower(coalesce(app.import_txt(p_row, 'gio_chua_ro'), '')) in ('có', 'co') or v_hours_unknown, v_file_left);$n$);
select pg_temp.patch_fn('app.import_one_enrollment_one(jsonb)'::regprocedure,
  $o$source_tab, source_row,
                                           hours_unknown)$o$,
  $n$source_tab, source_row,
                                           hours_unknown, file_hours_left)$n$);
select pg_temp.patch_fn('app.import_one_enrollment_one(jsonb)'::regprocedure,
  $o$    perform app.create_opening_order(v_id, v_remaining, v_amount);
  end if;
$o$,
  $n$    perform app.create_opening_order(v_id, v_remaining, v_amount);
  -- Mig 1097 (L2, L6): đơn đầu kỳ 0 giờ cho Chờ xếp lớp có tiền mà chưa có giờ, và cho ghi danh giờ âm còn học phí dư.
  elsif v_remaining = 0 and v_amount > 0 and (v_status = 'CHO_XEP_LOP' or v_file_left < 0) and v_status <> 'DUNG'
        and c.status_code is distinct from 'DA_DONG' then
    perform app.create_opening_order(v_id, 0, v_amount);
  end if;
$n$);

-- L4: app.compute_stop_balance (Dừng học, Chuyển phí, bảng tính trên phiếu) khoá khi giờ chưa rõ, trước phép chia cho số giờ của dòng đơn.
select pg_temp.patch_fn('app.compute_stop_balance(uuid)'::regprocedure,
  $o$    perform app.raise_error('HMT_DUNG_HOC_KHONG_CO_DON', 'Ghi danh này không có dòng đơn nên chưa tính được số dư (cần giá).');
  end if;
$o$,
  $n$    perform app.raise_error('HMT_DUNG_HOC_KHONG_CO_DON', 'Ghi danh này không có dòng đơn nên chưa tính được số dư (cần giá).');
  end if;
  -- Mig 1097 (L4): giờ của ghi danh nạp chưa kiểm (cờ mig 1069) thì chưa tính được số dư.
  if exists (select from app.legacy_enrollment_check k where k.enrollment_id = e.id and k.hours_unknown) then
    perform app.raise_error('HMT_GIO_CHUA_RO',
      'Cần kiểm giờ: giờ của ghi danh nạp này chưa được kiểm. Đối lại giờ, Điều chỉnh giờ nếu cần, rồi bấm «Đã kiểm giờ» trước khi dừng học hoặc chuyển phí.');
  end if;
$n$);

-- (L8 và câu báo mới của compute_refund vá ở cuối file, cùng hàm vá.)

-- L5 (Chat 17:45, đổi): Điều chỉnh giờ KHÔNG tự tắt cờ nữa (bỏ L4 của mig 1069). Q-192 cho cộng tạm 1–2 buổi khi chưa kiểm xong;
-- tắt cờ lúc đó sẽ mở khoá Hoàn, Chuyển phí với số sai. Cờ chỉ tắt khi người có quyền bấm «Đã kiểm» (app.mark_enrollment_hours_checked).
drop trigger hour_ledger_dieu_chinh_tat_gio_chua_ro on app.hour_ledger;
drop function app.tg_hour_adjust_clears_unknown();

-- L7: «Đã kiểm giờ» của ghi danh nạp: ai kiểm, lúc nào, ghi chú, giờ đầu kỳ đã chốt.
alter table app.legacy_enrollment_check
  add column hours_checked_at timestamptz,
  add column hours_checked_by uuid,
  add column hours_checked_note text,
  add column opening_hours_checked numeric(6, 2);
comment on column app.legacy_enrollment_check.opening_hours_checked is
  'Giờ đầu kỳ chốt khi bấm «Đã kiểm» (mig 1097): dòng DAU_KY + mọi dòng DIEU_CHINH tới lúc đó. Đơn đầu kỳ lấy số này làm số giờ.';

-- app.mark_enrollment_hours_checked(ghi danh, ghi chú): bấm «Đã kiểm» cho ghi danh nạp có dấu «Cần kiểm giờ» (Q-192, Chat 17:45 24/12).
-- Ai gọi: như Điều chỉnh giờ (app.adjust_enrollment_hours, mig 690): Ghi danh · Duyệt hoặc Kế toán · Duyệt ở cơ sở của ghi danh.
-- Đầu vào: ghi danh; ghi chú bắt buộc. Kết quả: {opening_hours_checked, order_line_quantity}.
-- Luật: chốt giờ đầu kỳ = DAU_KY + mọi DIEU_CHINH tới lúc bấm; có đơn đầu kỳ thì số giờ của dòng = số chốt (đơn giá đầu kỳ = tiền ÷ giờ);
--   số chốt <= 0 mà có đơn đầu kỳ thì chặn (không chia được): sửa tiền hoặc Điều chỉnh giờ trước. Tắt cờ, ghi người, lúc kiểm, ghi chú.
create or replace function app.mark_enrollment_hours_checked(p_enrollment_id uuid, p_note text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  e app.enrollment;
  k app.legacy_enrollment_check;
  l app.sales_order_line;
  v_hours numeric;
begin
  select * into e from app.enrollment where id = p_enrollment_id for update;
  if e.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ghi danh.');
  end if;
  -- Quyền: như Điều chỉnh giờ (mig 690).
  if not (app.can_see_branch('ENROLLMENT', 'DUYET', e.branch_id) or app.can_see_branch('ACCOUNTING', 'DUYET', e.branch_id)) then
    perform app.assert_can('ENROLLMENT', 'DUYET', e.branch_id);
  end if;
  -- Luật: ghi chú bắt buộc (người kiểm ghi đã đối với ai, file nào).
  if btrim(coalesce(p_note, '')) = '' then
    perform app.raise_error('HMT_CAN_GHI_CHU', 'Cần ghi chú đã kiểm giờ thế nào.');
  end if;
  -- Luật: chỉ ghi danh nạp đang có dấu «Cần kiểm giờ».
  select * into k from app.legacy_enrollment_check where enrollment_id = e.id for update;
  if k.enrollment_id is null or not k.hours_unknown then
    perform app.raise_error('HMT_GIO_KHONG_CAN_KIEM', 'Ghi danh này không có dấu «Cần kiểm giờ».');
  end if;
  -- Luật: giờ đầu kỳ chốt = dòng đầu kỳ + mọi dòng điều chỉnh tới lúc bấm.
  select coalesce(sum(g.hours), 0) into v_hours
    from app.hour_ledger g where g.enrollment_id = e.id and g.entry_type in ('DAU_KY', 'DIEU_CHINH');
  -- Luật: có đơn đầu kỳ thì số giờ của dòng phải dương để có đơn giá.
  select * into l from app.sales_order_line where id = e.order_line_id and opening_amount is not null;
  if l.id is not null then
    if v_hours <= 0 then
      perform app.raise_error('HMT_GIO_DAU_KY_CHUA_HOP_LE',
        'Giờ đầu kỳ sau điều chỉnh chưa dương nên chưa tính được đơn giá: Điều chỉnh giờ hoặc sửa tiền còn lại trước.');
    end if;
    -- Đơn đầu kỳ đã Đã duyệt nên trigger khoá dòng đơn chặn sửa; cờ giao dịch hmt.opening_fix (mig 932) mở riêng cho bước này.
    perform set_config('hmt.opening_fix', 'on', true);
    update app.sales_order_line set quantity = v_hours where id = l.id;
    perform set_config('hmt.opening_fix', '', true);
  end if;
  update app.legacy_enrollment_check
     set hours_unknown = false, hours_checked_at = now(), hours_checked_by = (select auth.uid()),
         hours_checked_note = btrim(p_note), opening_hours_checked = v_hours
   where enrollment_id = e.id;
  return jsonb_build_object('opening_hours_checked', v_hours, 'order_line_quantity', case when l.id is not null then v_hours end);
end;
$$;
revoke execute on function app.mark_enrollment_hours_checked(uuid, text) from public, anon;
grant execute on function app.mark_enrollment_hours_checked(uuid, text) to authenticated;

-- L8 (Chat 17:45): Dừng học và Hoàn học phí của ghi danh nạp tính trên cùng cơ số giờ đầu kỳ đã chốt (số giờ của dòng đơn đầu kỳ),
-- để hai đường ra một số. Trước: Dừng học lấy giờ mua = CAP_MUA + DAU_KY nên giờ có từ Điều chỉnh giờ không quy ra tiền.
-- Phép chia cho số giờ dòng đơn dùng nullif (không lỗi chia 0). Ghi danh thường (dòng bán, opening_amount trống) không đổi.
select pg_temp.patch_fn('app.compute_stop_balance(uuid)'::regprocedure,
  $o$  select coalesce(sum(g.hours), 0) into v_granted from app.hour_ledger g where g.enrollment_id = e.id and g.entry_type in ('CAP_MUA', 'DAU_KY');
$o$,
  $n$  select coalesce(sum(g.hours), 0) into v_granted from app.hour_ledger g where g.enrollment_id = e.id and g.entry_type in ('CAP_MUA', 'DAU_KY');
  -- Mig 1097 (L8): đơn đầu kỳ: giờ đã mua = số giờ của dòng đơn đầu kỳ (giờ đầu kỳ đã chốt) thay cho dòng DAU_KY, cùng cơ số với compute_refund.
  if l.opening_amount is not null then
    select l.quantity + coalesce(sum(g.hours), 0) into v_granted from app.hour_ledger g where g.enrollment_id = e.id and g.entry_type = 'CAP_MUA';
  end if;
$n$);
select pg_temp.patch_fn('app.compute_stop_balance(uuid)'::regprocedure,
  $o$  v_net := l.line_total::numeric / l.quantity;
$o$,
  $n$  v_net := l.line_total::numeric / nullif(l.quantity, 0);
$n$);
select pg_temp.patch_fn('app.compute_stop_balance(uuid)'::regprocedure,
  $o$    v_net := l.opening_amount::numeric / l.quantity;
$o$,
  $n$    v_net := l.opening_amount::numeric / nullif(l.quantity, 0);
$n$);
select pg_temp.patch_fn('app.compute_refund(uuid,text,numeric)'::regprocedure,
  $o$  v_net := l.line_total::numeric / l.quantity;
$o$,
  $n$  v_net := l.line_total::numeric / nullif(l.quantity, 0);
$n$);
select pg_temp.patch_fn('app.compute_refund(uuid,text,numeric)'::regprocedure,
  $o$    v_net := l.opening_amount::numeric / l.quantity;
$o$,
  $n$    v_net := l.opening_amount::numeric / nullif(l.quantity, 0);
$n$);
select pg_temp.patch_fn('app.compute_refund(uuid,text,numeric)'::regprocedure,
  $o$      'Giờ chưa rõ: file cũ không ghi giờ của ghi danh này. Cơ sở đối lại giờ và Điều chỉnh giờ trước khi hoàn phí.');$o$,
  $n$      'Cần kiểm giờ: giờ của ghi danh nạp này chưa được kiểm. Đối lại giờ, Điều chỉnh giờ nếu cần, rồi bấm «Đã kiểm giờ» trước khi hoàn phí.');$n$);
drop function pg_temp.patch_fn(regprocedure, text, text);

select set_config('hmt.migration', '', false);
