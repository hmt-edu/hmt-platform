-- C-29-02 (Code C, 29/11/2026, anh OK BA Cổng GV 29/11 mục 7.5, 11): cờ Đã xuất ghi thêm người xuất, lúc xuất.
-- Luật: R-V2-38 (một cờ mỗi em mỗi buổi, không lịch sử, chỉ để nhìn), BA mục 11 (CSKH xuất thay được, cờ ghi tên người xuất).
-- Làm gì: thêm cột exported_by, exported_at vào app.session_student_review; app.set_review_exported ghi hai cột này (bỏ cờ thì xoá);
-- hàm đọc app.review_export_marks(buổi) cho màn Buổi dạy và CRM hiện «Đã gửi PH x/y» kèm tên người xuất.
-- Quyền giữ nguyên: người xem được điểm danh của buổi (giáo viên, trợ giảng được phân công; CSKH, vận hành cùng cơ sở).

alter table app.session_student_review
  add column exported_by uuid references app.user_account (id),
  add column exported_at timestamptz;
-- Dòng đã đặt cờ trước migration này chưa có giờ: lấy giờ sửa cuối làm mốc (người xuất để trống: không biết).
update app.session_student_review set exported_at = updated_at where exported and exported_at is null;
-- Luật R-V2-38: có cờ thì có lúc xuất, bỏ cờ thì không còn lúc xuất.
alter table app.session_student_review add constraint session_student_review_exported_mark_chk check (exported = (exported_at is not null));
comment on column app.session_student_review.exported_by is 'Người bấm xuất phiếu lần gần nhất (giáo viên hoặc CSKH xuất thay, BA 11). Trống với dòng cũ trước 29/11.';
comment on column app.session_student_review.exported_at is 'Lúc xuất phiếu lần gần nhất (R-V2-38: chỉ giữ lần gần nhất, không lịch sử).';
-- Chỉ mục (lý do): khoá ngoại exported_by (tra theo người xuất ở báo cáo Gửi PH, BA 10); chỉ dòng đã xuất nên nhỏ.
create index session_student_review_exported_by_idx on app.session_student_review (exported_by) where exported_by is not null;

-- app.set_review_exported(buổi, em, đã xuất): đặt hoặc bỏ cờ Đã xuất (R-V2-38). Được đặt cả sau Done.
-- Ai gọi: người xem được điểm danh của buổi (Điểm danh · Xem trong phạm vi buổi): giáo viên, trợ giảng của buổi; CSKH, vận hành cùng cơ sở.
-- Chép bản 20261111000103, thêm: ghi người xuất và lúc xuất khi đặt cờ; bỏ cờ thì xoá cả hai.
create or replace function app.set_review_exported(p_session_id uuid, p_student_id uuid, p_exported boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_att uuid;
  v_on boolean := coalesce(p_exported, false);
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');
  select id into v_att from app.session_attendance where session_id = p_session_id and student_id = p_student_id and is_active;
  if v_att is null then
    perform app.raise_error('HMT_EM_KHONG_TRONG_DANH_SACH', 'Em không nằm trong danh sách buổi này.');
  end if;
  -- Luật BA 11: cờ ghi tên người xuất (CSKH xuất thay được); R-V2-38: chỉ giữ lần gần nhất.
  insert into app.session_student_review (attendance_id, session_id, branch_id, exported, exported_by, exported_at)
  values (v_att, p_session_id, s.branch_id, v_on, case when v_on then auth.uid() end, case when v_on then now() end)
  on conflict (attendance_id) do update set exported = excluded.exported, exported_by = excluded.exported_by, exported_at = excluded.exported_at;
end;
$$;

-- app.review_export_marks(buổi) -> mảng {student_id, exported_at, exported_by_name}: các em đã xuất phiếu của buổi, kèm người xuất, lúc xuất.
-- Ai gọi: như app.review_exported_students (Điểm danh · Xem trong phạm vi buổi). Tên người xuất là tên nhân viên, không có thông tin phụ huynh (R-GV-13).
create or replace function app.review_export_marks(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');
  return coalesce((
    select jsonb_agg(jsonb_build_object('student_id', a.student_id, 'exported_at', r.exported_at, 'exported_by_name', u.display_name)
                     order by a.student_id)
      from app.session_student_review r
      join app.session_attendance a on a.id = r.attendance_id
      left join app.user_account u on u.id = r.exported_by
     where r.session_id = p_session_id and r.exported and a.is_active), '[]'::jsonb);
end;
$$;
revoke execute on function app.review_export_marks(uuid) from public, anon, authenticated;
grant execute on function app.review_export_marks(uuid) to authenticated;
