-- Migration 826 (KHO 5.14, Chat giao 11/12 15:10): app.session_overview trả thêm class_name, branch_name cho đầu trang buổi của
-- cổng Giáo viên (RS-511 L5, L6). Chỉ THÊM khoá; tên phòng (room_name) đã có từ 734. KHÔNG trả học phí, số điện thoại, ghi chú
-- vận hành (R-GV-13). Quyền không đổi: kiểm trong session_overview_base. Chỉ mục: không thêm (đọc theo khoá chính).

-- app.class_title(lớp): tên hiển thị của lớp, cùng cách ghép với tiêu đề màn Lớp CRM (LOP-09, classTitleLabel):
-- «<môn> <khối> · <loại lớp viết thường> <trình độ>», ví dụ «Đại số 9 · cơ bản A»; phần trống thì bỏ. Nội bộ, nơi gọi đã kiểm quyền.
create or replace function app.class_title(p_class_id uuid)
returns text
language sql
stable
set search_path = ''
as $$
  select concat_ws(' · ',
           concat_ws(' ', coalesce(sub.name, c.subject_code), regexp_replace(c.grade_code, '^K0?', '')),
           nullif(concat_ws(' ', nullif(lower(ct.name), ''), nullif(lv.name, '')), ''))
    from app.class c
    left join app.catalog_item sub on sub.catalog_code = c.subject_catalog and sub.code = c.subject_code
    left join app.catalog_item ct on ct.catalog_code = c.class_type_catalog and ct.code = c.class_type_code
    left join app.catalog_item lv on lv.catalog_code = c.level_catalog and lv.code = c.level_code
   where c.id = p_class_id;
$$;
revoke all on function app.class_title(uuid) from public, anon, authenticated;

-- app.session_overview(buổi): tiến độ các việc của buổi kèm phòng, giáo viên, trợ giảng (734), class_id (767), tổng số buổi và
-- buổi trước (825), tên lớp và tên cơ sở của buổi (826). Ai gọi: người được xem buổi. Luật R-GV-08, R-GV-13: quyền kiểm trong
-- session_overview_base (gọi trước, bị chặn thì dừng).
create or replace function app.session_overview(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_overview jsonb;
begin
  v_overview := app.session_overview_base(p_session_id);
  return v_overview || app.session_people(p_session_id) || app.session_previous(p_session_id)
         || (select jsonb_build_object('class_id', s.class_id, 'class_name', app.class_title(s.class_id),
                                       'branch_name', (select b.name from app.branch b where b.id = s.branch_id))
               from app.class_session s where s.id = p_session_id);
end;
$$;
revoke all on function app.session_overview(uuid) from public, anon;
grant execute on function app.session_overview(uuid) to authenticated;
