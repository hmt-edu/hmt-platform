-- Mig 894 (Code E, việc 7.3 đợt 7, anh giao 22:05 18/12/2026, đề bài HOP-THU/DE-XUAT-CO-HOI-18-12.md «Việc 3»): hộp Giao (TS-05) chọn thêm
-- Stage, Sub-stage (không bắt buộc), cho một bản ghi và hàng loạt, ở Lead và Cơ hội.
-- KHÔNG chép luật chuyển giai đoạn: mỗi bản ghi gọi ĐÚNG hàm app.change_opportunity_stage (bản mig 789) / app.change_lead_stage (bản mig 049),
-- nên mọi luật giữ nguyên: R-CRM-02 chỉ đi tới, R-CRM-13 L6 chỉ hệ thống, R-CRM-03 từ L5 bắt tên + năm sinh học sinh, R-CRM-12, 14 phiếu dở và
-- lý do bỏ qua test (dùng lý do đã lưu ở cơ hội, hộp Giao không hỏi), R-CRM-15, 16, 17 nhóm con hệ thống và xác nhận L8; R-CRM-09, 41 của lead.
-- Giao người phụ trách cũng gọi ĐÚNG app.assign_owner (bản mig 028): quyền Giao việc, cùng cơ sở, bản ghi đã gộp. Hàm cũ giữ nguyên.
-- Hàng loạt: bản ghi nào không qua luật thì BỎ QUA CẢ bản ghi đó (không giao, không đổi giai đoạn), trả về mã và lý do. Không bảng mới, không chỉ mục mới.

-- ---------------------------------------------------------------------------
-- app.assign_apply_stage: đổi giai đoạn MỘT bản ghi trong lúc giao (hàm con của app.assign_with_stage, không cấp cho giao diện).
-- Đầu vào: loại bản ghi (LEAD, OPPORTUNITY), id, giai đoạn, nhóm con (có thể trống), xác nhận L8.
-- Kết quả: không trả gì; lỗi nghiệp vụ là lỗi của hàm chuyển giai đoạn.
-- ---------------------------------------------------------------------------
create or replace function app.assign_apply_stage(
  p_entity_type text, p_id uuid, p_stage_code text, p_substage_code text, p_confirm_l8 boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_stage text;
  v_substage text;
begin
  if p_entity_type = 'LEAD' then
    select stage_code, substage_code into v_stage, v_substage from app.lead where id = p_id;
  else
    select stage_code, substage_code into v_stage, v_substage from app.opportunity where id = p_id;
  end if;
  -- Đã đúng giai đoạn (và nhóm con, nếu có chọn) thì không đổi: hàng loạt gồm cả bản ghi đã ở đích vẫn giao được, không báo «không thay đổi».
  if v_stage = p_stage_code and (p_substage_code is null or p_substage_code is not distinct from v_substage) then
    return;
  end if;
  -- Mọi luật chuyển giai đoạn nằm trong hàm gốc; ở đây chỉ chuyển tiếp.
  if p_entity_type = 'LEAD' then
    perform app.change_lead_stage(p_id, p_stage_code, p_substage_code);
  else
    perform app.change_opportunity_stage(p_id, p_stage_code, p_substage_code, null, null, coalesce(p_confirm_l8, false));
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- app.assign_with_stage: giao người phụ trách cho một hoặc nhiều lead/cơ hội, kèm chuyển giai đoạn (không bắt buộc).
-- Ai được gọi: người đăng nhập có quyền Giao việc ở cơ sở của bản ghi (kiểm trong app.assign_owner); đổi giai đoạn cần thêm quyền Sửa
-- (kiểm trong hàm chuyển giai đoạn).
-- Đầu vào: loại bản ghi, danh sách id, người phụ trách, giai đoạn và nhóm con (trống = chỉ giao), xác nhận L8 (R-CRM-16).
-- Kết quả: jsonb {assigned: số bản ghi đã giao, skipped: [{code, reason}]}.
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
  -- Không chọn giai đoạn: giao y như cũ (cả lô hoặc không bản nào).
  if p_stage_code is null then
    if p_substage_code is not null then
      perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chọn Stage trước khi chọn Sub-stage.');
    end if;
    return jsonb_build_object('assigned', app.assign_owner(p_entity_type, p_ids, p_owner_id), 'skipped', '[]'::jsonb);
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
      perform app.assign_apply_stage(p_entity_type, v_id, p_stage_code, p_substage_code, p_confirm_l8);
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

revoke execute on function app.assign_apply_stage(text, uuid, text, text, boolean) from public, anon, authenticated;
revoke execute on function app.assign_with_stage(text, uuid[], uuid, text, text, boolean) from public, anon;
grant execute on function app.assign_with_stage(text, uuid[], uuid, text, text, boolean) to authenticated;
