-- Migration 800 (Code A, 06/12/2026, A-1205-06; RS-1205-04 mục 5): «quay xe» L5 → L6 không được làm mất lý do không tái tục.
-- Trước đây dòng thời gian chỉ ghi «Chuyển giai đoạn L5 → L6»: không có giai đoạn con (L5A «Học phí»…), lý do rời L5 không bắt buộc, và bản ghi lý do
-- lost_reason_code, lost_note bị xoá khỏi phiếu khi rời L5. Luật mới:
--   (1) Nhật ký đổi giai đoạn ghi kèm giai đoạn con cũ → mới, lý do không tái tục (khi vào L5), và khi RỜI L5 ghi lại lý do cũ đã nhập lúc vào L5.
--   (2) Rời L5 bắt buộc nhập ghi chú (HMT_THIEU_GHI_CHU): người đưa phiếu quay lại phải nói vì sao.
-- Chép bản 20261128000713 (R-GD-13: giai đoạn con bắt buộc, L8 theo đơn, một phiếu mở mỗi học sinh-lớp); chỉ thêm hai luật trên và ghép nội dung dòng nhật ký.
create or replace function app.change_upsale_stage(p_id uuid, p_to text, p_reason_code text default null, p_note text default null, p_substage text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  t app.upsale_ticket;
  v_sub text;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_lines text[] := '{}';
  v_from_name text;
  v_to_name text;
  v_reason_name text;
begin
  select * into t from app.upsale_ticket where id = p_id for update;
  if t.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phiếu tái tục.');
  end if;
  perform app.assert_can('UPSALE', 'SUA', t.branch_id);
  perform app.require_feature('BAN_HANG', t.branch_id);
  if p_to is null or p_to not in ('L1', 'L2', 'L3', 'L4', 'L5', 'L6', 'L7', 'L8') then
    perform app.raise_error('HMT_GIAI_DOAN_KHONG_HOP_LE', 'Giai đoạn mới không hợp lệ.');
  end if;
  -- Giai đoạn con: bắt buộc, đang dùng, thuộc đúng giai đoạn đích (docs/spec/06 mục 1.4). Riêng L8 hệ thống đặt theo đơn của phiếu, người dùng không chọn.
  v_sub := case when p_to = 'L8' then app.upsale_l8_substage(t.id) else p_substage end;
  if not exists (select from app.catalog_item s join app.catalog_item p on p.id = s.parent_id
                  where s.catalog_code = 'UPSALE_SUBSTAGE' and s.code = v_sub and s.is_active and p.code = p_to) then
    perform app.raise_error('HMT_GIAI_DOAN_KHONG_HOP_LE', 'Chọn giai đoạn con của giai đoạn mới.');
  end if;
  -- Cùng giai đoạn chỉ được đổi giai đoạn con; đang ở L8 thì không chuyển tay vào L8 nữa.
  if p_to = t.stage_code and (p_to = 'L8' or v_sub is not distinct from t.substage_code) then
    perform app.raise_error('HMT_GIAI_DOAN_KHONG_HOP_LE', 'Phiếu đang ở giai đoạn này.');
  end if;
  -- Luật A-1205-06 (2): rời L5 «Không tái tục» phải có ghi chú (quay xe cần nêu lý do quay lại).
  if t.stage_code = 'L5' and p_to <> 'L5' and v_note is null then
    perform app.raise_error('HMT_THIEU_GHI_CHU', 'Nhập ghi chú: vì sao phiếu quay lại từ Không tái tục.');
  end if;
  -- Luật R-GD-13: mỗi học sinh ở mỗi lớp tối đa một phiếu đang mở; mở lại phiếu đã kết thúc thì kiểm trước.
  if t.closed_at is not null and not app.upsale_is_closed(p_to, v_sub)
     and exists (select from app.upsale_ticket o
                  where o.student_id = t.student_id and o.class_id = t.class_id and o.id <> t.id and o.closed_at is null) then
    perform app.raise_error('HMT_DA_CO_PHIEU_TAI_TUC', 'Học sinh này đã có phiếu tái tục đang mở ở lớp này.');
  end if;

  -- Luật A-1205-06 (1): nội dung dòng nhật ký. Giai đoạn con cũ → mới.
  select name into v_from_name from app.catalog_item where catalog_code = 'UPSALE_SUBSTAGE' and code = t.substage_code;
  select name into v_to_name from app.catalog_item where catalog_code = 'UPSALE_SUBSTAGE' and code = v_sub;
  v_lines := v_lines || ('Giai đoạn con: ' || coalesce(t.substage_code || ' ' || v_from_name, '(chưa có)') || ' → ' || coalesce(v_sub || ' ' || v_to_name, v_sub, '(chưa có)'));
  -- Vào L5: ghi lý do không tái tục vừa chọn (danh mục RENEWAL_LOST_REASON).
  if p_to = 'L5' and p_reason_code is not null then
    select name into v_reason_name from app.catalog_item where catalog_code = 'RENEWAL_LOST_REASON' and code = p_reason_code;
    v_lines := v_lines || ('Lý do không tái tục: ' || coalesce(v_reason_name, p_reason_code));
  end if;
  -- Rời L5 (quay xe): ghi lại lý do và ghi chú đã nhập lúc vào L5, vì phiếu sẽ bỏ hai trường này.
  if t.stage_code = 'L5' and p_to <> 'L5' then
    select name into v_reason_name from app.catalog_item where catalog_code = 'RENEWAL_LOST_REASON' and code = t.lost_reason_code;
    if t.lost_reason_code is not null then
      v_lines := v_lines || ('Lý do không tái tục trước đó: ' || coalesce(v_reason_name, t.lost_reason_code));
    end if;
    if t.lost_note is not null then
      v_lines := v_lines || ('Ghi chú lúc không tái tục: ' || t.lost_note);
    end if;
  end if;
  if v_note is not null then
    v_lines := v_lines || ('Ghi chú: ' || v_note);
  end if;

  -- L5, L8C là kết thúc: ghi thời điểm đóng; rời khỏi thì bỏ ngày đóng. Rời L5 thì bỏ lý do (đã ghi vào nhật ký ở trên).
  update app.upsale_ticket
     set stage_code = p_to, substage_code = v_sub,
         lost_reason_code = case when p_to = 'L5' then p_reason_code end,
         lost_note = case when p_to = 'L5' then v_note end,
         closed_at = case when app.upsale_is_closed(p_to, v_sub) then coalesce(closed_at, now()) end
   where id = p_id;
  perform app.upsale_add_event(p_id, 'DOI_GIAI_DOAN', t.stage_code, p_to, array_to_string(v_lines, E'\n'));
  return jsonb_build_object('id', p_id, 'stage_code', p_to, 'substage_code', v_sub);
end;
$$;
