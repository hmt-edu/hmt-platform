-- Migration 1051 (Chat 15:12 23/12, cấp số 1051; Soi UX 2 khung SOI2_TS08_danh_sach, SOI2_TS08_sua). Rủi ro THẤP: chỉ đếm và sửa chiến dịch.
-- Việc:
--   (1) app.list_campaigns: mỗi dòng trả thêm opportunity_count và enrolled_count, đếm như report.lead_funnel BC-02
--       bản mig 896 (tái khai thác): opportunity_count chỉ đếm cơ hội NEW (không đếm Renew); enrolled_count đếm số LEAD
--       có cơ hội (gốc hoặc Renew) ở L8, mỗi lead một lần, nên Tỉ lệ chuyển đổi không quá 100%.
--       Vá trên THÂN ĐANG CHẠY (bản 673): chỗ thay phải khớp đúng một lần, không thì dừng. SQL động có chủ đích.
--   (2) app.update_campaign(id, tên, ngày bắt đầu, ngày kết thúc): hộp Sửa tên và ngày.
--       Luật giống tạo (R-CRM-11): tên bắt buộc, không trùng (không phân biệt hoa thường, trừ chính nó); ngày kết thúc
--       không trước ngày bắt đầu. Quyền giống Ngừng: Admin hoặc người tạo.
-- Không đổi bảng. Chỉ mục dùng sẵn: lead_campaign_idx (lead.campaign_id), opportunity_lead_idx (opportunity.lead_id).
-- Chiến dịch đã có trước giữ nguyên. Chat 15:12: không thêm Source, Medium, Cơ sở áp dụng.
select set_config('hmt.migration', 'on', false);

do $$
declare
  v_fn regprocedure := 'app.list_campaigns(jsonb, integer, integer)'::regprocedure;
  v_def text := pg_get_functiondef(v_fn);
  v_old constant text := $o$'lead_count', (select count(*) from app.lead l where l.campaign_id = x.id and l.record_status = 'DANG_DUNG'),$o$;
  v_new constant text := $n$'lead_count', (select count(*) from app.lead l where l.campaign_id = x.id and l.record_status = 'DANG_DUNG'),
                     /* Mig 1051: đếm như BC-02 lead_funnel bản mig 896. Cơ hội: chỉ cơ hội NEW đang dùng. */
                     'opportunity_count', (select count(*) from app.lead l join app.opportunity o on o.lead_id = l.id
                                            where l.campaign_id = x.id and l.record_status = 'DANG_DUNG' and o.record_status = 'DANG_DUNG'
                                              and o.opportunity_kind = 'NEW'),
                     /* Đăng ký học: số lead có cơ hội (gốc hoặc Renew) ở L8, mỗi lead một lần. */
                     'enrolled_count', (select count(distinct l.id) from app.lead l join app.opportunity o on o.lead_id = l.id
                                         where l.campaign_id = x.id and l.record_status = 'DANG_DUNG' and o.record_status = 'DANG_DUNG'
                                           and o.stage_code = 'L8'),$n$;
  v_n integer := (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old);
begin
  if v_n <> 1 then raise exception 'Mig 1051: % chỗ thay khớp % lần (phải đúng 1)', v_fn, v_n; end if;
  execute replace(v_def, v_old, v_new);
end $$;

-- ---------------------------------------------------------------------------
-- app.update_campaign(id, tên, ngày bắt đầu, ngày kết thúc): sửa tên và ngày chạy của chiến dịch.
-- Ai gọi: Admin hoặc người tạo chiến dịch (như set_campaign_active). Kết quả: không trả gì.
-- Luật (docs/spec R-CRM-11, như create_campaign):
--   * tên bắt buộc (HMT_CHIEN_DICH_TEN);
--   * ngày kết thúc không trước ngày bắt đầu (HMT_CHIEN_DICH_NGAY_SAI);
--   * tên không trùng chiến dịch khác (HMT_CHIEN_DICH_TRUNG).
-- Lead đã gắn giữ chiến dịch; nhật ký sửa do trigger audit của bảng ghi.
-- ---------------------------------------------------------------------------
create or replace function app.update_campaign(p_id uuid, p_name text, p_starts_on date default null, p_ends_on date default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  c app.campaign;
  v_name text := nullif(btrim(coalesce(p_name, '')), '');
begin
  if not app.is_crm_user() then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền sửa chiến dịch.');
  end if;
  select * into c from app.campaign where id = p_id for update;
  if c.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy chiến dịch.');
  end if;
  -- Luật quyền: Admin hoặc người tạo.
  if not ('ADMIN' = any (app.current_roles()) or c.created_by = auth.uid()) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ Admin hoặc người tạo chiến dịch được sửa.');
  end if;
  -- Luật: tên bắt buộc.
  if v_name is null then
    perform app.raise_error('HMT_CHIEN_DICH_TEN', 'Nhập tên chiến dịch.');
  end if;
  -- Luật: ngày kết thúc không trước ngày bắt đầu.
  if p_starts_on is not null and p_ends_on is not null and p_ends_on < p_starts_on then
    perform app.raise_error('HMT_CHIEN_DICH_NGAY_SAI', 'Ngày kết thúc không được trước ngày bắt đầu.');
  end if;
  -- Luật: tên không trùng chiến dịch khác.
  if exists (select from app.campaign where lower(name) = lower(v_name) and id <> p_id) then
    perform app.raise_error('HMT_CHIEN_DICH_TRUNG', 'Đã có chiến dịch trùng tên này.');
  end if;
  update app.campaign set name = v_name, starts_on = p_starts_on, ends_on = p_ends_on where id = p_id;
end;
$$;
revoke execute on function app.update_campaign(uuid, text, date, date) from public, anon;
grant execute on function app.update_campaign(uuid, text, date, date) to authenticated;

select set_config('hmt.migration', '', false);
