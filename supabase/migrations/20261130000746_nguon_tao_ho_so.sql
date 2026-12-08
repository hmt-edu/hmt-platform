-- D-30-10 phần 2: dòng nguồn tạo và «Cập nhật lần cuối … bởi …» ở hồ sơ phụ huynh, học sinh. Chỉ THÊM một hàm đọc; không đổi bảng, không đổi dữ liệu.
-- Không bảng nào lưu nguồn tạo. Suy ra từ giờ tạo: cột created_at do app.tg_fill_standard_columns đặt bằng now() (giờ của giao dịch), nên hồ sơ sinh ra
-- cùng một giao dịch với cơ hội, phiếu kiểm tra, buổi học thử (R-CRM-27) có created_at trùng khít; hồ sơ sinh lúc duyệt đơn trùng approved_at của đơn.
-- Không khớp trường hợp nào thì trả origin_type null (màn hiện «—»), không đoán.

-- app.get_record_origin(loại 'PARENT' | 'STUDENT', id). Ai gọi: người xem được hồ sơ đó.
-- Trả {origin_type: NHAP_DU_LIEU | CO_HOI | PHIEU_TEST | HOC_THU | DON_HANG | null, origin_code, created_at, updated_at, updated_by_name}.
-- Về nhân sự chỉ trả tên hiển thị, không email, số điện thoại, mã tài khoản.
create or replace function app.get_record_origin(p_kind text, p_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  p app.parent;
  s app.student;
  v_type text;
  v_code text;
begin
  if p_kind = 'PARENT' then
    -- Luật quyền xem hồ sơ (R-CRM-26): gọi đúng hàm đọc hồ sơ để hai nơi không bao giờ lệch; không đủ quyền thì hàm đó báo lỗi.
    perform app.get_parent_record(p_id);
    select * into p from app.parent where id = p_id;
    if p.legacy_ref is not null or p.opportunity_import then
      v_type := 'NHAP_DU_LIEU';
    else
      select o.code into v_code from app.opportunity o
       where o.parent_id = p.id and o.created_at = p.created_at order by o.code limit 1;
      if v_code is not null then v_type := 'CO_HOI'; end if;
    end if;
    return jsonb_build_object('origin_type', v_type, 'origin_code', v_code, 'created_at', p.created_at,
                              'updated_at', p.updated_at, 'updated_by_name', app.staff_display_name(p.updated_by));
  elsif p_kind = 'STUDENT' then
    perform app.get_student_record(p_id);
    select * into s from app.student where id = p_id;
    if s.legacy_ref is not null then
      v_type := 'NHAP_DU_LIEU';
    else
      select t.code into v_code from app.student_test t
       where t.student_id = s.id and t.created_at = s.created_at order by t.code limit 1;
      if v_code is not null then
        v_type := 'PHIEU_TEST';
      else
        -- Học thử: mã trả về là mã cơ hội của em.
        select o.code into v_code from app.session_attendance a join app.opportunity o on o.id = a.trial_opportunity_id
         where a.student_id = s.id and a.is_trial and a.created_at = s.created_at order by o.code limit 1;
        if v_code is not null then
          v_type := 'HOC_THU';
        else
          select o.code into v_code from app.sales_order_line l join app.sales_order o on o.id = l.order_id
           where l.student_id = s.id and o.approved_at = s.created_at order by o.code limit 1;
          if v_code is not null then v_type := 'DON_HANG'; end if;
        end if;
      end if;
    end if;
    return jsonb_build_object('origin_type', v_type, 'origin_code', v_code, 'created_at', s.created_at,
                              'updated_at', s.updated_at, 'updated_by_name', app.staff_display_name(s.updated_by));
  end if;
  perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy loại hồ sơ.');
  return null;
end;
$$;

revoke execute on function app.get_record_origin(text, uuid) from public, anon, authenticated;
grant execute on function app.get_record_origin(text, uuid) to authenticated;
