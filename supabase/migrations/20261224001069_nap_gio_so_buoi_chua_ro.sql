-- Mig 1069 (Chat 21:16 23/12 cấp số, chốt 08:26 24/12; mức CAO: nạp dữ liệu, tiền hoàn). Làm SAU deploy, xong trước khi nạp bản chính.
-- Lỗi (thư Migrate 21:07 23/12): file cũ có ô trống mà hàm nạp cần số, nên bộ gom ghi 0. Số 0 đó trông như số thật:
--   * Lớp riêng Kết thúc trống «số buổi đã học» (176 lớp): mig 966 coi trống = 0 rồi báo LỖI «cần so_buoi_da_hoc > 0».
--   * Ghi danh từ «1. Thông tin HS» trống giờ (156 dòng Dừng): sổ đối chiếu ghi 0 giờ, ai nhìn cũng tưởng đã học 0 giờ.
-- Luật (Chat chốt 08:26):
--   L1 Lớp: cờ riêng app.class.legacy_sessions_unknown, giữ số 0 trong legacy_sessions_done (không đổi các hàm đang cộng số này).
--      Lớp đã kết thúc mà ô so_buoi_da_hoc trống hoặc so_buoi_chua_ro = «Có»: nạp được, bật cờ, cảnh báo «[SO_BUOI_CHUA_RO]».
--      Tổng số buổi lớp đó là số còn lại trong file (thường 0): ràng buộc total_sessions > 0 nới riêng cho lớp có cờ.
--      Màn lớp hiện «Chưa rõ số buổi đã học» (get_class_record trả legacy_sessions_unknown).
--   L2 Ghi danh: cột app.legacy_enrollment_check.hours_unknown, lấy từ cột gio_chua_ro = «Có» của file. Các cột giờ cũ giữ số (not null).
--   L3 Hoàn phí: ghi danh có cờ thì app.compute_refund báo HMT_GIO_CHUA_RO «Giờ chưa rõ…». Hàm này là chỗ tính tiền duy nhất nên
--      xem trước tiền hoàn (mig 1043), tạo phiếu Hoàn học phí (trigger mig 663) và thực hiện đều bị khoá, câu lỗi hiện thẳng.
--   L4 Cơ sở Điều chỉnh giờ (dòng DIEU_CHINH ở sổ giờ) cho ghi danh đó thì cờ tự tắt, hoàn phí mở lại.
--      Ghi chú: 156 dòng hiện có đều Dừng; Dừng vốn không Điều chỉnh giờ, không Hoàn phí được (mig 690, 1043): L3, L4 là phòng xa.
-- Cách sửa: thêm cột; hàm nạp và hàm đọc vá trên THÂN ĐANG CHẠY (pg_get_functiondef), mỗi chỗ thay phải khớp đúng một lần, không thì dừng
-- (bài học #1733). SQL động có chủ đích: execute thân hàm đã thay, không có dữ liệu người dùng.
--   app.import_one_class: bản 966, vá 1022, 1036, 1038. app.import_one_enrollment_one: bản 997. app.get_class_record: bản 771, vá 1011, 1013.
--   app.compute_refund: bản 814.
-- Chỉ mục: không thêm (cờ chỉ đọc theo khoá có sẵn: class.id, legacy_enrollment_check.enrollment_id unique).
select set_config('hmt.migration', 'on', false);

-- L1, L2: cột cờ.
alter table app.class add column legacy_sessions_unknown boolean not null default false;
comment on column app.class.legacy_sessions_unknown is
  'Lớp nạp đã kết thúc mà file cũ không ghi số buổi đã học (mig 1069): legacy_sessions_done giữ 0 nhưng không phải số thật.';
-- Mig 1012 thu quyền đọc cả bảng lớp, cấp theo cột (trừ mã cũ, chữ tìm): cột mới phải cấp quyền đọc riêng.
grant select (legacy_sessions_unknown) on app.class to authenticated;
alter table app.class drop constraint class_total_sessions_check;
alter table app.class add constraint class_total_sessions_check check (total_sessions > 0 or legacy_sessions_unknown);

alter table app.legacy_enrollment_check add column hours_unknown boolean not null default false;
comment on column app.legacy_enrollment_check.hours_unknown is
  'File cũ không ghi giờ của ghi danh (gio_chua_ro, mig 1069): các cột giờ là 0 thay cho ô trống. Bật thì khoá hoàn phí tới khi Điều chỉnh giờ.';

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1069: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- L1: app.import_one_class.
select pg_temp.patch_fn('app.import_one_class(jsonb)'::regprocedure,
  $o$  v_done integer;
$o$,
  $n$  v_done integer;
  v_done_unknown boolean := false;
$n$);
select pg_temp.patch_fn('app.import_one_class(jsonb)'::regprocedure,
  $o$  v_done := coalesce(app.import_num(p_row, 'so_buoi_da_hoc', false), 0)::integer;
$o$,
  $n$  v_done := coalesce(app.import_num(p_row, 'so_buoi_da_hoc', false), 0)::integer;
  -- Mig 1069 (L1): lớp đã kết thúc mà file không ghi số buổi đã học (ô trống, hoặc bộ gom đánh dấu so_buoi_chua_ro = «Có»): nạp được, bật cờ.
  v_done_unknown := v_ended and (app.import_txt(p_row, 'so_buoi_da_hoc') is null
                                 or lower(coalesce(app.import_txt(p_row, 'so_buoi_chua_ro'), '')) in ('có', 'co'));
$n$);
select pg_temp.patch_fn('app.import_one_class(jsonb)'::regprocedure,
  $o$  if v_ended and v_done + v_total <= 0 then$o$,
  $n$  if v_ended and v_done + v_total <= 0 and not v_done_unknown then$n$);
-- Hàm tạo lớp đòi tổng số buổi > 0: lớp có cờ tạo với 1 rồi ghi đúng số của file ngay dưới (cùng giao dịch).
select pg_temp.patch_fn('app.import_one_class(jsonb)'::regprocedure,
  $o$'total_sessions', v_done + v_total,$o$,
  $n$'total_sessions', case when v_done_unknown then greatest(v_done + v_total, 1) else v_done + v_total end,$n$);
select pg_temp.patch_fn('app.import_one_class(jsonb)'::regprocedure,
  $o$  update app.class set legacy_sessions_done = v_done where id = (v_created ->> 'id')::uuid;
$o$,
  $n$  update app.class set legacy_sessions_done = v_done where id = (v_created ->> 'id')::uuid;
  -- Mig 1069 (L1): ghi cờ và tổng số buổi đúng file (có thể 0); cảnh báo để Migrate lập danh sách cho cơ sở.
  if v_done_unknown then
    update app.class set legacy_sessions_unknown = true, total_sessions = v_done + v_total where id = (v_created ->> 'id')::uuid;
    v_warnings := v_warnings || to_jsonb('Cần xem: lớp đã kết thúc, file không ghi số buổi đã học [SO_BUOI_CHUA_RO].'::text);
  end if;
$n$);

-- L2: app.import_one_enrollment_one ghi cờ giờ chưa rõ vào dòng đối chiếu.
select pg_temp.patch_fn('app.import_one_enrollment_one(jsonb)'::regprocedure,
  $o$studied_before_hours, planned_hours, studied_hours, remaining_hours, source_tab, source_row)$o$,
  $n$studied_before_hours, planned_hours, studied_hours, remaining_hours, source_tab, source_row,
                                           hours_unknown)$n$);
select pg_temp.patch_fn('app.import_one_enrollment_one(jsonb)'::regprocedure,
  $o$nullif(app.import_txt(p_row, 'nguon_dong'), '')::integer);$o$,
  $n$nullif(app.import_txt(p_row, 'nguon_dong'), '')::integer,
          -- Mig 1069 (L2): bộ gom đánh dấu gio_chua_ro = «Có» khi ô giờ của file trống.
          lower(coalesce(app.import_txt(p_row, 'gio_chua_ro'), '')) in ('có', 'co'));$n$);

-- L1: màn lớp biết số buổi chưa rõ.
select pg_temp.patch_fn('app.get_class_record(uuid)'::regprocedure,
  $o$'total_sessions', c.total_sessions,$o$,
  $n$'total_sessions', c.total_sessions, 'legacy_sessions_unknown', c.legacy_sessions_unknown,$n$);

-- L3: app.compute_refund khoá hoàn phí khi giờ chưa rõ.
select pg_temp.patch_fn('app.compute_refund(uuid,text,numeric)'::regprocedure,
  $o$    perform app.raise_error('HMT_HOAN_PHI_LOAI_SAI', 'Loại hoàn phí không hợp lệ: chọn hoàn toàn bộ hoặc hoàn một phần.');
  end if;
$o$,
  $n$    perform app.raise_error('HMT_HOAN_PHI_LOAI_SAI', 'Loại hoàn phí không hợp lệ: chọn hoàn toàn bộ hoặc hoàn một phần.');
  end if;
  -- Mig 1069 (L3): file cũ không ghi giờ của ghi danh này thì chưa tính được tiền hoàn; cơ sở Điều chỉnh giờ trước (cờ tự tắt, L4).
  if exists (select from app.legacy_enrollment_check k where k.enrollment_id = e.id and k.hours_unknown) then
    perform app.raise_error('HMT_GIO_CHUA_RO',
      'Giờ chưa rõ: file cũ không ghi giờ của ghi danh này. Cơ sở đối lại giờ và Điều chỉnh giờ trước khi hoàn phí.');
  end if;
$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);

-- L4: dòng Điều chỉnh giờ tắt cờ giờ chưa rõ của ghi danh đó. NỘI BỘ (trigger, không gọi từ giao diện).
create or replace function app.tg_hour_adjust_clears_unknown()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.entry_type = 'DIEU_CHINH' then
    update app.legacy_enrollment_check set hours_unknown = false
     where enrollment_id = new.enrollment_id and hours_unknown;
  end if;
  return new;
end;
$$;
revoke execute on function app.tg_hour_adjust_clears_unknown() from public, anon, authenticated;
create trigger hour_ledger_dieu_chinh_tat_gio_chua_ro
  after insert on app.hour_ledger
  for each row when (new.entry_type = 'DIEU_CHINH')
  execute function app.tg_hour_adjust_clears_unknown();

select set_config('hmt.migration', '', false);
