-- Migration 1041 (Code D, 23/12/2026; Chat 13:33 cấp số; Soi UX Đào tạo dòng 118 phần 2): LOP-05 Sửa lớp đã duyệt, «Xem trước số buổi đổi»
-- nêu rõ buổi nào bị thay và buổi nào sẽ sinh theo Time Table mới, kèm số buổi sinh mới (trước chỉ đếm buổi bị thay, «sinh mới» luôn 0).
-- app.preview_class_timetable_change (mới, CHỈ ĐỌC): tính bằng các hàm dựng lịch sẵn có (app.class_normalize_slots, app.compute_class_schedule),
-- cùng luật với app.save_class_timetable + app.generate_class_sessions; không ghi gì, không sinh thử rồi huỷ.
-- Không đổi bảng, không đổi hàm cũ. Chỉ mục: không thêm (class_session đọc theo class_id, có chỉ mục).

select set_config('hmt.migration', 'on', false);

-- app.preview_class_timetable_change(lớp, khung giờ mới, áp dụng từ ngày): xem trước đổi Time Table của lớp Đã duyệt.
-- Ai gọi: người sửa được lớp (CLASS · Sửa của cơ sở lớp), như app.save_class_timetable.
-- Kết quả: {apply_from, replaced, created, before: [{session_no, session_date, start_time, end_time, teacher_name}],
--           after: [{session_date, start_time, end_time, teacher_name}]}; hai danh sách tối đa list_page_size_default dòng (đếm đủ ở replaced, created).
-- Luật áp dụng: R-LOP-10 (buổi Nháp từ ngày áp dụng, chưa chỉnh lẻ tay thì bị thay; ngày áp dụng không sớm hơn hôm nay); số buổi sinh mới
-- = tổng số buổi − buổi đã học trước khi nạp − buổi chính còn giữ (mig 817; học bù, bổ trợ không chiếm số, A-23-18); bỏ ngày nghỉ (compute_class_schedule).
create or replace function app.preview_class_timetable_change(p_id uuid, p_slots jsonb, p_apply_from date)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  c app.class;
  v_slots jsonb;
  v_from date;
  v_kept integer;
  v_new integer;
  v_limit integer := app.get_setting_int('list_page_size_default');
begin
  select * into c from app.class where id = p_id;
  if c.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy lớp.');
  end if;
  perform app.assert_can('CLASS', 'SUA', c.branch_id);
  -- Luật: chỉ lớp Đã duyệt mới có buổi để đổi (lớp chưa duyệt sửa Time Table không sinh buổi).
  if c.status_code <> 'DA_DUYET' then
    perform app.raise_error('HMT_LOP_DA_KHOA', 'Chỉ lớp đã duyệt mới xem trước được buổi đổi theo Time Table.');
  end if;
  -- Luật R-LOP-10: áp dụng từ ngày không sớm hơn hôm nay. Ra soát 14:13: dùng đúng mốc «hôm nay» của app.save_class_timetable
  -- (current_date) để xem trước và Lưu không bao giờ lệch nhau (Lưu chặn ngày nào thì xem trước chặn đúng ngày đó).
  v_from := coalesce(p_apply_from, current_date);
  if v_from < current_date then
    perform app.raise_error('HMT_LOP_NGAY_AP_DUNG_SAI', 'Ngày áp dụng không được sớm hơn hôm nay.');
  end if;
  v_slots := app.class_normalize_slots(c.branch_id, c.start_date, p_slots);

  -- Luật số buổi sinh mới (như generate_class_sessions): buổi chính còn giữ là buổi sống không bị thay.
  select count(*) into v_kept from app.class_session s
   where s.class_id = p_id and s.status_code in ('NHAP', 'DA_CHOT', 'DONE', 'HUY_CO_PHI') and app.session_type_numbered(s.type_code)
     and not (s.status_code = 'NHAP' and not s.is_manual and s.session_date >= v_from);
  v_new := greatest(c.total_sessions - c.legacy_sessions_done - v_kept, 0);

  return jsonb_build_object(
    'apply_from', v_from,
    'replaced', (select count(*) from app.class_session s
                  where s.class_id = p_id and s.status_code = 'NHAP' and not s.is_manual and s.session_date >= v_from),
    'created', (select count(*) from app.compute_class_schedule(c.branch_id, greatest(v_from, c.start_date), v_new, v_slots)),
    'before', coalesce((
      select jsonb_agg(jsonb_build_object('session_no', b.session_no, 'session_date', b.session_date, 'start_time', b.start_time,
                                          'end_time', b.end_time, 'teacher_name', app.staff_display_name(b.teacher_id))
                       order by b.session_date, b.start_time)
        from (select s.* from app.class_session s
               where s.class_id = p_id and s.status_code = 'NHAP' and not s.is_manual and s.session_date >= v_from
               order by s.session_date, s.start_time limit v_limit) b), '[]'::jsonb),
    'after', coalesce((
      select jsonb_agg(jsonb_build_object('session_date', a.session_date, 'start_time', a.start_time, 'end_time', a.end_time,
                                          'teacher_name', case when v_slots -> a.slot_no ->> 'teacher_id' is not null
                                                               then app.staff_display_name((v_slots -> a.slot_no ->> 'teacher_id')::uuid) end)
                       order by a.session_date, a.start_time)
        from (select * from app.compute_class_schedule(c.branch_id, greatest(v_from, c.start_date), v_new, v_slots) x
               order by x.session_date, x.start_time limit v_limit) a), '[]'::jsonb));
end;
$$;
revoke execute on function app.preview_class_timetable_change(uuid, jsonb, date) from public, anon;
grant execute on function app.preview_class_timetable_change(uuid, jsonb, date) to authenticated;
