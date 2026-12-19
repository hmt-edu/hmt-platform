-- Mig 898 (Code E, sửa việc 7.3 đợt 7, Chat duyệt 13:16 19/12/2026): giao hàng loạt để «Giữ nguyên» Stage cũng bỏ qua TỪNG bản ghi không qua luật
-- (ví dụ cơ hội đã gộp), thay vì từ chối cả lô. Trước đây (mig 894) nhánh này gọi app.assign_owner cho cả lô.
-- Thay app.assign_with_stage, cùng tham số và kiểu trả về (giữ nguyên quyền gọi đã cấp ở mig 894). app.assign_owner không đổi. Không bảng mới, không chỉ mục mới.
-- Nới trigger mig 895 (Chat quyết 19/12): cơ hội đang dừng chăm sóc đổi được người phụ trách, người hỗ trợ; vẫn chặn đổi giai đoạn, nhóm con, cơ sở.

-- ---------------------------------------------------------------------------
-- app.tg_opportunity_dung_cham_soc: chặn ở bảng, mọi hàm đều đi qua (trigger opportunity_dung_cham_soc tạo ở mig 895, giữ nguyên).
-- Đầu vào: dòng cơ hội trước và sau khi sửa. Kết quả: lỗi HMT_CO_HOI_DUNG_CHAM_SOC nếu sửa trường bị khoá khi đang dừng.
-- Luật: Q-46 (dừng chăm sóc), Chat quyết 19/12 (giao người được, kể cả khi đang dừng). Migration được bỏ qua.
-- ---------------------------------------------------------------------------
create or replace function app.tg_opportunity_dung_cham_soc()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- Chỉ khoá khi cơ hội đang dừng và vẫn dừng sau khi sửa.
  if app.is_migration() or old.care_status is distinct from 'lost' or new.care_status is distinct from 'lost' then
    return new;
  end if;
  -- Luật: đang dừng không đổi giai đoạn, nhóm con.
  if new.stage_code is distinct from old.stage_code or new.substage_code is distinct from old.substage_code then
    perform app.raise_error('HMT_CO_HOI_DUNG_CHAM_SOC', 'Cơ hội đang dừng chăm sóc, không đổi được giai đoạn.');
  end if;
  -- Luật: đang dừng không đổi cơ sở.
  if new.branch_id is distinct from old.branch_id then
    perform app.raise_error('HMT_CO_HOI_DUNG_CHAM_SOC', 'Cơ hội đang dừng chăm sóc: bấm «Chăm sóc lại» trước.');
  end if;
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- app.assign_with_stage: giao người phụ trách cho một hoặc nhiều lead/cơ hội, kèm chuyển giai đoạn (không bắt buộc).
-- Ai được gọi: người đăng nhập có quyền Giao việc ở cơ sở của bản ghi (kiểm trong app.assign_owner); đổi giai đoạn cần thêm quyền Sửa
-- (kiểm trong hàm chuyển giai đoạn).
-- Đầu vào: loại bản ghi, danh sách id, người phụ trách, giai đoạn và nhóm con (trống = chỉ giao), xác nhận L8 (R-CRM-16).
-- Kết quả: jsonb {assigned: số bản ghi đã giao, skipped: [{code, reason}]}; skipped đủ mọi bản ghi bị bỏ qua, không cắt.
-- Một bản ghi: báo thẳng lỗi. Hàng loạt: bản ghi không qua luật bị bỏ qua cả bản (không giao, không đổi giai đoạn).
-- Luật: docs/spec/04 R-CRM-02, 03, 09, 12 đến 17, 41 (qua hàm gốc); đề bài «Việc 3» 18/12.
-- ---------------------------------------------------------------------------
create or replace function app.assign_with_stage(
  p_entity_type text, p_ids uuid[], p_owner_id uuid,
  p_stage_code text default null, p_substage_code text default null, p_confirm_l8 boolean default false)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_ids uuid[];
  v_id uuid;
  v_assigned integer := 0;
  v_skipped jsonb := '[]'::jsonb;
  v_code text;
  v_reason text;
begin
  -- Nhóm con phải đi cùng giai đoạn.
  if p_stage_code is null and p_substage_code is not null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chọn Stage trước khi chọn Sub-stage.');
  end if;

  -- Kiểm đầu vào chung trước vòng lặp (cùng câu lỗi với app.assign_owner).
  if p_entity_type not in ('LEAD', 'OPPORTUNITY') then
    perform app.raise_error('HMT_LOAI_BAN_GHI_SAI', 'Chưa giao việc được cho loại bản ghi này.');
  end if;
  select coalesce(array_agg(distinct x), array[]::uuid[]) into v_ids from unnest(p_ids) x where x is not null;
  if cardinality(v_ids) = 0 then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chọn ít nhất một bản ghi để giao.');
  end if;
  if cardinality(v_ids) > app.get_setting_int('list_page_size_max') then
    perform app.raise_error('HMT_QUA_NHIEU_BAN_GHI', 'Giao quá nhiều bản ghi một lần, hãy chia nhỏ.');
  end if;

  foreach v_id in array v_ids loop
    -- Mỗi bản ghi một điểm lưu: giao và đổi giai đoạn cùng thành hoặc cùng bỏ.
    begin
      perform app.assign_owner(p_entity_type, array[v_id], p_owner_id);
      -- Không chọn giai đoạn («Giữ nguyên»): chỉ giao người phụ trách.
      if p_stage_code is not null then
        perform app.assign_apply_stage(p_entity_type, v_id, p_stage_code, p_substage_code, p_confirm_l8);
      end if;
      v_assigned := v_assigned + 1;
    exception when sqlstate 'P0001' then
      -- Một bản ghi: báo thẳng lỗi (hộp hiện câu lỗi). Hàng loạt: bỏ qua bản ghi này, ghi lý do. Lỗi khác (không phải luật) vẫn ném ra.
      if cardinality(v_ids) = 1 then
        raise;
      end if;
      get stacked diagnostics v_reason = message_text;
      if p_entity_type = 'LEAD' then
        select code into v_code from app.lead where id = v_id;
      else
        select code into v_code from app.opportunity where id = v_id;
      end if;
      v_skipped := v_skipped || jsonb_build_object('code', v_code, 'reason', v_reason);
    end;
  end loop;
  return jsonb_build_object('assigned', v_assigned, 'skipped', v_skipped);
end;
$$;
