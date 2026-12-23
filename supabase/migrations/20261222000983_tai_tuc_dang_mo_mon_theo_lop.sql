-- 983 (Soi UX CSKH Lô 9, Chat cấp số 22:14): Tái tục.
-- (1) app.upsale_filtered (chép bản 710): thêm khoá lọc 'open' = «Đang mở» = closed_at rỗng (định nghĩa «phiếu đang mở» của mig 713;
--     closed_at do các hàm chuyển giai đoạn ghi theo app.upsale_is_closed). app.upsale_is_closed giữ là hàm trong.
-- (2) app.upsale_enrollments (chép bản 712): Môn lấy theo lớp trước rồi mới tới ghi danh, để bản ghi phiếu khớp danh sách (dòng danh sách đã lấy môn của lớp từ 710).
-- Phụ huynh, Môn, Liên hệ gần nhất của dòng danh sách đã có từ 710 (app.upsale_row_extra); 983 không đổi, chỉ giao diện hiện ra.
-- Không đổi bảng, ma trận quyền, đợt quét sinh phiếu. SQL động: không.
select set_config('hmt.migration', 'on', false);

create or replace function app.upsale_filtered(p_filters jsonb)
returns table (id uuid, stage_code text, expected_end_date date, created_at timestamptz)
language sql
stable
set search_path = ''
as $$
  select t.id, t.stage_code, v.expected_end_date, t.created_at
    -- Tính một lượt cho mọi phiếu người gọi xem được (trả đúng tập phiếu RLS cho thấy), rồi tra phiếu theo khoá chính.
    from app.upsale_live(null) v
    join app.upsale_ticket t on t.id = v.ticket_id
   where (p_filters ->> 'stage_code' is null or t.stage_code = p_filters ->> 'stage_code')
     and (p_filters ->> 'branch_id' is null or t.branch_id = (p_filters ->> 'branch_id')::uuid)
     and (nullif(p_filters ->> 'owner', '') is null
          or (p_filters ->> 'owner' = 'mine' and t.owner_id = auth.uid())
          or (p_filters ->> 'owner' = 'unassigned' and t.owner_id is null))
     and (nullif(p_filters ->> 'campaign_month', '') is null or to_char(v.expected_end_date, 'YYYY-MM') = p_filters ->> 'campaign_month')
     and (coalesce((p_filters ->> 'risk')::boolean, false) = false or t.risk_flag)
     -- 983 (Soi UX TT-01): lọc nhanh «Đang mở» = phiếu chưa kết thúc (closed_at rỗng, như mig 713: L5 và L8C có closed_at).
     and (coalesce((p_filters ->> 'open')::boolean, false) = false or t.closed_at is null)
     -- C69 (Group By): mở nhóm theo người phụ trách cụ thể và nhóm con.
     and (nullif(p_filters ->> 'owner_id', '') is null or t.owner_id = (p_filters ->> 'owner_id')::uuid)
     and (nullif(p_filters ->> 'substage_code', '') is null or t.substage_code = p_filters ->> 'substage_code')
     -- Tìm chữ: chỉ khi có chữ mới tra tên học sinh, mã lớp (không nối hai bảng cho từng dòng khi không tìm).
     and (nullif(btrim(coalesce(p_filters ->> 'q', '')), '') is null
          or t.code ilike '%' || btrim(p_filters ->> 'q') || '%'
          or exists (select from app.student s where s.id = t.student_id and s.full_name ilike '%' || btrim(p_filters ->> 'q') || '%')
          or exists (select from app.class c where c.id = t.class_id and c.code ilike '%' || btrim(p_filters ->> 'q') || '%'));
$$;


create or replace function app.upsale_enrollments(t app.upsale_ticket)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  -- 983 (Soi UX TT-02): Môn lấy theo LỚP trước (như dòng danh sách, app.upsale_row_extra), ghi danh chỉ khi lớp không có môn.
  select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'code', e.code, 'status_code', e.status_code,
           'hours_left', coalesce((select sum(h.hours) from app.hour_ledger h where h.enrollment_id = e.id), 0),
           'subject_code', coalesce(c.subject_code, e.subject_code), 'expected_end_date', app.enrollment_expected_end(e.id))
           order by e.code), '[]'::jsonb)
    from app.enrollment e
    join app.enrollment_class ec on ec.enrollment_id = e.id and ec.class_id = t.class_id and ec.end_date is null
    join app.class c on c.id = ec.class_id
   where e.student_id = t.student_id;
$$;

