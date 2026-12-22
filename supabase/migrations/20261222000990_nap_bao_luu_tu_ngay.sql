-- 990 (Chat 22:47 22/12, vòng nạp 2): ghi danh Bảo lưu nạp từ dữ liệu cũ có NGÀY BẮT ĐẦU (bao_luu_tu) nhưng không có hạn (bao_luu_den).
-- Trước đây (968) thiếu hạn thì không ghi gì, mất ngày bắt đầu. Nay:
--   (1) cột app.enrollment.legacy_hold_from: «bảo lưu từ ngày» lấy từ dữ liệu cũ, chỉ để hiển thị và đối chiếu từng dòng (#1694).
--       KHÔNG tạo bản ghi bảo lưu giả, KHÔNG đoán hạn: không có enrollment_hold thì không có Tiếp tục học, Gia hạn, tự hết hạn.
--       Có bảo lưu thật (phiếu, hoặc nạp có hạn) thì màn hình dùng ngày của bảo lưu thật; cột này giữ nguyên như legacy_ref.
--   (2) app.import_enrollment_hold (chép bản 968, mới nhất trên main): thiếu hạn thì ghi bao_luu_tu vào cột trên, vẫn trả cảnh báo.
--   (3)–(5) Phương án b (Chat 23:31, nới 00:23 23/12 vì dữ liệu thật KHÔNG có ngày bắt đầu): ghi danh Bảo lưu nạp từ dữ liệu cũ
--       (có legacy_ref), chưa có bảo lưu nào, được lập phiếu Bảo lưu: có legacy_hold_from thì điền sẵn, không thì người lập tự nhập ngày
--       bắt đầu (không sau hôm nay, không áp giới hạn lùi ngày), nhập ngày học lại; số tháng tối đa tính từ hôm nay; từ đó Gia hạn,
--       Tiếp tục học chạy như thường; học lại về Đang học; lập xong thì bỏ legacy_hold_from. Mọi ghi danh Bảo lưu khác vẫn bị chặn như 968.
--       enrollment_hold_check_dates, apply_enrollment_hold_dates chép bản 968 (mới nhất trên main).
-- Màn Ghi danh và Học sinh của lớp đọc cột này thẳng từ bảng (RLS enrollment_read có sẵn), không chép lại enrollment_record,
-- list_class_students (mig 980 đang sửa hai hàm đó).

alter table app.enrollment add column legacy_hold_from date;
comment on column app.enrollment.legacy_hold_from is
  'Bảo lưu từ ngày theo dữ liệu cũ (cột bao_luu_tu khi nạp), chỉ khi file không có hạn bảo lưu. Không phải bảo lưu thật: không có hạn, không chạy luật bảo lưu.';
-- Không thêm chỉ mục: chỉ đọc theo id ghi danh (khoá chính), không lọc, không sắp xếp theo cột này.

-- (2) Chép bản 968; chỉ thêm đoạn 990 ở nhánh thiếu hạn.
create or replace function app.import_enrollment_hold(p_enrollment_id uuid, p_row jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  e app.enrollment;
  v_end date := app.import_date(p_row, 'bao_luu_den', false);
  v_from date;
  v_months integer;
begin
  select * into e from app.enrollment where id = p_enrollment_id;
  if v_end is null then
    -- 990: giữ ngày bắt đầu của dữ liệu cũ (không tạo bảo lưu, không đoán hạn). Nạp lại không có ngày thì xoá ngày cũ.
    update app.enrollment set legacy_hold_from = app.import_date(p_row, 'bao_luu_tu', false)
     where id = e.id and legacy_hold_from is distinct from app.import_date(p_row, 'bao_luu_tu', false);
    return jsonb_build_array('Bảo lưu chưa có hạn (cột bao_luu_den): lập phiếu bảo lưu tay để có hạn, Tiếp tục học, Gia hạn.');
  end if;
  -- 990: nạp lại có hạn thì đã có bảo lưu thật, bỏ ngày dữ liệu cũ để màn hình không hiện hai nguồn.
  update app.enrollment set legacy_hold_from = null where id = e.id and legacy_hold_from is not null;
  v_from := coalesce(app.import_date(p_row, 'bao_luu_tu', false), app.get_setting('opening_balance_date', e.branch_id)::date);
  if v_end <= v_from then
    perform app.raise_error('HMT_NAP_NGAY_SAI', 'Cột bao_luu_den phải sau ngày bắt đầu bảo lưu.');
  end if;
  -- Số tháng (làm tròn lên, ít nhất 1) chỉ để hiển thị; hạn thật là end_date.
  v_months := greatest(1, (extract(year from age(v_end, v_from)) * 12 + extract(month from age(v_end, v_from)) -- allow-number: 12 tháng một năm
                          + case when extract(day from age(v_end, v_from)) > 0 then 1 else 0 end)::integer);
  insert into app.enrollment_hold (enrollment_id, student_id, branch_id, kind_code, months, start_date, end_date, return_status_code,
                                   reason_code, note, status_code, approved_by, approved_at, is_legacy_import)
  values (e.id, e.student_id, e.branch_id, 'MOI', v_months, v_from, v_end, 'DANG_HOC', 'KHAC', 'Nạp dữ liệu cũ', 'DANG_BAO_LUU', auth.uid(), now(), true);
  return '[]'::jsonb;
end;
$$;

revoke execute on function app.import_enrollment_hold(uuid, jsonb) from public, anon, authenticated;

-- (3) 990 (Chat 00:23 23/12): ghi danh Bảo lưu theo dữ liệu cũ: đang Bảo lưu, nạp từ dữ liệu cũ (có legacy_ref), chưa có bản ghi bảo lưu nào.
-- Hàm trong, chỉ hai hàm dưới gọi. Kết quả: đúng / sai.
create or replace function app.enrollment_is_legacy_hold(e app.enrollment)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select e.status_code = 'BAO_LUU' and e.legacy_ref is not null
     and not exists (select from app.enrollment_hold h where h.enrollment_id = e.id);
$$;

-- (4) Chép bản 968; chỉ thêm đoạn 990 (bỏ giới hạn lùi ngày khi bắt đầu đúng ngày dữ liệu cũ).
create or replace function app.enrollment_hold_check_dates(e app.enrollment, p_start date, p_return date, p_extends_hold_id uuid)
returns date
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_start date := p_start;
  v_max integer := app.get_setting_int('reservation_max_months', e.branch_id);
  v_back integer := app.get_setting_int('reservation_backdate_max_days', e.branch_id);
  v_last date;
  prev app.enrollment_hold;
begin
  if p_extends_hold_id is not null then
    -- Gia hạn: nối tiếp bản đang chạy, ngày bắt đầu không chọn.
    select * into prev from app.enrollment_hold where id = p_extends_hold_id;
    if prev.id is null or prev.enrollment_id <> e.id or prev.status_code <> 'DANG_BAO_LUU' then
      perform app.raise_error('HMT_BAO_LUU_GIA_HAN_SAI', 'Chỉ gia hạn được bảo lưu đang chạy của chính ghi danh này.');
    end if;
    v_start := prev.end_date;
  end if;
  if v_start is null or p_return is null then
    perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Chọn ngày bắt đầu và ngày học lại.');
  end if;
  -- Luật: ngày học lại sau ngày bắt đầu và sau hôm nay.
  if p_return <= v_start then
    perform app.raise_error('HMT_BAO_LUU_NGAY_SAI', 'Ngày học lại phải sau ngày bắt đầu.');
  end if;
  if p_return <= v_today then
    perform app.raise_error('HMT_BAO_LUU_NGAY_SAI', 'Ngày học lại phải sau hôm nay.');
  end if;
  -- Luật R-GD-09: một lần không quá reservation_max_months tháng.
  -- 990 (Chat 00:10, 00:23 23/12): ghi danh Bảo lưu theo dữ liệu cũ thì tính số tháng từ HÔM NAY
  -- (ngày bắt đầu cũ có thể đã quá số tháng, nếu tính từ ngày đó thì cơ sở không lập được phiếu).
  if p_return > (case when p_extends_hold_id is null and app.enrollment_is_legacy_hold(e)
                      then v_today else v_start end + make_interval(months => v_max))::date then
    perform app.raise_error('HMT_BAO_LUU_QUA_THOI_GIAN', format('Bảo lưu mỗi lần tối đa %s tháng.', v_max));
  end if;
  if p_extends_hold_id is null then
    -- Luật Q-135: lùi ngày bắt đầu tối đa reservation_backdate_max_days ngày.
    -- 990 (Chat 00:23 23/12): ghi danh Bảo lưu từ dữ liệu cũ, chưa có bảo lưu nào, thì không áp giới hạn lùi ngày
    -- (em đã bảo lưu từ trước; ngày bắt đầu là sự thật của dữ liệu cũ, người lập bổ sung, không phải chọn lùi).
    if v_start < v_today - v_back and not app.enrollment_is_legacy_hold(e) then
      perform app.raise_error('HMT_BAO_LUU_LUI_QUA_XA', format('Ngày bắt đầu lùi tối đa %s ngày so với hôm nay.', v_back));
    end if;
    -- Luật Q-135: không trước buổi gần nhất em đã có mặt.
    v_last := app.enrollment_last_attended_date(e.id);
    if v_last is not null and v_start < v_last then
      perform app.raise_error('HMT_BAO_LUU_TRUOC_BUOI_CO_MAT',
        format('Ngày bắt đầu không được trước buổi gần nhất em có mặt (%s).', to_char(v_last, 'DD/MM/YYYY')));
    end if;
  end if;
  return v_start;
end;
$$;


-- (5) Chép bản 968; chỉ thêm đoạn 990 (cho lập bảo lưu với ghi danh Bảo lưu theo dữ liệu cũ, học lại về Đang học, bỏ ngày cũ).
create or replace function app.apply_enrollment_hold_dates(
  p_enrollment_id uuid, p_start date, p_return date, p_reason_code text, p_note text default null, p_ticket_ref text default null,
  p_extends_hold_id uuid default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  e app.enrollment;
  prev app.enrollment_hold;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_start date;
  v_now boolean;
  v_id uuid;
  v_legacy boolean := false;
begin
  select * into e from app.enrollment where id = p_enrollment_id for update;
  if e.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ghi danh.');
  end if;
  perform app.require_feature('BAO_LUU', e.branch_id);
  perform app.assert_catalog_code_active('HOLD_REASON', p_reason_code);
  -- Một ghi danh chỉ một bảo lưu chưa xong (kể cả bản đã duyệt chờ bắt đầu).
  if exists (select from app.enrollment_hold where enrollment_id = e.id and status_code in ('NHAP', 'CHO_DUYET', 'CHO_BAT_DAU')) then
    perform app.raise_error('HMT_BAO_LUU_DANG_MO', 'Ghi danh này đã có một bảo lưu chưa xong hoặc chờ bắt đầu.');
  end if;
  v_start := app.enrollment_hold_check_dates(e, p_start, p_return, p_extends_hold_id);
  if p_extends_hold_id is null then
    v_legacy := app.enrollment_is_legacy_hold(e);
    -- 990 (Chat 00:23): thêm đúng một trường hợp được lập bảo lưu mới khi ghi danh đã Bảo lưu: nạp từ dữ liệu cũ,
    -- chưa có bản ghi bảo lưu nào. Mọi ghi danh Bảo lưu khác vẫn bị chặn như 968.
    if e.status_code not in ('DA_XEP_LOP', 'DANG_HOC') and not v_legacy then
      perform app.raise_error('HMT_BAO_LUU_GHI_DANH_SAI', 'Chỉ ghi danh Đã xếp lớp hoặc Đang học mới bảo lưu được.');
    end if;
    -- 990: ghi danh đang Bảo lưu thì bảo lưu phải bắt đầu từ hôm nay trở về trước (không có «chờ bắt đầu» khi đã đang bảo lưu).
    if v_legacy and v_start > v_today then
      perform app.raise_error('HMT_BAO_LUU_NGAY_SAI', 'Em đang bảo lưu theo dữ liệu cũ: ngày bắt đầu không được sau hôm nay.');
    end if;
    -- Bắt đầu hôm nay hoặc lùi ngày: có hiệu lực ngay. Ngày sau: chờ lịch hằng ngày.
    v_now := v_start <= v_today;
    if v_now then
      update app.enrollment set status_code = 'BAO_LUU' where id = e.id;
    end if;
  else
    select * into prev from app.enrollment_hold where id = p_extends_hold_id for update;
    update app.enrollment_hold set status_code = 'KET_THUC', end_kind = 'GIA_HAN', ended_at = now(), ended_by = (select auth.uid()) where id = prev.id;
    v_now := true;
  end if;
  insert into app.enrollment_hold (enrollment_id, student_id, branch_id, kind_code, months, extends_hold_id, reason_code, note, ticket_ref,
                                   return_status_code, status_code, start_date, end_date, approved_by, approved_at)
  values (e.id, e.student_id, e.branch_id, case when p_extends_hold_id is null then 'MOI' else 'GIA_HAN' end, null, p_extends_hold_id,
          p_reason_code, nullif(btrim(p_note), ''), nullif(btrim(p_ticket_ref), ''),
          -- 990: bảo lưu từ dữ liệu cũ học lại về Đang học (như hàm nạp import_enrollment_hold), không về «Bảo lưu».
          case when p_extends_hold_id is not null then prev.return_status_code when v_legacy then 'DANG_HOC' when v_now then e.status_code end,
          case when v_now then 'DANG_BAO_LUU' else 'CHO_BAT_DAU' end, v_start, p_return, (select auth.uid()), now())
  returning id into v_id;
  -- 990: đã có bảo lưu thật thì bỏ ngày dữ liệu cũ (màn hình chỉ hiện bảo lưu thật).
  if v_legacy then
    update app.enrollment set legacy_hold_from = null where id = e.id;
  end if;
  if v_now then
    perform app.release_hold_sessions(v_id);
  end if;
  return v_id;
end;
$$;


revoke execute on function app.enrollment_is_legacy_hold(app.enrollment), app.enrollment_hold_check_dates(app.enrollment, date, date, uuid),
  app.apply_enrollment_hold_dates(uuid, date, date, text, text, text, uuid)
  from public, anon, authenticated;
