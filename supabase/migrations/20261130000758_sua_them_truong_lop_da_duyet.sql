-- Migration 758 (Code A, 30/11/2026, thẻ A-30-24; anh Trường chốt phương án B 30/11): sửa thêm trường ở lớp Đã duyệt.
-- Mở thêm ở Đã duyệt: mã lớp cũ, khung chương trình, bài bắt đầu, hình thức học, nhóm lớp (cùng CSKH phụ trách, sĩ số tối đa đã mở).
-- Nhóm lớp đổi được cả ở Nháp, Từ chối (trước đây chỉ chọn được lúc tạo). Vẫn khoá ở Đã duyệt: sáu trường tạo mã, tổng số buổi,
-- ngày khai giảng. «Tổ chức lớp» suy từ phân loại nên không có gì để sửa; lớp không có trường ghi chú.
-- Luật: R-LOP-02, R-LOP-07, R-LOP-14. Quyền giữ như cũ (Lớp · Sửa theo cơ sở). Không đổi trạng thái lớp.

-- ---------------------------------------------------------------------------
-- Gắn một lớp đã có vào nhóm: cùng điều kiện với lúc tạo lớp (R-LOP-14, migration 589), bỏ qua chính lớp đó. Hàm nội bộ.
-- ---------------------------------------------------------------------------
create or replace function app.assert_class_group_join(p_class_id uuid, p_group_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  c app.class;
  g app.class_group;
begin
  select * into c from app.class where id = p_class_id;
  -- Khoá dòng nhóm để hai lớp cùng môn không vào một nhóm cùng lúc.
  select * into g from app.class_group where id = p_group_id for update;
  if g.id is null or g.branch_id <> c.branch_id or g.grade_code <> c.grade_code or c.subject_code not in ('DAI', 'HINH') then
    perform app.raise_error('HMT_LOP_NHOM_SAI', 'Nhóm lớp phải cùng cơ sở, cùng khối và chỉ gồm lớp Đại hoặc Hình.');
  end if;
  if exists (select from app.class k where k.group_id = g.id and k.id <> c.id and k.subject_code = c.subject_code and k.status_code <> 'HUY') then
    perform app.raise_error('HMT_LOP_NHOM_TRUNG_MON', 'Nhóm lớp này đã có một lớp cùng môn.');
  end if;
end;
$$;
revoke execute on function app.assert_class_group_join(uuid, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- app.save_class_info(lớp, dữ liệu): sửa thông tin lớp. Chỉ khoá nào được gửi mới đổi.
-- Gọi: người có Lớp · Sửa ở cơ sở của lớp. Nháp, Từ chối: mọi trường dưới đây. Đã duyệt: trừ ngày khai giảng, tổng số buổi.
-- Trạng thái khác: khoá (Time Table sửa bằng app.save_class_timetable). Mỗi lần lưu ghi một sự kiện «SUA», giữ nguyên trạng thái.
-- ---------------------------------------------------------------------------
create or replace function app.save_class_info(p_id uuid, p_data jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  c app.class;
  v_mode text := nullif(p_data ->> 'delivery_mode_code', '');
  v_group uuid := nullif(p_data ->> 'group_id', '')::uuid;
begin
  select * into c from app.class where id = p_id for update;
  if c.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy lớp.');
  end if;
  perform app.assert_can('CLASS', 'SUA', c.branch_id);
  if c.status_code not in ('NHAP', 'TU_CHOI', 'DA_DUYET') then
    perform app.raise_error('HMT_LOP_DA_KHOA', 'Chỉ sửa thông tin lớp ở Nháp, Từ chối hoặc Đã duyệt.');
  end if;
  -- Luật R-LOP-02: lớp Đã duyệt chỉ sửa các trường được mở.
  if c.status_code = 'DA_DUYET' and exists (select from jsonb_object_keys(p_data) k
       where k not in ('max_students', 'cskh_id', 'legacy_ref', 'curriculum_ref', 'start_lesson', 'delivery_mode_code', 'group_id')) then
    perform app.raise_error('HMT_LOP_DA_KHOA',
      'Lớp đã duyệt không sửa được ngày khai giảng, tổng số buổi và các trường tạo mã lớp.');
  end if;
  -- Chỉ kiểm giá trị mới đổi: lớp đang mang giá trị đã ngừng dùng vẫn lưu được các trường khác.
  if v_mode is not null and v_mode is distinct from c.delivery_mode_code then
    perform app.assert_catalog_code_active('CLASS_DELIVERY', v_mode);
  end if;
  -- Luật R-LOP-07: lớp chung không được xoá trống khung chương trình đã có.
  if p_data ? 'curriculum_ref' and nullif(btrim(p_data ->> 'curriculum_ref'), '') is null
     and nullif(btrim(c.curriculum_ref), '') is not null and c.class_type_code <> 'LR' then
    perform app.raise_error('HMT_LOP_THIEU_KHUNG_CHUONG_TRINH', 'Lớp chung bắt buộc có khung chương trình.');
  end if;
  -- Luật R-LOP-14: đổi sang nhóm khác thì kiểm nhóm; gửi trống là bỏ khỏi nhóm.
  if p_data ? 'group_id' and v_group is not null and v_group is distinct from c.group_id then
    perform app.assert_class_group_join(c.id, v_group);
  end if;
  update app.class set
    max_students = coalesce((p_data ->> 'max_students')::integer, max_students),
    start_date = coalesce((p_data ->> 'start_date')::date, start_date),
    total_sessions = coalesce((p_data ->> 'total_sessions')::integer, total_sessions),
    curriculum_ref = case when p_data ? 'curriculum_ref' then nullif(btrim(p_data ->> 'curriculum_ref'), '') else curriculum_ref end,
    start_lesson = case when p_data ? 'start_lesson' then nullif(p_data ->> 'start_lesson', '') else start_lesson end,
    cskh_id = case when p_data ? 'cskh_id' then nullif(p_data ->> 'cskh_id', '')::uuid else cskh_id end,
    legacy_ref = case when p_data ? 'legacy_ref' then nullif(p_data ->> 'legacy_ref', '') else legacy_ref end,
    group_id = case when p_data ? 'group_id' then v_group else group_id end,
    delivery_mode_code = coalesce(v_mode, delivery_mode_code)
   where id = p_id;
  perform app.class_add_event(p_id, 'SUA', c.status_code, c.status_code);
end;
$$;
