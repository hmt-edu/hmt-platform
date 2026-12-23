-- Migration 1020 (Code D, 23/12/2026; Chat chốt (a) + (b) lúc 07:57, giao em phần (b); Soi UX Đào tạo vòng 2 dòng 133, 142; rủi ro CAO).
-- Bối cảnh (Migrate 07:54): lớp, ghi danh nạp học dở. Hệ thống chỉ sinh buổi từ sau ngày chốt (21–27/12), chưa lớp nào có buổi Done, nên
--   (1) 420/553 lớp «Chưa khai giảng» dù đã học từ 08/2026; (2) 1.374/1.375 dòng xếp lớp có ngày vào lớp trước buổi đầu được sinh → cờ
--   «Lệch lịch» giả (chip 75 lớp). Phần (a) (Migrate điền số buổi đã học ở vòng nạp 5) làm riêng.
-- Sửa (luật Chat chốt):
--   (1) app.class_operating_status (chép bản 100, bản duy nhất): «Đang học» khi có buổi Done, HOẶC lớp có legacy_sessions_done > 0,
--       HOẶC lớp nạp có ngày khai giảng không sau hôm nay. «Lớp nạp» nhận theo dấu vết: không có buổi nào ngày ≤ ngày khai giảng
--       (lớp nạp chỉ có buổi sinh sau ngày chốt, hoặc chưa có buổi: lớp riêng nạp không lịch). Lớp tạo mới có buổi đầu đúng ngày khai giảng
--       nên không đổi. Giới hạn: lớp mới mà ngày khai giảng không trùng thứ của khung giờ, đã qua ngày khai giảng nhưng chưa tới buổi
--       đầu thì hiện «Đang học» sớm vài ngày (ghi PR).
--   (2) app.refresh_schedule_flags (chép bản 781, bản duy nhất): bỏ qua dòng xếp lớp có ngày vào lớp TRƯỚC ngày hệ thống sinh buổi đầu
--       tiên cho lớp (ngày tạo buổi sớm nhất): không đặt cờ, cờ đang bật thì gỡ (TU_HET). Dùng ngày TẠO, không dùng ngày của buổi, để buổi
--       đúng ngày vào lớp bị dời, huỷ vẫn báo lệch như cũ (bài 781).
--   (3) Gỡ một lần các cờ đang bật thuộc trường hợp (2) (dữ liệu đã nạp), cùng cách (2).
-- Không đổi tiền, giờ, buổi, ngày vào lớp. Không SQL động. Chỉ mục dùng sẵn class_session_class_idx (class_id, …) cho exists, min(),
--   enrollment_class_schedule_off_idx cho (3).

select set_config('hmt.migration', 'on', false);

-- (1)
create or replace function app.class_operating_status(p_class_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
           when c.status_code = 'DA_DONG' then 'DA_KET_THUC'
           when c.status_code <> 'DA_DUYET' then null
           when exists (select from app.class_session s where s.class_id = c.id and s.status_code = 'DONE') then 'DANG_HOC'
           -- Mig 1020: lớp nạp đã học ở hệ thống cũ.
           when c.legacy_sessions_done > 0 then 'DANG_HOC'
           -- Mig 1020: lớp nạp (không có buổi nào ngày ≤ ngày khai giảng) đã tới ngày khai giảng.
           when c.start_date <= (now() at time zone 'Asia/Ho_Chi_Minh')::date
                and not exists (select from app.class_session s where s.class_id = c.id and s.session_date <= c.start_date) then 'DANG_HOC'
           else 'CHUA_KHAI_GIANG'
         end
    from app.class c where c.id = p_class_id;
$$;
revoke execute on function app.class_operating_status(uuid) from public, anon, authenticated;

-- (2) Chép bản 781, thêm v_first và hai điều kiện (đánh dấu «Mig 1020»).
create or replace function app.refresh_schedule_flags(p_class_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_class_status text;
  v_has boolean;
  v_first date;
begin
  select c.status_code into v_class_status from app.class c where c.id = p_class_id;
  if v_class_status is null then
    return;
  end if;
  select exists (select from app.class_session s where s.class_id = p_class_id and s.status_code in ('NHAP', 'DA_CHOT', 'DONE')) into v_has;
  -- Mig 1020: ngày hệ thống sinh buổi đầu tiên cho lớp (ngày TẠO buổi sớm nhất, giờ Việt Nam; mọi tình trạng). Không dùng ngày của buổi:
  -- buổi dời, huỷ đúng ngày vào lớp vẫn phải báo lệch (bài 781). Ngày vào lớp trước ngày đó = em vào lớp từ trước khi lớp có lịch trên
  -- hệ thống (lớp nạp học dở), không có buổi nào bị dời. Chưa có buổi thì null (v_has sai, không đặt cờ).
  select min((s.created_at at time zone 'Asia/Ho_Chi_Minh')::date) into v_first from app.class_session s where s.class_id = p_class_id;

  with st as (
    select ec.id, ec.schedule_off_at,
           exists (select from app.session_attendance sa
                    where sa.enrollment_id = ec.enrollment_id and sa.class_id = ec.class_id and sa.is_active and sa.excluded_reason is null) as attended,
           exists (select from app.class_session s
                    where s.class_id = ec.class_id and s.session_date = ec.start_date and s.status_code in ('NHAP', 'DA_CHOT', 'DONE')) as on_date,
           -- Mig 1020: ngày vào lớp trước ngày hệ thống sinh buổi đầu tiên cho lớp (lớp nạp học dở) thì không lệch.
           ec.start_date < v_first as before_first
      from app.enrollment_class ec
     where ec.class_id = p_class_id and ec.end_date is null
       and ec.schedule_off_at is not null and ec.schedule_off_resolved_at is null
  )
  update app.enrollment_class ec
     set schedule_off_resolved_at = now(),
         schedule_off_resolve_kind = case when st.attended then 'DA_HOC' else 'TU_HET' end
    from st
   where st.id = ec.id and (st.attended or st.on_date or st.before_first);

  if v_has then
    with st as (
      select ec.id,
             exists (select from app.session_attendance sa
                      where sa.enrollment_id = ec.enrollment_id and sa.class_id = ec.class_id and sa.is_active and sa.excluded_reason is null) as attended,
             exists (select from app.class_session s
                      where s.class_id = ec.class_id and s.session_date = ec.start_date and s.status_code in ('NHAP', 'DA_CHOT', 'DONE')) as on_date,
             case when v_class_status <> 'DA_DUYET' then 'LOP_DUNG'
                  when exists (select from app.class_session s where s.class_id = ec.class_id and s.session_date = ec.start_date
                                  and s.status_code in ('HUY_CO_PHI', 'HUY_KHONG_PHI')) then 'HUY_BUOI'
                  when exists (select from app.class_session s where s.class_id = ec.class_id and s.session_date = ec.start_date
                                  and s.status_code = 'DA_THAY') then 'SINH_LAI_LICH'
                  else 'DOI_BUOI' end as reason
        from app.enrollment_class ec
        join app.enrollment e on e.id = ec.enrollment_id
       where ec.class_id = p_class_id and ec.end_date is null and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')
         and (ec.schedule_off_at is null
              or (ec.schedule_off_resolved_at is not null and ec.schedule_off_resolve_kind in ('TU_HET', 'DOI_NGAY')))
    )
    update app.enrollment_class ec
       set schedule_off_at = now(), schedule_off_reason = st.reason,
           schedule_off_resolved_at = null, schedule_off_resolved_by = null, schedule_off_resolve_kind = null, schedule_off_resolve_note = null
      from st
     where st.id = ec.id and not st.attended and not st.on_date
       -- Mig 1020: ngày vào lớp trước ngày hệ thống sinh buổi đầu tiên cho lớp thì không đặt cờ (không có buổi nào bị huỷ, dời).
       and ec.start_date >= v_first;
  end if;
end;
$$;
revoke execute on function app.refresh_schedule_flags(uuid) from public, anon, authenticated;

-- (3) Gỡ cờ đang bật của dòng xếp lớp có ngày vào lớp trước buổi đầu tiên của lớp (cùng luật (2)).
update app.enrollment_class ec
   set schedule_off_resolved_at = now(), schedule_off_resolve_kind = 'TU_HET'
 where ec.schedule_off_at is not null and ec.schedule_off_resolved_at is null
   and ec.start_date < (select min((s.created_at at time zone 'Asia/Ho_Chi_Minh')::date) from app.class_session s where s.class_id = ec.class_id);

select set_config('hmt.migration', '', false);
