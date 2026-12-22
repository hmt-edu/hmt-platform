-- Migration 937 (lỗi CHẶN Soi UX 22/12, Chat 12:48 và 13:05): chạy đợt Lên khối (KH-08) phải chọn MỘT cơ sở rõ ràng.
-- Trước đây bỏ trống cơ sở thì chạy «Mọi cơ sở» trong khi người dùng đang xem một cơ sở.
-- app.run_grade_promotion(bộ lọc, em loại trừ, số em xác nhận): ai gọi: Admin (đã qua hai bước). Luật mới:
--   (a) bắt buộc branch_id trong bộ lọc (HMT_LEN_KHOI_CHON_CO_SO);
--   (b) phạm vi: chỉ cơ sở người gọi được sửa ở phân hệ Quản trị (app.can_see_branch ADMIN·SUA);
--   (c) p_expected_count = số em người dùng gõ lại ở hộp xác nhận; khác số em thực sẽ đổi thì từ chối (HMT_LEN_KHOI_SO_LECH),
--       để không chạy theo số cũ khi dữ liệu đã đổi giữa lúc xem và lúc bấm.
-- Giữ nguyên: luật chỉ Admin, chặn lần hai trong năm học (mig 635), hoàn tác đợt (app.undo_grade_promotion).

select set_config('hmt.migration', 'on', false);

drop function if exists app.run_grade_promotion(jsonb, uuid[]);

create or replace function app.run_grade_promotion(
  p_filters jsonb default '{}'::jsonb, p_excluded uuid[] default '{}', p_expected_count integer default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_excluded uuid[] := coalesce(p_excluded, '{}');
  v_batch uuid;
  v_promoted integer;
  v_graduated integer;
  v_excluded_n integer;
  v_done integer;
  v_last timestamptz;
begin
  perform app.assert_account_admin(); -- Luật 1: chỉ Admin.
  -- Luật (a): phải chọn một cơ sở.
  if v_branch is null or not exists (select from app.branch where id = v_branch) then
    perform app.raise_error('HMT_LEN_KHOI_CHON_CO_SO', 'Chọn một cơ sở để chạy đợt lên khối.');
  end if;
  -- Luật (b): chỉ cơ sở trong phạm vi của người gọi.
  if not app.can_see_branch('ADMIN', 'SUA', v_branch) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không chạy được đợt lên khối cho cơ sở này.');
  end if;
  select count(*) into v_excluded_n from app.grade_promotion_candidates(v_branch) c where c.student_id = any (v_excluded);
  select count(*) filter (where c.new_grade is not null), count(*) filter (where c.new_grade is null) into v_promoted, v_graduated
    from app.grade_promotion_candidates(v_branch) c where not (c.student_id = any (v_excluded));
  if v_promoted + v_graduated = 0 then
    -- Chặn lần hai trong năm học: nêu rõ lý do và ngày chạy lần trước (R-KH-08).
    select count(*), max(d.ran_at) into v_done, v_last from app.grade_promotion_done_this_year(v_branch) d;
    if v_done > 0 then
      perform app.raise_error('HMT_DA_LEN_KHOI_NAM_NAY',
        format('Các em đã được lên khối trong năm học này (lần chạy gần nhất %s), không lên thêm. Muốn chạy lại phải hoàn tác đợt trước.',
               to_char(v_last at time zone 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY')));
    end if;
    perform app.raise_error('HMT_KHONG_CO_EM_LEN_KHOI', 'Không có em nào đủ điều kiện lên khối (đang học, đã có khối, chưa tốt nghiệp).');
  end if;
  -- Luật (c): số em xác nhận phải khớp số em sẽ đổi.
  if p_expected_count is null or p_expected_count <> v_promoted + v_graduated then
    perform app.raise_error('HMT_LEN_KHOI_SO_LECH',
      format('Số học sinh xác nhận không khớp số sẽ đổi (%s). Mở lại hộp xác nhận để xem số mới.', v_promoted + v_graduated));
  end if;

  insert into app.grade_promotion_batch (branch_id, promoted_count, graduated_count, excluded_count)
  values (v_branch, v_promoted, v_graduated, v_excluded_n) returning id into v_batch;
  insert into app.grade_promotion_item (batch_id, student_id, old_grade, new_grade)
  select v_batch, c.student_id, c.old_grade, c.new_grade from app.grade_promotion_candidates(v_branch) c where not (c.student_id = any (v_excluded));
  -- Luật 3: tăng một khối; lớp 12 ghi ngày tốt nghiệp (theo giờ Việt Nam), giữ khối.
  update app.student s set grade = coalesce(i.new_grade, s.grade),
                           graduated_on = case when i.new_grade is null then (now() at time zone 'Asia/Ho_Chi_Minh')::date else s.graduated_on end
    from app.grade_promotion_item i where i.batch_id = v_batch and s.id = i.student_id;
  return jsonb_build_object('batch_id', v_batch, 'promoted', v_promoted, 'graduated', v_graduated, 'excluded', v_excluded_n);
end;
$$;
revoke execute on function app.run_grade_promotion(jsonb, uuid[], integer) from public, anon;
grant execute on function app.run_grade_promotion(jsonb, uuid[], integer) to authenticated;

select set_config('hmt.migration', '', false);
