-- Migration 992 (Code E, 23/12/2026, Chat cấp số 23:44 22/12; Soi UX Đào tạo dòng 87 CH-05; rủi ro CAO vì đổi hàm ghi cấu hình đào tạo).
-- Khung chương trình Ngừng chỉ xem: trước chỉ chặn ở giao diện (#1705), nay chặn cả ở máy chủ.
--   * app.save_curriculum_lesson (thêm, sửa bài) và app.reorder_curriculum_lessons (đổi thứ tự) báo HMT_KHUNG_NGUNG khi khung Ngừng.
--   * Dùng lại khung (app.set_curriculum_frame_active(id, true), mig 300) không đổi; Tạo bản mới từ khung Ngừng không đổi.
-- Thân hai hàm chép nguyên bản 300 (bản duy nhất), chỉ thêm các dòng ghi «992». Quyền không đổi. Không thêm bảng, chỉ mục.

select set_config('hmt.migration', 'on', false);

-- app.save_curriculum_lesson(khung, bài, tên, gợi ý) -> {id, code}: thêm bài vào cuối khung hoặc sửa tên, gợi ý một bài. Ai gọi: Cấu hình đào tạo · Sửa.
-- Luật: R-LOP-07 (mã bài cấp một lần, không xoá bài); 992: khung Ngừng không sửa được.
create or replace function app.save_curriculum_lesson(p_frame_id uuid, p_lesson_id uuid, p_title text, p_hint text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  f app.curriculum_frame;
  l app.curriculum_lesson;
  v_title text := btrim(coalesce(p_title, ''));
  v_next integer;
  v_id uuid;
  v_code text;
begin
  perform app.assert_curriculum_permission('SUA');
  select * into f from app.curriculum_frame where id = p_frame_id for update;
  if f.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy khung chương trình.');
  end if;
  -- 992: Luật khung Ngừng chỉ xem (Soi UX Đào tạo dòng 87, Chat 23:44 22/12): muốn sửa bài thì Dùng lại khung trước.
  if f.status_code = 'NGUNG' then
    perform app.raise_error('HMT_KHUNG_NGUNG', 'Khung chương trình đang Ngừng. Bấm Dùng lại rồi mới thêm, sửa bài hoặc đổi thứ tự.');
  end if;
  if v_title = '' then
    perform app.raise_error('HMT_THIEU_TEN_BAI', 'Nhập tên bài.');
  end if;
  if p_lesson_id is null then
    -- Thêm vào cuối khung; số mã bài không dùng lại vì bài không bao giờ bị xoá.
    select coalesce(max(substr(code, length(f.code) + 3)::integer), 0) + 1 into v_next from app.curriculum_lesson where frame_id = f.id; -- allow-number: bỏ phần «-B» sau mã khung để đọc số bài
    v_code := f.code || '-B' || lpad(v_next::text, 2, '0'); -- allow-number: độ rộng hai chữ số của số bài trong mã
    insert into app.curriculum_lesson (frame_id, position, code, title, hint)
    values (f.id, coalesce((select max(position) from app.curriculum_lesson where frame_id = f.id), 0) + 1, v_code, v_title, nullif(btrim(coalesce(p_hint, '')), ''))
    returning id into v_id;
  else
    select * into l from app.curriculum_lesson where id = p_lesson_id and frame_id = f.id for update;
    if l.id is null then
      perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy bài học trong khung này.');
    end if;
    update app.curriculum_lesson set title = v_title, hint = nullif(btrim(coalesce(p_hint, '')), '') where id = l.id;
    v_id := l.id;
    v_code := l.code;
  end if;
  return jsonb_build_object('id', v_id, 'code', v_code);
end;
$$;

-- app.reorder_curriculum_lessons(khung, danh sách mã bài mới theo thứ tự) -> void: đổi thứ tự bài. Ai gọi: Cấu hình đào tạo · Sửa.
-- Luật: đủ mọi bài, mỗi bài một lần; 992: khung Ngừng không đổi được.
create or replace function app.reorder_curriculum_lessons(p_frame_id uuid, p_order uuid[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count integer;
  f app.curriculum_frame; -- 992: đọc trạng thái khung để chặn khung Ngừng
begin
  perform app.assert_curriculum_permission('SUA');
  select * into f from app.curriculum_frame where id = p_frame_id for update;
  if f.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy khung chương trình.');
  end if;
  -- 992: Luật khung Ngừng chỉ xem (Soi UX Đào tạo dòng 87, Chat 23:44 22/12): muốn sửa bài thì Dùng lại khung trước.
  if f.status_code = 'NGUNG' then
    perform app.raise_error('HMT_KHUNG_NGUNG', 'Khung chương trình đang Ngừng. Bấm Dùng lại rồi mới thêm, sửa bài hoặc đổi thứ tự.');
  end if;
  select count(*) into v_count from app.curriculum_lesson where frame_id = p_frame_id;
  if p_order is null or coalesce(array_length(p_order, 1), 0) <> v_count
     or (select count(distinct x) from unnest(p_order) x) <> v_count
     or exists (select from unnest(p_order) x where not exists (select from app.curriculum_lesson l where l.id = x and l.frame_id = p_frame_id)) then
    perform app.raise_error('HMT_THU_TU_BAI_SAI', 'Danh sách thứ tự phải gồm đúng tất cả bài của khung, mỗi bài một lần.');
  end if;
  update app.curriculum_lesson l set position = o.n
    from (select x as id, row_number() over () as n from unnest(p_order) x) o
   where l.id = o.id and l.frame_id = p_frame_id and l.position is distinct from o.n;
end;
$$;
