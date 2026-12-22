-- 990 (Chat 22:47 22/12, vòng nạp 2): ghi danh Bảo lưu nạp từ dữ liệu cũ có NGÀY BẮT ĐẦU (bao_luu_tu) nhưng không có hạn (bao_luu_den).
-- Trước đây (968) thiếu hạn thì không ghi gì, mất ngày bắt đầu. Nay:
--   (1) cột app.enrollment.legacy_hold_from: «bảo lưu từ ngày» lấy từ dữ liệu cũ, chỉ để hiển thị và đối chiếu từng dòng (#1694).
--       KHÔNG tạo bản ghi bảo lưu giả, KHÔNG đoán hạn: không có enrollment_hold thì không có Tiếp tục học, Gia hạn, tự hết hạn.
--       Có bảo lưu thật (phiếu, hoặc nạp có hạn) thì màn hình dùng ngày của bảo lưu thật; cột này giữ nguyên như legacy_ref.
--   (2) app.import_enrollment_hold (chép bản 968, mới nhất trên main): thiếu hạn thì ghi bao_luu_tu vào cột trên, vẫn trả cảnh báo.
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
