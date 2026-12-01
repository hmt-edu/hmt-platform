-- Migration 781 (Code D, 02/12/2026, thẻ D2, anh Trường sửa, Chat duyệt thiết kế và cấp số 01:25, rủi ro CAO).
-- Cờ «Lệch lịch» LƯU SẴN trên dòng xếp lớp (app.enrollment_class) để lọc được, khỏi sót học sinh khi lịch lớp đổi sau lúc xếp lớp.
-- Giữ nguyên luật: ngày vào lớp = «học từ ngày này» (R-GD-06), KHÔNG tự đổi; cờ chỉ ghi các cột cờ, không đụng tiền, buổi, giờ.
-- Lệch = dòng xếp lớp đang mở của ghi danh Đã xếp lớp hoặc Đang học, em CHƯA vào buổi nào của lớp, lớp CÓ buổi hiệu lực, nhưng không có
-- buổi hiệu lực (Nháp, Đã chốt, Done) đúng ngày vào lớp. Đặt và gỡ cờ ở MỘT nơi: constraint trigger hoãn tới cuối giao dịch trên
-- app.class_session, nên phủ mọi đường đổi buổi (sinh lại lịch, huỷ, dời, ticket đổi lịch, đóng lớp, buổi bù) và đường viết sau này.
-- Mọi thay đổi trên app.enrollment_class đã vào nhật ký chung (app.apply_standard).

select set_config('hmt.migration', 'on', false);
alter table app.enrollment_class
  add column schedule_off_at timestamptz,
  add column schedule_off_reason text check (schedule_off_reason in ('HUY_BUOI', 'DOI_BUOI', 'SINH_LAI_LICH', 'LOP_DUNG')),
  add column schedule_off_resolved_at timestamptz,
  add column schedule_off_resolved_by uuid,
  add column schedule_off_resolve_kind text check (schedule_off_resolve_kind in ('TU_HET', 'DOI_NGAY', 'DA_HOC', 'VAN_HANH_XAC_NHAN')),
  add column schedule_off_resolve_note text,
  add check ((schedule_off_at is null) = (schedule_off_reason is null)),
  add check ((schedule_off_resolved_at is null) = (schedule_off_resolve_kind is null));
comment on column app.enrollment_class.schedule_off_at is 'Lúc phát hiện lịch lớp đổi làm ngày vào lớp không còn buổi nào. Null: chưa từng lệch.';
comment on column app.enrollment_class.schedule_off_reason is 'HUY_BUOI (buổi ngày đó bị huỷ), SINH_LAI_LICH (thời khoá biểu sinh lại, ngày đó không còn buổi), DOI_BUOI (buổi dời đi), LOP_DUNG (lớp không còn Đã duyệt).';
comment on column app.enrollment_class.schedule_off_resolved_at is 'Lúc gỡ cờ. Đang lệch = có schedule_off_at và chưa có schedule_off_resolved_at.';
comment on column app.enrollment_class.schedule_off_resolve_kind is 'TU_HET (ngày vào lớp lại có buổi), DOI_NGAY (vận hành chọn lại buổi), DA_HOC (em đã vào buổi), VAN_HANH_XAC_NHAN (vận hành giữ ngày, đã báo phụ huynh).';
create index enrollment_class_schedule_off_idx on app.enrollment_class (class_id) where schedule_off_at is not null and schedule_off_resolved_at is null;
select set_config('hmt.migration', '', false);

-- app.refresh_schedule_flags(lớp): tính lại cờ cho MỘT lớp (nội bộ). Gỡ trước, đặt sau; chỉ ghi dòng thật sự đổi (chạy lại không đổi gì).
-- Đặt cờ khi: chưa từng lệch, hoặc lần gỡ trước là TU_HET, DOI_NGAY (tình huống mới). Vận hành đã xác nhận giữ ngày thì không đặt lại.
create or replace function app.refresh_schedule_flags(p_class_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_class_status text;
  v_has boolean;
begin
  select c.status_code into v_class_status from app.class c where c.id = p_class_id;
  if v_class_status is null then
    return;
  end if;
  select exists (select from app.class_session s where s.class_id = p_class_id and s.status_code in ('NHAP', 'DA_CHOT', 'DONE')) into v_has;

  with st as (
    select ec.id, ec.schedule_off_at,
           exists (select from app.session_attendance sa
                    where sa.enrollment_id = ec.enrollment_id and sa.class_id = ec.class_id and sa.is_active and sa.excluded_reason is null) as attended,
           exists (select from app.class_session s
                    where s.class_id = ec.class_id and s.session_date = ec.start_date and s.status_code in ('NHAP', 'DA_CHOT', 'DONE')) as on_date
      from app.enrollment_class ec
     where ec.class_id = p_class_id and ec.end_date is null
       and ec.schedule_off_at is not null and ec.schedule_off_resolved_at is null
  )
  update app.enrollment_class ec
     set schedule_off_resolved_at = now(),
         schedule_off_resolve_kind = case when st.attended then 'DA_HOC' else 'TU_HET' end
    from st
   where st.id = ec.id and (st.attended or st.on_date);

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
     where st.id = ec.id and not st.attended and not st.on_date;
  end if;
end;
$$;
revoke execute on function app.refresh_schedule_flags(uuid) from public, anon, authenticated;

create or replace function app.tg_class_session_schedule_flag()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform app.refresh_schedule_flags(new.class_id);
  return null;
end;
$$;
revoke execute on function app.tg_class_session_schedule_flag() from public, anon, authenticated;
-- Hoãn tới cuối giao dịch: sinh lại lịch (đánh «đã thay» rồi chèn buổi mới cùng ngày) không đặt cờ nhầm.
create constraint trigger class_session_schedule_flag_ins after insert on app.class_session
  deferrable initially deferred for each row execute function app.tg_class_session_schedule_flag();
create constraint trigger class_session_schedule_flag_upd after update of session_date, status_code on app.class_session
  deferrable initially deferred for each row
  when (old.session_date is distinct from new.session_date or old.status_code is distinct from new.status_code)
  execute function app.tg_class_session_schedule_flag();

-- app.reselect_enrollment_start(ghi danh, ngày): vận hành chọn lại buổi vào lớp cho ghi danh đang lệch (R-GD-06, R-GD-15).
create or replace function app.reselect_enrollment_start(p_enrollment_id uuid, p_start date)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  e app.enrollment;
  ec app.enrollment_class;
begin
  select * into e from app.enrollment where id = p_enrollment_id;
  if e.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ghi danh.');
  end if;
  perform app.assert_can('ENROLLMENT', 'SUA', e.branch_id);
  select * into ec from app.enrollment_class where enrollment_id = e.id and end_date is null for update;
  if ec.id is null or ec.schedule_off_at is null or ec.schedule_off_resolved_at is not null then
    perform app.raise_error('HMT_KHONG_LECH_LICH', 'Ghi danh này không đang lệch lịch.');
  end if;
  -- Chỉ chọn ngày KHÔNG sớm hơn ngày vào lớp cũ: điểm danh được dựng lúc chốt buổi (em bị loại CHUA_TOI_NGAY_VAO nếu ngày vào lớp lúc đó
  -- còn sau ngày buổi); chọn sớm hơn thì buổi đã chốt vẫn loại em, không ai thấy vì cờ đã gỡ.
  if p_start < ec.start_date then
    perform app.raise_error('HMT_NGAY_VAO_LOP_SOM',
      format('Ngày mới không được sớm hơn ngày vào lớp cũ (%s). Muốn vào sớm hơn thì xếp lại qua ticket.', to_char(ec.start_date, 'DD/MM/YYYY')));
  end if;
  perform app.assert_enrol_start_date(ec.class_id, p_start, 'Chọn lại buổi vào lớp');
  perform app.assert_no_time_clash(e.student_id, ec.class_id, p_start, e.id, 'Chọn lại buổi vào lớp');
  update app.enrollment_class
     set start_date = p_start, schedule_off_resolved_at = now(), schedule_off_resolved_by = app.current_actor(),
         schedule_off_resolve_kind = 'DOI_NGAY'
   where id = ec.id;
end;
$$;
revoke execute on function app.reselect_enrollment_start(uuid, date) from public, anon;
grant execute on function app.reselect_enrollment_start(uuid, date) to authenticated;

-- app.confirm_schedule_off(ghi danh, ghi chú): vận hành giữ ngày vào lớp, đã báo phụ huynh. Ghi chú bắt buộc.
create or replace function app.confirm_schedule_off(p_enrollment_id uuid, p_note text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  e app.enrollment;
  ec app.enrollment_class;
begin
  select * into e from app.enrollment where id = p_enrollment_id;
  if e.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ghi danh.');
  end if;
  perform app.assert_can('ENROLLMENT', 'SUA', e.branch_id);
  if btrim(coalesce(p_note, '')) = '' then
    perform app.raise_error('HMT_CAN_GHI_CHU', 'Ghi chú là bắt buộc: nêu đã báo phụ huynh ra sao.');
  end if;
  select * into ec from app.enrollment_class where enrollment_id = e.id and end_date is null for update;
  if ec.id is null or ec.schedule_off_at is null or ec.schedule_off_resolved_at is not null then
    perform app.raise_error('HMT_KHONG_LECH_LICH', 'Ghi danh này không đang lệch lịch.');
  end if;
  update app.enrollment_class
     set schedule_off_resolved_at = now(), schedule_off_resolved_by = app.current_actor(),
         schedule_off_resolve_kind = 'VAN_HANH_XAC_NHAN', schedule_off_resolve_note = btrim(p_note)
   where id = ec.id;
end;
$$;
revoke execute on function app.confirm_schedule_off(uuid, text) from public, anon;
grant execute on function app.confirm_schedule_off(uuid, text) to authenticated;

-- Quét ngược MỘT lần cho dữ liệu hiện có: chỉ ghi các cột cờ (không đổi ngày vào lớp, tiền, buổi, giờ); chạy lại không đổi gì.
-- Số đếm trước và sau ghi ở thông báo của lượt áp migration.
select set_config('hmt.migration', 'on', false);
do $$
declare
  v_before integer;
  v_after integer;
  r record;
begin
  select count(*) into v_before from app.enrollment_class where schedule_off_at is not null and schedule_off_resolved_at is null;
  for r in select distinct ec.class_id from app.enrollment_class ec where ec.end_date is null loop
    perform app.refresh_schedule_flags(r.class_id);
  end loop;
  select count(*) into v_after from app.enrollment_class where schedule_off_at is not null and schedule_off_resolved_at is null;
  raise notice 'mig 781: ghi danh đang lệch lịch, trước quét = %, sau quét = %', v_before, v_after;
end $$;
select set_config('hmt.migration', '', false);
