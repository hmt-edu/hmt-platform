-- Migration 1091 (Q-190, QUYET-DINH-ANH 15:46 24/12; Chat 15:47): người Sửa được Phiếu Test xoá ảnh bài làm đã tải lên nhầm.
-- Chồng trên 782 (ảnh bài làm BAI_TEST) và 783 (dọn kho tệp hằng đêm).
-- Gồm:
--   (1) stored_file thêm deleted_by, deleted_at: ai xoá tay, lúc nào (khác cleaned_at là lúc việc dọn xoá khỏi Drive);
--   (2) app.delete_test_file(p_file_id): đổi ảnh sang DA_XOA, chưa có cleaned_at (tệp trên Drive để việc dọn đêm xoá);
--   (3) việc dọn đêm (file_cleanup_begin, file_cleanup_mark) nhận thêm dòng DA_XOA chưa cleaned_at, để không còn tệp mồ côi trên Drive;
--   (4) chỉ mục cho (3).
-- Tải lại đúng ảnh đó sau khi xoá được: chỉ mục chặn trùng stored_file_test_dedup_uq (mig 782) đã trừ DA_XOA, Edge Function chỉ tìm ảnh DANG_DUNG.
-- Lỗi: HMT_KHONG_CO_QUYEN, HMT_PHIEU_TRANG_THAI_SAI, HMT_TEP_DA_XOA, HMT_KHONG_TIM_THAY.
select set_config('hmt.migration', 'on', false);

-- 1. Cột. Chỉ hàm (2) ghi; việc dọn và Edge Function không đụng.
alter table app.stored_file add column deleted_by uuid; -- người xoá tay (chỉ ảnh bài làm của phiếu); rỗng nếu việc dọn hay tải dở đổi DA_XOA
alter table app.stored_file add column deleted_at timestamptz; -- lúc xoá tay
comment on column app.stored_file.deleted_by is 'Người xoá tay ảnh bài làm (mig 1091). Rỗng khi DA_XOA do việc dọn hoặc tải dở.';
comment on column app.stored_file.deleted_at is 'Lúc xoá tay ảnh bài làm (mig 1091). Tệp trên Drive do việc dọn đêm xoá (cleaned_at).';

-- 2. Xoá một ảnh bài làm của phiếu.
-- Ai gọi: nhân viên có quyền Sửa phiếu (cùng luật xin tải lên của mig 782: app.test_scope_ok('SUA')). Học sinh, phụ huynh bị chặn.
-- Đầu vào: id dòng stored_file. Kết quả: không trả gì; dòng đổi DA_XOA, ghi deleted_by, deleted_at; nhật ký qua trigger chuẩn (apply_standard).
-- Luật (docs/nghiep-vu, Q-190): chỉ loại BAI_TEST, chỉ ảnh đang dùng; phiếu đã Huỷ chỉ xem; không xoá cứng; tệp trên Drive để việc dọn đêm xoá.
create function app.delete_test_file(p_file_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  f app.stored_file;
  v_test app.student_test;
begin
  -- Khoá dòng: hai lần bấm Xoá cùng lúc thì lần sau thấy DA_XOA và báo đã xoá.
  select * into f from app.stored_file where id = p_file_id for update;

  -- Luật: chỉ ảnh bài làm của phiếu. Không có tệp, khác loại, hay ngoài phạm vi: cùng một lỗi (không lộ tệp tồn tại).
  if f.id is not null and f.kind = 'BAI_TEST' then
    select * into v_test from app.student_test where id = f.student_test_id;
  end if;
  if v_test.id is null or not app.test_scope_ok('SUA', v_test) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xoá ảnh này.');
  end if;

  -- Luật: phiếu đã Huỷ chỉ xem (như xin tải lên, mig 782).
  if v_test.status_code = 'CANCELLED' then
    perform app.raise_error('HMT_PHIEU_TRANG_THAI_SAI', 'Phiếu đã huỷ chỉ xem được. Mở lại phiếu trước nếu cần xoá ảnh.');
  end if;

  -- Luật: chỉ ảnh đang dùng. Đã xoá (kể cả bấm hai lần) và chưa tải xong báo riêng.
  if f.status = 'DA_XOA' then
    perform app.raise_error('HMT_TEP_DA_XOA', 'Ảnh này đã được xoá.');
  end if;
  if f.status <> 'DANG_DUNG' then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Ảnh chưa tải xong, chưa xoá được.');
  end if;

  -- Không xoá cứng: đổi trạng thái; cleaned_at để rỗng cho việc dọn đêm nhận ra tệp còn trên Drive.
  update app.stored_file
     set status = 'DA_XOA', deleted_by = (select auth.uid()), deleted_at = now()
   where id = f.id;
end;
$$;
comment on function app.delete_test_file(uuid) is 'Xoá một ảnh bài làm của Phiếu Test (người Sửa được phiếu, phiếu chưa Huỷ). Đổi DA_XOA; tệp trên Drive do việc dọn đêm xoá (mig 1091).';
revoke execute on function app.delete_test_file(uuid) from public, anon;
grant execute on function app.delete_test_file(uuid) to authenticated;

-- 3. Việc dọn đêm nhận thêm ảnh xoá tay. Thân lấy từ mig 783 (không migration nào sau vá hai hàm này); chỉ thêm nhánh DA_XOA chưa cleaned_at.
create or replace function app.file_cleanup_begin()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_dry boolean := app.get_setting_bool('file_cleanup_dry_run');
  v_batch integer := app.get_setting_int('file_cleanup_batch');
  v_run uuid;
  v_files jsonb;
  v_found integer;
  v_bytes bigint;
begin
  perform pg_advisory_xact_lock(hashtext('hmt-file-cleanup')); -- hai lần gọi cùng lúc thì lần sau chờ rồi thấy sổ của lần trước
  if exists (select from app.file_cleanup_run where started_at > now() - interval '10 minutes') then -- allow-number: chặn gọi dồn trong 10 phút
    return jsonb_build_object('skipped', 'VUA_CHAY');
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'storage_key', p.storage_key, 'thumb_storage_key', p.thumb_storage_key,
                                              'size_bytes', p.size_bytes) order by p.created_at), '[]'::jsonb),
         count(*)::integer, coalesce(sum(p.size_bytes), 0)::bigint
    into v_files, v_found, v_bytes
    from (select f.id, f.storage_key, f.thumb_storage_key, f.size_bytes, f.created_at
            from app.stored_file f
           where (f.status = 'DANG_DUNG' and f.delete_after < v_today)
              or (f.status = 'CHO_TAI' and f.created_at < now() - interval '1 hour') -- allow-number: tệp tải dở quá 1 giờ
              -- Mig 1091: ảnh người dùng xoá tay (DA_XOA, tệp còn trên Drive vì chưa cleaned_at). Dòng DA_XOA do tải dở đã có cleaned_at.
              or (f.status = 'DA_XOA' and f.cleaned_at is null)
           order by f.created_at
           limit v_batch) p;
  insert into app.file_cleanup_run (dry_run, found_count, found_bytes, finished_at)
  values (v_dry, v_found, v_bytes, case when v_dry then now() end)
  returning id into v_run;
  return jsonb_build_object('run_id', v_run, 'dry_run', v_dry, 'found', v_found,
                            'files', case when v_dry then '[]'::jsonb else v_files end);
end;
$$;

-- Một tệp đã xử lý. Thành công: dòng còn DANG_DUNG/CHO_TAI đổi DA_XOA + cleaned_at; dòng xoá tay (DA_XOA chưa cleaned_at) chỉ ghi cleaned_at.
-- Gọi lại không đếm trùng (dòng đã có cleaned_at không khớp điều kiện).
create or replace function app.file_cleanup_mark(p_run uuid, p_file uuid, p_ok boolean, p_error text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_code text := case when p_error ~ '^HMT_[A-Z0-9_]{1,60}$' then p_error else 'HMT_LOI' end;
  v_size bigint;
begin
  if not exists (select from app.file_cleanup_run where id = p_run and finished_at is null and not dry_run) then
    perform app.raise_error('HMT_LAN_DON_KHONG_HOP_LE', 'Lần dọn này không có, đã kết thúc hoặc chỉ chạy thử.');
  end if;
  if p_ok then
    update app.stored_file set status = 'DA_XOA', cleaned_at = now()
     where id = p_file
       and (status in ('DANG_DUNG', 'CHO_TAI') or (status = 'DA_XOA' and cleaned_at is null)) -- mig 1091: thêm ảnh xoá tay
    returning size_bytes into v_size;
    if v_size is not null then
      update app.file_cleanup_run set deleted_count = deleted_count + 1, deleted_bytes = deleted_bytes + v_size where id = p_run;
    end if;
  else
    update app.file_cleanup_run
       set error_count = error_count + 1,
           error_codes = jsonb_set(error_codes, array[v_code], to_jsonb(coalesce((error_codes ->> v_code)::integer, 0) + 1))
     where id = p_run;
  end if;
end;
$$;

-- Quyền gọi hai hàm dọn: create or replace giữ nguyên (mig 783: chỉ service_role).

-- 4. Chỉ mục: việc dọn đêm tìm ảnh xoá tay chưa dọn (một phần, chỉ DA_XOA chưa cleaned_at: thường rỗng hoặc vài dòng một đêm).
-- stored_file_purge_idx (cleaned_at where DA_XOA) có sẵn nhưng không lọc được cleaned_at is null rẻ bằng chỉ mục một phần này.
create index stored_file_manual_delete_idx on app.stored_file (created_at) where status = 'DA_XOA' and cleaned_at is null;

select set_config('hmt.migration', '', false);
