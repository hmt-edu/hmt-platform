-- Migration 870 (Code B, việc đối soát lớp 3 «staging ↔ gốc», Chat duyệt thiết kế 14/12/2026 02:22).
-- Hàm CHỈ ĐỌC app.import_export_check: trả cơ hội / phiếu test đã nạp của MỘT cơ sở để công cụ scripts/doi-soat so từng dòng với bảng TRUY_VET của Apps Script gom.
-- Cần 850 (external_order_closed_on, nhóm con L8D) và 851 (study_mode_code) đã gộp trước.
-- Không đổi cấu trúc bảng, không chỉ mục mới: tra theo branch_id, legacy_ref đã có chỉ mục khung chung (legacy_ref_idx) và chỉ mục branch của bảng.

-- app.import_export_check(p_branch_code, p_kind, p_salt, p_after, p_limit): xuất kiểm tra dữ liệu đã nạp.
-- Ai gọi: Admin (ADMIN·XEM), như app.import_run_report (816). Không ghi gì.
-- Đầu vào: p_branch_code (CS1…), p_kind = COHOI | PHIEUTEST | TONG_KIEM, p_salt (chuỗi muối từ 8 ký tự; mỗi lần đối soát chọn ngẫu nhiên, KHÔNG lưu),
--   p_after (ref_hash dòng cuối trang trước, trống = trang đầu), p_limit (mặc định và tối đa 500).
-- Kết quả: {kind, co_so, rows:[…], next_after, con_nua}; TONG_KIEM: {kind, co_so, tong:{…}}.
-- Tên danh mục (…_ten) trả cạnh mã để công cụ so theo tên như bảng TRUY_VET ghi (Chat chốt 14/12 02:58); tên danh mục không phải dữ liệu cá nhân.
-- Luật chống lộ dữ liệu cá nhân: KHÔNG trả mã cũ (mã cũ cơ hội là SĐT phụ huynh; mã cũ phiếu test có tên em), tên phụ huynh, tên học sinh, ghi chú.
--   Ghép dòng bằng ref_hash = sha256(muối || mã cũ) dạng hex; sdt_4 = 4 số cuối SĐT chỉ để người đọc báo cáo truy dòng. Người phụ trách, GV chấm là tên đăng nhập nhân viên.
-- Phân trang theo khoá (sắp theo ref_hash) thay vì offset để ổn định khi đang nạp. Trần trang cao hơn danh sách giao diện vì đây là công cụ Admin chạy bằng máy
--   (nhiều nghìn dòng mỗi cơ sở), không phải màn danh sách; giao diện vẫn theo list_page_size_max.
create or replace function app.import_export_check(
  p_branch_code text, p_kind text, p_salt text, p_after text default null, p_limit integer default 500) -- allow-number: trần trang công cụ Admin (Chat duyệt 14/12)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branch uuid;
  v_kind text := upper(btrim(coalesce(p_kind, '')));
  v_limit integer := least(greatest(coalesce(p_limit, 500), 1), 500); -- allow-number: trần trang công cụ Admin (Chat duyệt 14/12)
  v_rows jsonb;
  v_next text;
  v_more boolean := false;
begin
  -- Luật quyền: chỉ Admin.
  if not app.has_permission('ADMIN', 'XEM') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên xuất dữ liệu đối soát.');
  end if;
  -- Luật loại: chỉ ba loại.
  if v_kind not in ('COHOI', 'PHIEUTEST', 'TONG_KIEM') then
    perform app.raise_error('HMT_NAP_LOAI_SAI', 'Loại xuất kiểm tra phải là COHOI, PHIEUTEST hoặc TONG_KIEM.');
  end if;
  -- Luật muối: bắt buộc, đủ dài (không có muối thì mã băm đoán ngược được).
  if p_salt is null or char_length(p_salt) < 8 then -- allow-number: độ dài tối thiểu của muối
    perform app.raise_error('HMT_NAP_SO_SAI', 'Cần chuỗi muối từ 8 ký tự để băm mã cũ.');
  end if;
  select id into v_branch from app.branch where code = upper(btrim(coalesce(p_branch_code, '')));
  if v_branch is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy cơ sở.');
  end if;

  if v_kind = 'TONG_KIEM' then
    return jsonb_build_object('kind', v_kind, 'co_so', upper(btrim(p_branch_code)), 'tong', jsonb_build_object(
      'co_hoi', (select count(*) from app.opportunity where branch_id = v_branch and legacy_ref is not null),
      'sdt_khac_nhau', (select count(distinct legacy_ref) from app.opportunity where branch_id = v_branch and legacy_ref is not null),
      'theo_giai_doan', coalesce((select jsonb_object_agg(k, c) from (select stage_code k, count(*) c from app.opportunity
                                   where branch_id = v_branch and legacy_ref is not null group by stage_code) x), '{}'::jsonb),
      'theo_nhom_con', coalesce((select jsonb_object_agg(k, c) from (select coalesce(substage_code, '') k, count(*) c from app.opportunity
                                   where branch_id = v_branch and legacy_ref is not null group by substage_code) x), '{}'::jsonb),
      'theo_nguoi_phu_trach', coalesce((select jsonb_object_agg(k, c) from (select coalesce(u.username, '') k, count(*) c
                                   from app.opportunity o left join app.user_account u on u.id = o.owner_id
                                   where o.branch_id = v_branch and o.legacy_ref is not null group by u.username) x), '{}'::jsonb),
      'phieu_test', (select count(*) from app.student_test where branch_id = v_branch and legacy_ref is not null),
      'phieu_test_theo_trang_thai', coalesce((select jsonb_object_agg(k, c) from (select status_code k, count(*) c from app.student_test
                                   where branch_id = v_branch and legacy_ref is not null group by status_code) x), '{}'::jsonb)));
  end if;

  if v_kind = 'COHOI' then
    -- Luật cơ hội: chỉ cơ hội có mã cũ (đã nạp), thuộc cơ sở; mã băm của SĐT phụ huynh (mã cũ).
    with h as (
      select encode(sha256(convert_to(p_salt || o.legacy_ref, 'UTF8')), 'hex') ref_hash, o.*
        from app.opportunity o
       where o.branch_id = v_branch and o.legacy_ref is not null
    ), pg as (
      select * from h where p_after is null or ref_hash > p_after order by ref_hash limit v_limit + 1
    ), cut as (
      select * from pg order by ref_hash limit v_limit
    )
    select coalesce(jsonb_agg(jsonb_build_object(
             'ref_hash', c.ref_hash,
             'sdt_4', right(regexp_replace(c.legacy_ref, '\D', '', 'g'), 4), -- allow-number: 4 số cuối để truy dòng
             'co_so', upper(btrim(p_branch_code)),
             'loai_nguon', c.source_type_code, 'nguon', c.source_code, 'kenh', c.channel_code,
             -- Tên danh mục cạnh mã (không phải dữ liệu cá nhân): công cụ so theo tên như TRUY_VET ghi.
             'loai_nguon_ten', (select name from app.catalog_item where catalog_code = 'SOURCE_TYPE' and code = c.source_type_code),
             'nguon_ten', (select name from app.catalog_item where catalog_code = 'SOURCE' and code = c.source_code),
             'kenh_ten', (select name from app.catalog_item where catalog_code = 'SOURCE_CHANNEL' and code = c.channel_code),
             'giai_doan', c.stage_code, 'nhom_con', c.substage_code,
             'giai_doan_ten', (select name from app.catalog_item where catalog_code = 'OPP_STAGE' and code = c.stage_code),
             'nhom_con_ten', (select name from app.catalog_item where catalog_code = 'OPP_SUBSTAGE' and code = c.substage_code),
             'nguoi_phu_trach', (select username from app.user_account where id = c.owner_id),
             'nguoi_phu_trach_cu', (select legacy_ref from app.user_account where id = c.owner_id), -- tên đăng nhập cũ của nhân viên, để ghép với Sheet
             'hinh_thuc_hoc', c.study_mode_code,
             'hinh_thuc_hoc_ten', (select name from app.catalog_item where catalog_code = 'STUDY_MODE' and code = c.study_mode_code),
             'ngay_chot_l8d', c.external_order_closed_on,
             'ngay_tao', c.legacy_created_at,
             'so_em', (select count(*) from app.prospect_student s where s.opportunity_id = c.id),
             'thieu_thong_tin_em', c.student_info_missing) order by c.ref_hash), '[]'::jsonb),
           (select count(*) > v_limit from pg),
           (select max(ref_hash) from cut)
      into v_rows, v_more, v_next
      from cut c;
  else
    -- Luật phiếu test: chỉ phiếu có mã cũ, thuộc cơ sở; trả mã băm của phiếu và của cơ hội gắn phiếu.
    with h as (
      select encode(sha256(convert_to(p_salt || t.legacy_ref, 'UTF8')), 'hex') ref_hash, t.*
        from app.student_test t
       where t.branch_id = v_branch and t.legacy_ref is not null
    ), pg as (
      select * from h where p_after is null or ref_hash > p_after order by ref_hash limit v_limit + 1
    ), cut as (
      select * from pg order by ref_hash limit v_limit
    )
    select coalesce(jsonb_agg(jsonb_build_object(
             'ref_hash', c.ref_hash,
             'co_hoi_ref_hash', (select encode(sha256(convert_to(p_salt || o.legacy_ref, 'UTF8')), 'hex')
                                   from app.opportunity o where o.id = c.opportunity_id and o.legacy_ref is not null),
             'sdt_4', right(regexp_replace(split_part(c.legacy_ref, '|', 1), '\D', '', 'g'), 4), -- allow-number: 4 số cuối để truy dòng
             'co_so', upper(btrim(p_branch_code)),
             'ngay_test', (c.scheduled_at at time zone 'Asia/Ho_Chi_Minh')::date,
             'gio_test', to_char(c.scheduled_at at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI'),
             'trang_thai', c.status_code, 'diem', c.score,
             'trang_thai_ten', (select name from app.catalog_item where catalog_code = 'TEST_STATUS' and code = c.status_code),
             'hinh_thuc_test', c.mode_code, 'cap_de', c.level_code,
             'hinh_thuc_test_ten', (select name from app.catalog_item where catalog_code = 'TEST_MODE' and code = c.mode_code),
             'cap_de_ten', (select name from app.catalog_item where catalog_code = 'TEST_LEVEL' and code = c.level_code),
             'gv_cham', (select username from app.user_account where id = c.grader_id),
             'ly_do_huy', c.cancel_reason_code,
             'ly_do_huy_ten', (select name from app.catalog_item where catalog_code = 'TEST_CANCEL_REASON' and code = c.cancel_reason_code),
             'co_hoc_sinh', c.student_id is not null) order by c.ref_hash), '[]'::jsonb),
           (select count(*) > v_limit from pg),
           (select max(ref_hash) from cut)
      into v_rows, v_more, v_next
      from cut c;
  end if;

  return jsonb_build_object('kind', v_kind, 'co_so', upper(btrim(p_branch_code)), 'rows', v_rows,
                            'next_after', case when v_more then v_next end, 'con_nua', v_more);
end;
$$;

-- Chỉ người đã đăng nhập gọi được (hàm tự kiểm Admin); không cho anon.
revoke all on function app.import_export_check(text, text, text, text, integer) from public, anon;
grant execute on function app.import_export_check(text, text, text, text, integer) to authenticated;
