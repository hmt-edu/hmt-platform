-- Mig 1066 (Chat 21:03 23/12, mức CAO, gộp SAU deploy): nạp Phụ huynh nối mã cũ vào phụ huynh do Cơ hội tạo.
-- Lỗi (DU-LIEU-MIGRATE/DIEN-TAP-GIAY-CH-TRUOC-DT-SAU.md): nạp Cơ hội trước tạo phụ huynh KHÔNG có mã cũ; nạp Đào tạo sau thì
--   SĐT 1 trùng nên TRÙNG, bỏ qua dòng, mã cũ không vào đâu → đối từng dòng theo mã cũ báo «thiếu PH» (37 dòng diễn tập).
-- Làm gì: định nghĩa lại app.import_one_parent (bản mới nhất trên main: mig 946; không mig nào sau vá thân hàm này). Phần khác giữ nguyên.
-- Ai gọi: app.import_records (PHU_HUYNH; chỉ Quản trị ADMIN · Tạo), như cũ.
-- Luật:
--   P3 SĐT 1 trùng hồ sơ có sẵn mà hồ sơ đó CHƯA có mã cũ: gắn mã cũ của dòng, báo «[NOI_HO_SO]» (như luật H2 của học sinh, mig 946).
--      Không đổi tên, địa chỉ, SĐT 2, email. Tên ở file khác thì thêm cảnh báo «[TEN_FILE_KHAC]».
--   P1 hồ sơ có sẵn đã có mã cũ khác: TRÙNG như nay (Chat 21:03 chốt; tài liệu diễn tập đề xuất LỖI, Chat chọn giữ TRÙNG).
-- Chỉ mục: không thêm (parent(phone), parent(phone_2), parent(legacy_ref) có sẵn).
create or replace function app.import_one_parent(p_row jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_legacy text;
  v_name text;
  v_initial text;
  v_phone text;
  v_phone_2 text;
  v_branch uuid;
  v_existing text;
  v_code text;
  v_email text;
  v_other text;
  v_warnings jsonb := '[]'::jsonb;
  ph app.parent;
begin
  if jsonb_typeof(p_row) <> 'object' then
    perform app.raise_error('HMT_DONG_SAI', 'Dòng không đúng định dạng.');
  end if;
  v_name := app.import_text(p_row ->> 'ho_ten');
  v_initial := app.import_initial(v_name);
  v_legacy := app.import_text(p_row ->> 'ma_cu');
  if v_legacy is null then
    perform app.raise_error('HMT_THIEU_MA_CU', 'Thiếu mã cũ.');
  end if;
  if v_name is null then
    perform app.raise_error('HMT_THIEU_HO_TEN', 'Thiếu họ tên.');
  end if;
  v_phone := app.import_phone(p_row ->> 'sdt', true);
  v_phone_2 := app.import_phone(p_row ->> 'sdt_2', false);
  -- Số thứ hai trùng số chính thì coi như không có.
  if v_phone_2 = v_phone then
    v_phone_2 := null;
  end if;
  -- Luật: cơ sở phải là mã cơ sở có thật.
  v_branch := app.import_branch(p_row ->> 'co_so');
  -- Email phụ huynh (mig 709, cột email không bắt buộc): chữ thường, đúng dạng như ràng buộc parent_email_format.
  v_email := lower(app.import_text(p_row ->> 'email'));
  if v_email is not null and v_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    perform app.raise_error('HMT_EMAIL_SAI', 'Email phụ huynh sai định dạng.');
  end if;

  -- Luật R-V2-30: trùng mã cũ thì bỏ qua.
  select code into v_existing from app.parent where legacy_ref = v_legacy order by created_at, id limit 1;
  if v_existing is not null then
    return jsonb_build_object('status', 'TRUNG', 'code', v_existing, 'initial', v_initial, 'message', 'Trùng mã cũ, đã có hồ sơ');
  end if;
  -- Luật R-V2-04 (sửa mig 946): chỉ coi TRÙNG khi SĐT 1 của dòng đã có ở hồ sơ có sẵn (số chính hoặc số thứ hai của hồ sơ đó).
  select p.* into ph from app.parent p
   where p.phone = v_phone or p.phone_2 = v_phone
   order by (p.record_status = 'DANG_DUNG') desc, p.created_at, p.id limit 1;
  if ph.id is not null then
    -- Luật mig 1066: hồ sơ có sẵn CHƯA có mã cũ (phụ huynh do lượt nạp Cơ hội tạo) thì gắn mã cũ của dòng vào hồ sơ đó và báo
    -- «[NOI_HO_SO]», để đối từng dòng theo mã cũ tìm ra phụ huynh. Không đổi tên, địa chỉ, SĐT 2, email của hồ sơ có sẵn.
    if ph.legacy_ref is null then
      update app.parent set legacy_ref = v_legacy where id = ph.id;
      v_warnings := v_warnings || to_jsonb(format('Nối mã cũ vào hồ sơ phụ huynh %s có sẵn [NOI_HO_SO].', ph.code));
      -- Tên ở file khác tên hồ sơ: giữ tên đang có, chỉ cảnh báo để người xem đối lại.
      if app.normalize_person_name(ph.full_name) <> app.normalize_person_name(v_name) then
        v_warnings := v_warnings || to_jsonb(format(
          'Tên ở file khác tên hồ sơ phụ huynh %s: giữ tên đang có [TEN_FILE_KHAC].', ph.code));
      end if;
      return jsonb_build_object('status', 'TRUNG', 'code', ph.code, 'initial', v_initial,
                                'message', 'Trùng số điện thoại 1 với hồ sơ chưa có mã cũ: gắn mã cũ của dòng vào hồ sơ đó',
                                'warnings', v_warnings);
    end if;
    -- Luật R-V2-04 (giữ như mig 946): hồ sơ có sẵn đã mang mã cũ khác thì TRÙNG, không tạo mới, không đổi mã cũ.
    return jsonb_build_object('status', 'TRUNG', 'code', ph.code, 'initial', v_initial,
                              'message', 'Trùng số điện thoại 1 với hồ sơ có sẵn, không tạo mới');
  end if;
  -- Luật mig 946: SĐT 2 trùng hồ sơ khác thì VẪN tạo phụ huynh (không gộp ngầm), kèm cảnh báo để người xem gộp sau.
  if v_phone_2 is not null then
    select p.code into v_other from app.parent p
     where p.phone = v_phone_2 or p.phone_2 = v_phone_2
     order by (p.record_status = 'DANG_DUNG') desc, p.created_at, p.id limit 1;
    if v_other is not null then
      v_warnings := v_warnings || to_jsonb(format(
        'Số điện thoại 2 trùng hồ sơ phụ huynh %s có sẵn: vẫn tạo phụ huynh mới, xem gộp sau [SDT_2_TRUNG_HO_SO_KHAC].', v_other));
    end if;
  end if;

  v_code := app.issue_person_code('PH');
  insert into app.parent (code, full_name, phone, phone_2, relative_name, address, branch_id, legacy_ref, email)
  values (v_code, v_name, v_phone, v_phone_2, app.import_text(p_row ->> 'ho_ten_2'), app.import_text(p_row ->> 'dia_chi'),
          v_branch, v_legacy, v_email);
  return jsonb_build_object('status', 'HOP_LE', 'code', v_code, 'initial', v_initial, 'message', null, 'warnings', v_warnings);
end;
$$;
revoke execute on function app.import_one_parent(jsonb) from public, anon, authenticated;
