-- Migration 984 (Chat 22:14 22/12, số 984; Soi UX Bán hàng BH-L3 dòng 7): chính sách ưu đãi có «Điều kiện áp dụng» bằng chữ.
-- Vì sao: chọn được «Anh chị em cùng học» khi cơ hội chỉ có một em, «Tái tục đúng hạn» cho khách mới, mà không có gì nhắc.
-- Chat chốt phương án (a): Admin nhập chữ mô tả điều kiện ở Cấu hình › Chính sách ưu đãi; hộp chọn ưu đãi ở Báo giá, Đơn hiện chữ
-- đó cạnh tên. KHÔNG kiểm tự động, không chặn; để trống thì không hiện gì. Cách tính giá không đổi.
--  (1) app.discount_policy thêm condition_note (chữ, tối đa 300 ký tự, null là không có).
--  (2) app.save_discount_policy (chép bản migration 676): nhận khoá condition_note; chữ rỗng lưu null; quá 300 ký tự báo HMT_MO_TA_DIEU_KIEN_DAI.
--      Không gửi khoá thì giữ chữ cũ. Các luật khác giữ nguyên.
--  (3) app.list_applicable_discount_policies (chép bản migration 476): trả thêm condition_note.
-- Chính sách hệ thống Ưu đãi linh hoạt: trigger chặn sửa (mig 085) không liệt kê condition_note, nên Admin vẫn ghi được điều kiện.
-- Chỉ mục: không thêm (cột chỉ để hiện, không lọc; bảng vài chục dòng). Nhật ký: trigger audit của bảng ghi trường đổi.

-- (1) Cột mô tả điều kiện.
alter table app.discount_policy
  add column condition_note text
  check (condition_note is null or char_length(condition_note) <= 300); -- allow-number: độ dài chữ
comment on column app.discount_policy.condition_note is
  'Điều kiện áp dụng (chữ do Admin nhập, chỉ để hiện cạnh tên ở hộp chọn ưu đãi; không kiểm tự động). Null là không có.';

-- (2) Lưu chính sách: thêm điều kiện áp dụng.
-- Ai gọi: người có quyền Cấu hình bán hàng (assert_config_sales). Đầu vào, kết quả như bản 676.
create or replace function app.save_discount_policy(p_id uuid, p_data jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid := p_id;
  v_types text[] := array(select jsonb_array_elements_text(coalesce(p_data -> 'package_type_codes', '[]'::jsonb)));
  v_branches uuid[] := array(select jsonb_array_elements_text(coalesce(p_data -> 'branch_ids', '[]'::jsonb))::uuid);
  v_applies text[] := array(select jsonb_array_elements_text(coalesce(p_data -> 'applies_to', '["BAO_GIA", "DON", "PHIEU_THU"]'::jsonb)));
begin
  -- Luật mô tả điều kiện (Chat 22:14 22/12, Soi UX Bán hàng BH-L3 dòng 7): chữ tự do, tối đa 300 ký tự; để trống là không có.
  if char_length(btrim(coalesce(p_data ->> 'condition_note', ''))) > 300 then -- allow-number: độ dài chữ, khớp ràng buộc cột
    perform app.raise_error('HMT_MO_TA_DIEU_KIEN_DAI', 'Điều kiện áp dụng tối đa 300 ký tự.');
  end if;
  -- Luật CH-04 (19/11): «Áp dụng cho» chỉ gồm Báo giá, Đơn, Phiếu thu và không để trống.
  if p_data ? 'applies_to' and (cardinality(v_applies) = 0 or not v_applies <@ array['BAO_GIA', 'DON', 'PHIEU_THU']) then
    perform app.raise_error('HMT_AP_DUNG_CHO_SAI', 'Chọn ít nhất một nơi áp dụng: Báo giá, Đơn hoặc Phiếu thu.');
  end if;
  if p_id is null then
    perform app.assert_config_sales('TAO');
    if btrim(coalesce(p_data ->> 'code', '')) = '' or btrim(coalesce(p_data ->> 'name', '')) = ''
       or nullif(p_data ->> 'valid_from', '') is null or nullif(p_data ->> 'max_value', '') is null then
      perform app.raise_error('HMT_THIEU_THONG_TIN', 'Nhập mã, tên, mức tối đa và ngày bắt đầu hiệu lực.');
    end if;
    begin
      insert into app.discount_policy (code, name, kind, max_value, fixed_value, requires_approval, valid_from, valid_to,
                                       package_type_codes, branch_ids, applies_to, is_gift, condition_note)
      values (btrim(p_data ->> 'code'), btrim(p_data ->> 'name'), p_data ->> 'kind', (p_data ->> 'max_value')::numeric,
              coalesce((p_data ->> 'fixed_value')::boolean, false), coalesce((p_data ->> 'requires_approval')::boolean, false),
              (p_data ->> 'valid_from')::date, nullif(p_data ->> 'valid_to', '')::date, v_types, v_branches, v_applies,
              coalesce((p_data ->> 'is_gift')::boolean, false), nullif(btrim(p_data ->> 'condition_note'), ''))
      returning id into v_id;
    exception
      when unique_violation then
        perform app.raise_error('HMT_MA_TRUNG', 'Mã chính sách này đã có.');
      when check_violation then
        perform app.raise_error('HMT_CHINH_SACH_SAI',
          'Chính sách không hợp lệ: phần trăm từ 0 đến 100; tặng giờ không đặt "áp đúng mức"; chính sách Tặng là phần trăm, áp đúng mức 100.');
    end;
  else
    perform app.assert_config_sales('SUA');
    if not exists (select from app.discount_policy where id = p_id) then
      perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy chính sách.');
    end if;
    begin
      update app.discount_policy set
        name = coalesce(nullif(btrim(p_data ->> 'name'), ''), name),
        kind = coalesce(p_data ->> 'kind', kind),
        max_value = coalesce((p_data ->> 'max_value')::numeric, max_value),
        fixed_value = coalesce((p_data ->> 'fixed_value')::boolean, fixed_value),
        requires_approval = coalesce((p_data ->> 'requires_approval')::boolean, requires_approval),
        valid_from = coalesce((p_data ->> 'valid_from')::date, valid_from),
        valid_to = case when p_data ? 'valid_to' then nullif(p_data ->> 'valid_to', '')::date else valid_to end,
        package_type_codes = case when p_data ? 'package_type_codes' then v_types else package_type_codes end,
        branch_ids = case when p_data ? 'branch_ids' then v_branches else branch_ids end,
        applies_to = case when p_data ? 'applies_to' then v_applies else applies_to end,
        is_gift = coalesce((p_data ->> 'is_gift')::boolean, is_gift),
        condition_note = case when p_data ? 'condition_note' then nullif(btrim(p_data ->> 'condition_note'), '')
                              else condition_note end
       where id = p_id;
    exception when check_violation then
      perform app.raise_error('HMT_CHINH_SACH_SAI',
        'Chính sách không hợp lệ: phần trăm từ 0 đến 100; tặng giờ không đặt "áp đúng mức"; chính sách Tặng là phần trăm, áp đúng mức 100.');
    end;
  end if;
  return v_id;
end;
$$;

-- (3) Danh sách mời chọn ở Báo giá, Đơn: trả thêm điều kiện áp dụng.
-- Ai gọi: người lập báo giá, đơn của cơ hội (assert_quotation_helper_access). Đầu vào, kết quả như bản 476.
create or replace function app.list_applicable_discount_policies(p_opportunity_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_opp app.opportunity;
  v_on date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  v_opp := app.assert_quotation_helper_access(p_opportunity_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', d.id, 'code', d.code, 'name', d.name, 'kind', d.kind,
             'max_value', case when d.is_flexible then app.get_setting('flexible_discount_max_percent')::numeric else d.max_value end,
             'is_flexible', d.is_flexible, 'fixed_value', d.fixed_value,
             'requires_approval', d.requires_approval, 'package_type_codes', to_jsonb(d.package_type_codes),
             'applies_to', to_jsonb(d.applies_to), 'condition_note', d.condition_note) order by d.code)
      from app.discount_policy d
     where d.is_active and d.applies_to && array['BAO_GIA', 'DON']
       and d.valid_from <= v_on and (d.valid_to is null or d.valid_to >= v_on)
       and (cardinality(d.branch_ids) = 0 or v_opp.branch_id = any (d.branch_ids))), '[]'::jsonb);
end;
$$;
