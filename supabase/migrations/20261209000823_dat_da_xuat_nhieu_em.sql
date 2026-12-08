-- Migration 823 (Chat cấp 09/12/2026): đặt dấu Đã xuất phiếu cho nhiều em của một buổi trong MỘT lần gọi.
-- Lý do: màn GV-07X (useMarkExported) gọi app.set_review_exported lặp từng em (vi phạm luật hiệu năng «cấm gọi lặp theo từng dòng»,
-- và nửa chừng lỗi mạng thì một số em có dấu, một số không). Hàm mới chạy một giao dịch, kiểm quyền một lần như bản cũ.
-- Giữ nguyên app.set_review_exported (bản mig 748) cho chỗ khác đang gọi. Không đổi bảng, chỉ mục.

-- app.set_reviews_exported(buổi, mảng em, bật/tắt): đặt cờ Đã xuất phiếu cho các em trong mảng.
-- Ai gọi: như app.set_review_exported (app.assert_session_export_access: giáo viên, trợ giảng của buổi; CSKH, Quản lý cơ sở, Admin
-- trong phạm vi buổi; vai khác HMT_KHONG_CO_QUYEN).
-- Kết quả: số em đã đặt cờ. Luật: R-V2-38 (chỉ giữ lần gần nhất), luật BA 11 (cờ ghi tên người xuất), xem docs/nghiep-vu (mig 727).
create or replace function app.set_reviews_exported(p_session_id uuid, p_student_ids uuid[], p_exported boolean)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_on boolean := coalesce(p_exported, false);
  v_count integer;
begin
  -- Quyền: kiểm một lần cho cả buổi (cùng hàm bản một em dùng).
  s := app.assert_session_export_access(p_session_id);
  -- Luật: mọi em trong mảng phải đang trong danh sách buổi; một em sai thì cả lần gọi không ghi gì (một giao dịch).
  if exists (select from unnest(coalesce(p_student_ids, '{}'::uuid[])) as x (student_id)
              where not exists (select from app.session_attendance a
                                 where a.session_id = p_session_id and a.student_id = x.student_id and a.is_active)) then
    perform app.raise_error('HMT_EM_KHONG_TRONG_DANH_SACH', 'Em không nằm trong danh sách buổi này.');
  end if;
  -- Luật BA 11 + R-V2-38: ghi người, giờ xuất; chỉ giữ lần gần nhất.
  insert into app.session_student_review (attendance_id, session_id, branch_id, exported, exported_by, exported_at)
  select a.id, p_session_id, s.branch_id, v_on, case when v_on then auth.uid() end, case when v_on then now() end
    from app.session_attendance a
   where a.session_id = p_session_id and a.is_active and a.student_id = any (p_student_ids)
  on conflict (attendance_id) do update set exported = excluded.exported, exported_by = excluded.exported_by, exported_at = excluded.exported_at;
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

-- Quyền gọi: chỉ người đã đăng nhập (kiểm quyền chi tiết ở trong hàm).
revoke execute on function app.set_reviews_exported(uuid, uuid[], boolean) from public, anon;
grant execute on function app.set_reviews_exported(uuid, uuid[], boolean) to authenticated;
