-- Migration 968 (Code D, 22/12/2026, Chat cấp số 17:42; Q-135 anh chốt 22/12, Chat chốt cách làm 18:10, «Cách A»): bảo lưu theo NGÀY.
-- Trước: phiếu Bảo lưu nhập «Số tháng», bảo lưu bắt đầu ở ngày thực hiện phiếu; tự kết thúc khi hết hạn chưa chạy (chưa có lịch).
-- Nay:
--   (1) Phiếu Bảo lưu mang start_date (ngày bắt đầu) và return_date (ngày học lại); end_date của bản ghi = ngày học lại; months để trống được
--       (bản cũ giữ nguyên, phiếu cũ chỉ có months vẫn thực hiện theo đường cũ). Gia hạn: ngày bắt đầu = ngày học lại của bản đang chạy.
--   (2) Luật ngày (app.enrollment_hold_check_dates, dùng cả lúc tạo phiếu và lúc thực hiện): ngày học lại sau ngày bắt đầu và sau hôm nay;
--       khoảng không quá reservation_max_months (R-GD-09); ngày bắt đầu lùi tối đa reservation_backdate_max_days ngày (tham số mới, 30) và
--       không trước buổi gần nhất em đã có mặt. Lùi ngày KHÔNG tự hoàn giờ đã trừ: app.hold_task_backdate_sessions liệt kê buổi trong khoảng
--       để người duyệt xử lý.
--   (3) Ngày bắt đầu ở tương lai: bản ghi «Chờ bắt đầu» (CHO_BAT_DAU), ghi danh giữ tình trạng tới ngày bắt đầu.
--   (4) Lịch pg_cron 00:05 giờ Việt Nam: app.run_enrollment_hold_schedule bắt đầu các bảo lưu tới ngày, kết thúc các bảo lưu tới ngày học lại.
--       Chạy lại nhiều lần không đổi kết quả (chỉ đụng dòng còn đúng tình trạng), mỗi dòng một giao dịch con, dòng lỗi bỏ qua và ghi vào
--       app.enrollment_hold_run (nhật ký mỗi lượt). Lịch trễ thì lượt sau làm bù (bắt đầu rồi kết thúc trong cùng lượt nếu đã qua cả hai ngày).
--   (5) Danh sách buổi (app.build_session_roster) loại ghi danh có bảo lưu đã duyệt phủ ngày buổi, kể cả khi lịch chưa kịp đổi tình trạng.
--   (6) «Tiếp tục học» với bảo lưu chưa bắt đầu: huỷ trước khi bắt đầu (ghi danh không đổi).
--   (7) Chat 19:28: bản NẠP dữ liệu cũ (cột is_legacy_import) lịch đêm KHÔNG tự kết thúc (thực tế nhiều em vẫn nghỉ); việc «Bảo lưu tới hạn,
--       cần xác nhận» cho CSKH ở mig 972. Ghi danh Dừng, Hoàn phí, Chuyển lớp thì huỷ bản Chờ bắt đầu kèm lý do (trigger); lịch đêm gặp
--       ghi danh không còn học cũng huỷ, không để kẹt. Bảo lưu bắt đầu thì gỡ em khỏi buổi Đã chốt chưa Done trong khoảng (trả giờ giữ chỗ);
--       buổi đã Done không đụng.
-- Chưa làm ở đây (PR sau, Chat cấp số): báo trước reservation_return_notice_days ngày cho CSKH ở «Việc của tôi» (điểm 4 của thư 18:10).
-- Thân create_ticket_task (663), execute_ticket_task (626), build_session_roster (304), apply_enrollment_resume (424) chép nguyên, chỉ sửa đoạn ghi «968».
-- SQL động: không. Chỉ mục: thêm enrollment_hold_start_due_idx (quét bản «Chờ bắt đầu» tới ngày), enrollment_hold_cover_idx (danh sách buổi tìm
-- bảo lưu phủ ngày theo ghi danh).

select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- 1. Tham số
-- ---------------------------------------------------------------------------
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('reservation_backdate_max_days', 'Bảo lưu: lùi ngày bắt đầu tối đa', 'INT', 'ngày', 0, 90, '30', true, 'VAN_HANH_LOP', null,
   'Ngày bắt đầu bảo lưu được chọn lùi về trước hôm nay tối đa số ngày này (Q-135). Không trước buổi gần nhất em đã có mặt.')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------
-- 2. Bảng: tình trạng «Chờ bắt đầu», months để trống được, nhật ký lượt chạy
-- ---------------------------------------------------------------------------
alter table app.enrollment_hold alter column months drop not null;
alter table app.enrollment_hold drop constraint enrollment_hold_status_code_check;
alter table app.enrollment_hold add constraint enrollment_hold_status_code_check
  check (status_code in ('NHAP', 'CHO_DUYET', 'CHO_BAT_DAU', 'DANG_BAO_LUU', 'KET_THUC', 'TU_CHOI', 'HUY'));
alter table app.enrollment_hold drop constraint enrollment_hold_check;
-- Đã duyệt (Chờ bắt đầu, Đang bảo lưu, Kết thúc) phải có ngày bắt đầu; chưa duyệt thì chưa có. Huỷ thì giữ nguyên (huỷ bản Chờ bắt đầu giữ ngày).
alter table app.enrollment_hold add constraint enrollment_hold_check
  check ((status_code not in ('CHO_BAT_DAU', 'DANG_BAO_LUU', 'KET_THUC') or start_date is not null)
     and (status_code not in ('NHAP', 'CHO_DUYET', 'TU_CHOI') or start_date is null));
-- Bản nạp từ dữ liệu cũ (mig 813): lịch đêm không tự kết thúc. Dữ liệu đã nạp nhận diện MỘT LẦN theo dấu của hàm nạp (lý do KHAC, ghi chú
-- «Nạp dữ liệu cũ», không có mã phiếu); từ nay hàm nạp ghi thẳng cột này.
alter table app.enrollment_hold add column is_legacy_import boolean not null default false;
update app.enrollment_hold set is_legacy_import = true
 where note = 'Nạp dữ liệu cũ' and reason_code = 'KHAC' and ticket_ref is null and kind_code = 'MOI';
comment on column app.enrollment_hold.is_legacy_import is 'Bản nạp từ dữ liệu cũ (968): lịch hằng ngày không tự kết thúc; CSKH xác nhận khi tới hạn.';
-- Bản tạo từ 968 có ngày học lại (end_date) sau ngày bắt đầu.
alter table app.enrollment_hold add constraint enrollment_hold_dates_check check (end_date is null or start_date is null or end_date > start_date);
comment on column app.enrollment_hold.end_date is 'Ngày hết hạn = ngày học lại (968). Bảo lưu phủ các ngày từ start_date tới trước end_date.';

-- Chỉ mục (lý do): lịch hằng ngày tìm bản Chờ bắt đầu đã tới ngày; danh sách buổi tìm bảo lưu đã duyệt phủ ngày theo ghi danh.
create index enrollment_hold_start_due_idx on app.enrollment_hold (start_date) where status_code = 'CHO_BAT_DAU';
create index enrollment_hold_cover_idx on app.enrollment_hold (enrollment_id, start_date) where status_code in ('CHO_BAT_DAU', 'DANG_BAO_LUU');

create table app.enrollment_hold_run (
  id uuid primary key default gen_random_uuid(),
  run_date date not null,
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  started_count integer not null default 0,
  ended_count integer not null default 0,
  -- Dòng lỗi: [{hold_id, step, message}]
  errors jsonb not null default '[]'::jsonb
);
comment on table app.enrollment_hold_run is 'Nhật ký mỗi lượt lịch bảo lưu hằng ngày (968). Chỉ hệ thống ghi; Admin đọc.';
-- Chỉ mục (lý do): xem các lượt gần nhất.
create index enrollment_hold_run_started_idx on app.enrollment_hold_run (started_at desc);
alter table app.enrollment_hold_run enable row level security;
revoke all on app.enrollment_hold_run from public, anon, authenticated;
grant select on app.enrollment_hold_run to authenticated;
create policy enrollment_hold_run_read on app.enrollment_hold_run for select to authenticated using ((select app.has_permission('ADMIN', 'XEM')));

-- ---------------------------------------------------------------------------
-- 3. Hàm con
-- ---------------------------------------------------------------------------
-- Đọc một ngày từ dữ liệu phiếu; sai định dạng thì báo lỗi có mã (không để lỗi kiểu của Postgres lọt ra giao diện).
create or replace function app.enrollment_hold_payload_date(p_payload jsonb, p_key text)
returns date
language plpgsql
immutable
set search_path = ''
as $$
begin
  return nullif(p_payload ->> p_key, '')::date;
exception when others then
  perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Ngày trên phiếu không đúng định dạng.');
end;
$$;

-- Ghi danh có bảo lưu đã duyệt (Chờ bắt đầu hoặc Đang bảo lưu) phủ ngày p_date không: start_date <= ngày < ngày học lại.
create or replace function app.enrollment_on_hold_at(p_enrollment_id uuid, p_date date)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select from app.enrollment_hold h
                  where h.enrollment_id = p_enrollment_id and h.status_code in ('CHO_BAT_DAU', 'DANG_BAO_LUU')
                    and h.start_date <= p_date and (h.end_date is null or h.end_date > p_date));
$$;

-- Ngày gần nhất em có mặt (giáo viên ghi Có mặt hoặc Đi muộn) ở một buổi tính cho ghi danh này; chưa có thì null.
create or replace function app.enrollment_last_attended_date(p_enrollment_id uuid)
returns date
language sql
stable
security definer
set search_path = ''
as $$
  select max(s.session_date)
    from app.session_attendance sa join app.class_session s on s.id = sa.session_id
   where sa.enrollment_id = p_enrollment_id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON');
$$;

-- Kiểm ngày của một bảo lưu (Q-135, R-GD-09). Kết quả: ngày bắt đầu thật (gia hạn thì = ngày học lại của bản đang chạy).
-- Gọi lúc tạo phiếu (báo sớm) và lúc thực hiện (kiểm lại vì hôm nay có thể đã khác).
create or replace function app.enrollment_hold_check_dates(e app.enrollment, p_start date, p_return date, p_extends_hold_id uuid)
returns date
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_start date := p_start;
  v_max integer := app.get_setting_int('reservation_max_months', e.branch_id);
  v_back integer := app.get_setting_int('reservation_backdate_max_days', e.branch_id);
  v_last date;
  prev app.enrollment_hold;
begin
  if p_extends_hold_id is not null then
    -- Gia hạn: nối tiếp bản đang chạy, ngày bắt đầu không chọn.
    select * into prev from app.enrollment_hold where id = p_extends_hold_id;
    if prev.id is null or prev.enrollment_id <> e.id or prev.status_code <> 'DANG_BAO_LUU' then
      perform app.raise_error('HMT_BAO_LUU_GIA_HAN_SAI', 'Chỉ gia hạn được bảo lưu đang chạy của chính ghi danh này.');
    end if;
    v_start := prev.end_date;
  end if;
  if v_start is null or p_return is null then
    perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Chọn ngày bắt đầu và ngày học lại.');
  end if;
  -- Luật: ngày học lại sau ngày bắt đầu và sau hôm nay.
  if p_return <= v_start then
    perform app.raise_error('HMT_BAO_LUU_NGAY_SAI', 'Ngày học lại phải sau ngày bắt đầu.');
  end if;
  if p_return <= v_today then
    perform app.raise_error('HMT_BAO_LUU_NGAY_SAI', 'Ngày học lại phải sau hôm nay.');
  end if;
  -- Luật R-GD-09: một lần không quá reservation_max_months tháng.
  if p_return > (v_start + make_interval(months => v_max))::date then
    perform app.raise_error('HMT_BAO_LUU_QUA_THOI_GIAN', format('Bảo lưu mỗi lần tối đa %s tháng.', v_max));
  end if;
  if p_extends_hold_id is null then
    -- Luật Q-135: lùi ngày bắt đầu tối đa reservation_backdate_max_days ngày.
    if v_start < v_today - v_back then
      perform app.raise_error('HMT_BAO_LUU_LUI_QUA_XA', format('Ngày bắt đầu lùi tối đa %s ngày so với hôm nay.', v_back));
    end if;
    -- Luật Q-135: không trước buổi gần nhất em đã có mặt.
    v_last := app.enrollment_last_attended_date(e.id);
    if v_last is not null and v_start < v_last then
      perform app.raise_error('HMT_BAO_LUU_TRUOC_BUOI_CO_MAT',
        format('Ngày bắt đầu không được trước buổi gần nhất em có mặt (%s).', to_char(v_last, 'DD/MM/YYYY')));
    end if;
  end if;
  return v_start;
end;
$$;

-- Gỡ em khỏi các buổi Đã chốt CHƯA Done trong khoảng bảo lưu (trả giờ giữ chỗ, R-GIO-03; Chat 19:28 điểm 3).
-- Buổi Done không đụng; dòng em đã được ghi có mặt cũng giữ. Kết quả: số dòng gỡ.
create or replace function app.release_hold_sessions(p_hold_id uuid)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  h app.enrollment_hold;
  v_n integer;
begin
  select * into h from app.enrollment_hold where id = p_hold_id;
  update app.session_attendance sa set is_active = false, excluded_reason = 'BAO_LUU'
    from app.class_session s
   where s.id = sa.session_id and sa.enrollment_id = h.enrollment_id and sa.is_active
     and s.status_code = 'DA_CHOT' and s.session_date >= h.start_date and (h.end_date is null or s.session_date < h.end_date)
     and coalesce(sa.teacher_status_code, '') not in ('CO_MAT', 'DI_MUON');
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;

-- Huỷ bảo lưu Chờ bắt đầu của một ghi danh kèm lý do (Chat 19:28 điểm 2). Kết quả: số bản huỷ.
create or replace function app.cancel_pending_holds(p_enrollment_id uuid, p_reason text)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_n integer;
begin
  update app.enrollment_hold set status_code = 'HUY', ended_at = now(), ended_by = (select auth.uid()),
         note = concat_ws(' · ', nullif(note, ''), 'Huỷ: ' || p_reason)
   where enrollment_id = p_enrollment_id and status_code = 'CHO_BAT_DAU';
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;

-- Trigger: ghi danh rời Đã xếp lớp/Đang học (Dừng, Hoàn phí toàn bộ, về chờ xếp lớp…) thì huỷ bản Chờ bắt đầu. Bắt đầu bảo lưu (sang Bảo lưu) không huỷ.
create or replace function app.enrollment_cancel_pending_holds_trg()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status_code is distinct from old.status_code and new.status_code not in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU') then
    perform app.cancel_pending_holds(new.id, 'ghi danh sang ' || coalesce((select ci.name from app.catalog_item ci
                                      where ci.catalog_code = 'ENROLLMENT_STATUS' and ci.code = new.status_code), new.status_code));
  end if;
  return null;
end;
$$;
create trigger enrollment_cancel_pending_holds after update of status_code on app.enrollment
  for each row execute function app.enrollment_cancel_pending_holds_trg();

-- Trigger: chuyển lớp xong (Đã chuyển) thì huỷ bản Chờ bắt đầu (lịch lớp mới khác, cần phiếu bảo lưu mới).
create or replace function app.class_transfer_cancel_pending_holds_trg()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status_code = 'DA_CHUYEN' and (tg_op = 'INSERT' or old.status_code is distinct from 'DA_CHUYEN') then
    perform app.cancel_pending_holds(new.enrollment_id, 'chuyển lớp');
  end if;
  return null;
end;
$$;
create trigger class_transfer_cancel_pending_holds after insert or update of status_code on app.class_transfer
  for each row execute function app.class_transfer_cancel_pending_holds_trg();

-- Trigger: hoàn phí (cả một phần) đã lập phiếu chi thì huỷ bản Chờ bắt đầu (số giờ đổi, cần xem lại bảo lưu).
create or replace function app.payment_voucher_cancel_pending_holds_trg()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform app.cancel_pending_holds(r.enrollment_id, 'hoàn phí') from app.refund_request r where r.id = new.refund_request_id;
  return null;
end;
$$;
create trigger payment_voucher_cancel_pending_holds after insert on app.payment_voucher
  for each row execute function app.payment_voucher_cancel_pending_holds_trg();

-- ---------------------------------------------------------------------------
-- 4. Áp dụng bảo lưu theo ngày (gọi từ execute_ticket_task). Kết quả: id bản ghi.
-- ---------------------------------------------------------------------------
create or replace function app.apply_enrollment_hold_dates(
  p_enrollment_id uuid, p_start date, p_return date, p_reason_code text, p_note text default null, p_ticket_ref text default null,
  p_extends_hold_id uuid default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  e app.enrollment;
  prev app.enrollment_hold;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_start date;
  v_now boolean;
  v_id uuid;
begin
  select * into e from app.enrollment where id = p_enrollment_id for update;
  if e.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ghi danh.');
  end if;
  perform app.require_feature('BAO_LUU', e.branch_id);
  perform app.assert_catalog_code_active('HOLD_REASON', p_reason_code);
  -- Một ghi danh chỉ một bảo lưu chưa xong (kể cả bản đã duyệt chờ bắt đầu).
  if exists (select from app.enrollment_hold where enrollment_id = e.id and status_code in ('NHAP', 'CHO_DUYET', 'CHO_BAT_DAU')) then
    perform app.raise_error('HMT_BAO_LUU_DANG_MO', 'Ghi danh này đã có một bảo lưu chưa xong hoặc chờ bắt đầu.');
  end if;
  v_start := app.enrollment_hold_check_dates(e, p_start, p_return, p_extends_hold_id);
  if p_extends_hold_id is null then
    if e.status_code not in ('DA_XEP_LOP', 'DANG_HOC') then
      perform app.raise_error('HMT_BAO_LUU_GHI_DANH_SAI', 'Chỉ ghi danh Đã xếp lớp hoặc Đang học mới bảo lưu được.');
    end if;
    -- Bắt đầu hôm nay hoặc lùi ngày: có hiệu lực ngay. Ngày sau: chờ lịch hằng ngày.
    v_now := v_start <= v_today;
    if v_now then
      update app.enrollment set status_code = 'BAO_LUU' where id = e.id;
    end if;
  else
    select * into prev from app.enrollment_hold where id = p_extends_hold_id for update;
    update app.enrollment_hold set status_code = 'KET_THUC', end_kind = 'GIA_HAN', ended_at = now(), ended_by = (select auth.uid()) where id = prev.id;
    v_now := true;
  end if;
  insert into app.enrollment_hold (enrollment_id, student_id, branch_id, kind_code, months, extends_hold_id, reason_code, note, ticket_ref,
                                   return_status_code, status_code, start_date, end_date, approved_by, approved_at)
  values (e.id, e.student_id, e.branch_id, case when p_extends_hold_id is null then 'MOI' else 'GIA_HAN' end, null, p_extends_hold_id,
          p_reason_code, nullif(btrim(p_note), ''), nullif(btrim(p_ticket_ref), ''),
          case when p_extends_hold_id is not null then prev.return_status_code when v_now then e.status_code end,
          case when v_now then 'DANG_BAO_LUU' else 'CHO_BAT_DAU' end, v_start, p_return, (select auth.uid()), now())
  returning id into v_id;
  if v_now then
    perform app.release_hold_sessions(v_id);
  end if;
  return v_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Lịch hằng ngày
-- ---------------------------------------------------------------------------
-- Bắt đầu một bảo lưu «Chờ bắt đầu» đã tới ngày: ghi danh còn Đã xếp lớp/Đang học thì chuyển Bảo lưu; không thì báo lỗi (dòng giữ nguyên).
create or replace function app.start_enrollment_hold(p_hold_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  h app.enrollment_hold;
  e app.enrollment;
begin
  select * into h from app.enrollment_hold where id = p_hold_id and status_code = 'CHO_BAT_DAU' for update;
  if h.id is null then
    return null; -- Lượt khác đã làm: không đổi gì.
  end if;
  select * into e from app.enrollment where id = h.enrollment_id for update;
  -- Chat 19:28 điểm 2: ghi danh không còn học thì huỷ bản này (không để kẹt ở Chờ bắt đầu).
  if e.status_code not in ('DA_XEP_LOP', 'DANG_HOC') then
    perform app.cancel_pending_holds(e.id, 'tới ngày bắt đầu nhưng ghi danh không còn Đã xếp lớp hoặc Đang học');
    return 'HUY';
  end if;
  update app.enrollment set status_code = 'BAO_LUU' where id = e.id;
  update app.enrollment_hold set status_code = 'DANG_BAO_LUU', return_status_code = e.status_code where id = h.id;
  perform app.release_hold_sessions(h.id);
  return 'BAT_DAU';
end;
$$;

-- app.run_enrollment_hold_schedule: lượt hằng ngày. Ai gọi: pg_cron (không cấp cho người dùng). Kết quả: {started, ended, errors}.
create or replace function app.run_enrollment_hold_schedule()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_run uuid;
  r record;
  v_started integer := 0;
  v_ended integer := 0;
  v_cancelled integer := 0;
  v_step text;
  v_errors jsonb := '[]'::jsonb;
  v_msg text;
begin
  insert into app.enrollment_hold_run (run_date) values (v_today) returning id into v_run;
  -- Bước 1: bắt đầu các bảo lưu tới ngày (cả khi lịch trễ nhiều ngày).
  for r in select id from app.enrollment_hold where status_code = 'CHO_BAT_DAU' and start_date <= v_today order by start_date, id loop
    begin
      v_step := app.start_enrollment_hold(r.id);
      if v_step = 'BAT_DAU' then
        v_started := v_started + 1;
      elsif v_step = 'HUY' then
        v_cancelled := v_cancelled + 1;
      end if;
    exception when others then
      get stacked diagnostics v_msg = message_text;
      v_errors := v_errors || jsonb_build_object('hold_id', r.id, 'step', 'BAT_DAU', 'message', v_msg);
    end;
  end loop;
  -- Bước 2: kết thúc các bảo lưu tới ngày học lại (trả tình trạng ghi danh trước bảo lưu).
  -- Bản nạp dữ liệu cũ không tự kết thúc (Chat 19:28 điểm 1): CSKH xác nhận (mig 972).
  for r in select id from app.enrollment_hold where status_code = 'DANG_BAO_LUU' and end_date <= v_today and not is_legacy_import order by end_date, id loop
    begin
      perform app.finish_enrollment_hold(r.id, 'HET_HAN');
      v_ended := v_ended + 1;
    exception when others then
      get stacked diagnostics v_msg = message_text;
      v_errors := v_errors || jsonb_build_object('hold_id', r.id, 'step', 'KET_THUC', 'message', v_msg);
    end;
  end loop;
  update app.enrollment_hold_run set finished_at = now(), started_count = v_started, ended_count = v_ended, errors = v_errors where id = v_run;
  return jsonb_build_object('started', v_started, 'ended', v_ended, 'cancelled', v_cancelled, 'errors', v_errors);
end;
$$;

-- ---------------------------------------------------------------------------
-- 6. Buổi trong khoảng lùi ngày (hộp duyệt phiếu): KHÔNG tự hoàn giờ, chỉ nêu để người duyệt xử lý.
-- Ai gọi: người xem được ticket ở cơ sở của phiếu (Ticket · Xem). Kết quả: [{session_id, session_date, class_code, session_no, deducted, teacher_status_name}].
-- ---------------------------------------------------------------------------
create or replace function app.hold_task_backdate_sessions(p_task_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  k app.ticket_task;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_start date;
begin
  select * into k from app.ticket_task where id = p_task_id;
  if k.id is null or k.task_type <> 'BAO_LUU' then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phiếu bảo lưu.');
  end if;
  perform app.assert_can('TICKET', 'XEM', k.branch_id);
  v_start := app.enrollment_hold_payload_date(k.payload, 'start_date');
  if v_start is null or v_start >= v_today then
    return '[]'::jsonb;
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('session_id', s.id, 'session_date', s.session_date, 'class_code', c.code, 'session_no', s.session_no,
                                        'deducted', exists (select from app.hour_ledger l where l.session_id = s.id and l.enrollment_id = sa.enrollment_id),
                                        'teacher_status_name', st.name)
                     order by s.session_date, s.start_time)
      from app.session_attendance sa
      join app.class_session s on s.id = sa.session_id
      join app.class c on c.id = s.class_id
      left join app.catalog_item st on st.catalog_code = sa.teacher_status_catalog and st.code = sa.teacher_status_code
     where sa.enrollment_id = (k.payload ->> 'enrollment_id')::uuid and sa.is_active
       and s.session_date >= v_start and s.session_date <= v_today), '[]'::jsonb);
end;
$$;

-- ---------------------------------------------------------------------------
-- 7. Hàm chép lại (chỉ sửa đoạn ghi «968»)
-- ---------------------------------------------------------------------------
-- app.create_ticket_task (bản 663): phiếu Bảo lưu kiểm ngày thay số tháng; «Tiếp tục học» nhận cả bản Chờ bắt đầu.
create or replace function app.create_ticket_task(p_ticket_id uuid, p_type text, p_reason text, p_payload jsonb default '{}'::jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  t app.ticket;
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
  v_biz text;
  v_levels text[];
  v_branch_code text;
  v_code text;
  v_id uuid;
  v_entity text;
  v_key text;
  v_enr app.enrollment;
  v_enr_id uuid;
  v_dest uuid;
begin
  select * into t from app.ticket where id = p_ticket_id for update;
  if t.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ticket.');
  end if;
  perform app.require_feature('AFTERSALE', t.branch_id);
  perform app.assert_can('TICKET', 'SUA', t.branch_id);
  if t.status_code in ('DA_DONG', 'DA_HUY') then
    perform app.raise_error('HMT_TICKET_TRANG_THAI_SAI', 'Ticket đã đóng hoặc đã huỷ, không tạo phiếu được.');
  end if;
  if v_reason is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Nhập lý do của phiếu.');
  end if;
  -- QT-15: cấp duyệt theo phiên bản có hiệu lực tại ngày lập phiếu (app.ticket_task_levels); phiếu chụp lại cấp duyệt lúc tạo (ticket_task.levels).
  v_levels := app.ticket_task_levels(p_type, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  if v_levels is null then
    perform app.raise_error('HMT_PHIEU_LOAI_SAI', 'Loại phiếu nghiệp vụ không có.');
  end if;
  -- Luật R-V2-24: nhóm con của ticket phải có phiếu nghiệp vụ đúng loại.
  select c.business_type into v_biz from app.ticket_category c where c.code = t.category_code;
  if v_biz is distinct from p_type then
    perform app.raise_error('HMT_PHIEU_KHAC_NHOM', 'Nhóm con của ticket này không dùng loại phiếu đã chọn.');
  end if;
  -- Luật AS-10: mỗi ticket một phiếu đang mở.
  if exists (select from app.ticket_task k where k.ticket_id = t.id and k.status_code in ('NHAP', 'CHO_DUYET', 'DA_DUYET')) then
    perform app.raise_error('HMT_PHIEU_DA_CO', 'Ticket này đã có một phiếu đang mở. Xong hoặc huỷ phiếu đó trước.');
  end if;
  -- CS-14 (anh chốt 23/11/2026, thẻ D-23-07): phiếu Dừng học chọn «Xử lý tiền còn lại» (HOAN_TIEN hoặc GIU_SO_DU, trống = GIU_SO_DU như trước) và «Ngày dừng»
  -- (chỉ ghi nhận, không đổi cách tính giờ; không sau hôm nay quá tham số stop_date_max_days_ahead). Luật R-GD-16, R-TIEN-28, R-TIEN-33.
  if p_type = 'DUNG_HOC' then
    if nullif(p_payload ->> 'money_mode', '') is not null and p_payload ->> 'money_mode' not in ('HOAN_TIEN', 'GIU_SO_DU') then
      perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Xử lý tiền còn lại chỉ chọn Hoàn tiền hoặc Giữ số dư.');
    end if;
    if nullif(p_payload ->> 'stop_date', '') is not null then
      begin
        if (p_payload ->> 'stop_date')::date > (now() at time zone 'Asia/Ho_Chi_Minh')::date + app.get_setting_int('stop_date_max_days_ahead', t.branch_id)::integer then
          perform app.raise_error('HMT_DUNG_HOC_NGAY_SAI', 'Ngày dừng không được sau hôm nay quá số ngày cho phép.');
        end if;
      exception when invalid_datetime_format or datetime_field_overflow then
        perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Ngày dừng không hợp lệ.');
      end;
    end if;
  end if;
  -- Kiểm sớm dữ liệu phiếu Cập nhật hồ sơ.
  if p_type = 'CAP_NHAT_HO_SO' then
    v_entity := p_payload ->> 'entity';
    if v_entity is null or v_entity not in ('PARENT', 'STUDENT') or jsonb_typeof(p_payload -> 'changes') is distinct from 'object' or (p_payload -> 'changes') = '{}'::jsonb then
      perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Chọn hồ sơ (phụ huynh hoặc học sinh) và ít nhất một trường cần sửa.');
    end if;
    if v_entity = 'STUDENT' and t.student_id is null then
      perform app.raise_error('HMT_TICKET_THIEU_HOC_SINH', 'Ticket chưa gắn học sinh nên chưa sửa hồ sơ học sinh được.');
    end if;
    for v_key in select jsonb_object_keys(p_payload -> 'changes') loop
      if not exists (select from app.ticket_task_field f where f.entity = v_entity and f.field_code = v_key and f.is_active) then
        perform app.raise_error('HMT_PHIEU_TRUONG_SAI', 'Trường này không được sửa bằng phiếu Cập nhật hồ sơ.');
      end if;
    end loop;
  -- Luật R-V2-24, R-CS-02: phiếu Bảo lưu, Chuyển lớp mang dữ liệu để thực hiện bằng hàm của cụm Ghi danh (migration 234); kiểm sớm để báo lỗi ngay lúc tạo.
  elsif p_type in ('BAO_LUU', 'CHUYEN_LOP', 'CHUYEN_PHI') then
    begin
      v_enr_id := nullif(p_payload ->> 'enrollment_id', '')::uuid;
    exception when others then
      v_enr_id := null;
    end;
    select * into v_enr from app.enrollment where id = v_enr_id;
    if v_enr.id is null or t.student_id is null or v_enr.student_id is distinct from t.student_id or v_enr.branch_id <> t.branch_id then
      perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Chọn ghi danh của học sinh gắn với ticket (cùng cơ sở).');
    end if;
    if nullif(btrim(coalesce(p_payload ->> 'reason_code', '')), '') is null then
      perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Chọn lý do.');
    end if;
    if p_type = 'CHUYEN_PHI' then
      -- CS-10 (anh chốt 23:17, R-GD-10 mục 9): ghi danh cũ phải còn hiệu lực; phụ huynh nhận số dư tuỳ chọn (anh chị em), trống thì giữ ở phụ huynh của ghi danh.
      -- D-23-51 (anh chốt 24/11 15:41): Chuyển phí nhận cả ghi danh Chờ xếp lớp.
      if v_enr.status_code not in ('CHO_XEP_LOP', 'DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU') then
        perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Ghi danh này không còn hiệu lực để chuyển phí.');
      end if;
      if nullif(p_payload ->> 'to_parent_id', '') is not null
         and not exists (select from app.parent pa where pa.id = nullif(p_payload ->> 'to_parent_id', '')::uuid) then
        perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Phụ huynh nhận số dư không tồn tại.');
      end if;
      -- D-23-08 (Chat chốt 02:52): kiểu chuyển (môn khác, gói khác, anh chị em) và đơn nhận (tuỳ chọn) kiểm sớm; đơn nhận chỉ để tham khảo, KHÔNG trừ vào đơn lúc thực hiện.
      if nullif(p_payload ->> 'kind_code', '') is not null and p_payload ->> 'kind_code' not in ('SANG_MON', 'SANG_GOI', 'SANG_ANH_CHI_EM') then
        perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Kiểu chuyển chỉ chọn Sang môn khác, Sang gói khác hoặc Sang anh chị em.');
      end if;
      if nullif(p_payload ->> 'order_id', '') is not null then
        perform app.compute_fee_transfer(v_enr.id, nullif(p_payload ->> 'to_parent_id', '')::uuid, (p_payload ->> 'order_id')::uuid);
      end if;
    elsif p_type = 'BAO_LUU' then
      if p_payload ->> 'resume' = 'true' then
        -- C30/C31 (R-GD-09, R-CS-02): Tiếp tục học (quay lại sớm) là hành động thứ ba của phiếu Bảo lưu; ghi danh phải đang có bảo lưu chạy.
        -- 968: bảo lưu đã duyệt nhưng chưa tới ngày bắt đầu (CHO_BAT_DAU) cũng «tiếp tục học» được (huỷ trước khi bắt đầu).
        if not exists (select from app.enrollment_hold h where h.enrollment_id = v_enr.id and h.status_code in ('DANG_BAO_LUU', 'CHO_BAT_DAU')) then
          perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Ghi danh này không có bảo lưu đang chạy để tiếp tục học.');
        end if;
      elsif p_payload ? 'return_date' then
        -- 968 (Q-135): Ngày bắt đầu + Ngày học lại thay «Số tháng»; kiểm sớm cùng luật với lúc thực hiện (app.enrollment_hold_check_dates).
        perform app.enrollment_hold_check_dates(v_enr, app.enrollment_hold_payload_date(p_payload, 'start_date'),
                                                app.enrollment_hold_payload_date(p_payload, 'return_date'),
                                                nullif(p_payload ->> 'extends_hold_id', '')::uuid);
      -- Dữ liệu kiểu cũ (chỉ số tháng): vẫn nhận, để bản giao diện cũ còn mở trong lúc chuyển bản không hỏng.
      elsif coalesce(nullif(p_payload ->> 'months', '')::integer, 0) < 1 then
        perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Chọn ngày bắt đầu và ngày học lại.');
      end if;
    else
      -- CS-07 (anh chốt 23:17, R-GD-10, R-CS-07): Chuyển cơ sở đi hai cấp duyệt tuần tự (quản lý cơ sở ĐI rồi quản lý cơ sở ĐẾN); lớp mới và ngày bắt đầu do quản lý cơ sở ĐẾN chọn ở cấp của họ, nên lúc tạo chỉ cần cơ sở đích.
      if p_payload ->> 'kind_code' = 'CHUYEN_CO_SO' then
        begin
          v_dest := nullif(p_payload ->> 'dest_branch_id', '')::uuid;
        exception when others then
          v_dest := null;
        end;
        if v_dest is null or v_dest = t.branch_id
           or not exists (select from app.branch b where b.id = v_dest and b.is_active and not b.is_office) then
          perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Chọn cơ sở đích: cơ sở dạy học đang hoạt động, khác cơ sở của ticket.');
        end if;
        v_levels := array['QUAN_LY_CO_SO', 'QUAN_LY_CO_SO_DICH'];
      elsif nullif(p_payload ->> 'to_class_id', '') is null or nullif(p_payload ->> 'start_date', '') is null or nullif(p_payload ->> 'kind_code', '') is null then
        perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Chọn lớp mới, ngày bắt đầu và loại chuyển.');
      end if;
      -- R-CS-03 (thẻ C-23-13): chuyển lớp cùng cơ sở chỉ sang lớp CÙNG MÔN; khác môn đi nhánh Chuyển phí. Chặn ngay lúc tạo phiếu.
      if p_payload ->> 'kind_code' is distinct from 'CHUYEN_CO_SO'
         and exists (select from app.class tc where tc.id = nullif(p_payload ->> 'to_class_id', '')::uuid
                      and tc.subject_code is distinct from app.enrollment_current_subject(v_enr.id)) then
        perform app.raise_error('HMT_CHUYEN_LOP_KHAC_MON', 'Khác môn: dùng Chuyển phí.');
      end if;
    end if;
  end if;
  select code into v_branch_code from app.branch where id = t.branch_id;
  v_code := app.issue_document_number('PNV', v_branch_code);
  insert into app.ticket_task (code, ticket_id, branch_id, task_type, reason, payload, levels, dest_branch_id)
  values (v_code, t.id, t.branch_id, p_type, v_reason, coalesce(p_payload, '{}'::jsonb), v_levels, v_dest) returning id into v_id;
  perform app.ticket_task_log((select k from app.ticket_task k where k.id = v_id), 'TAO', null, 'NHAP', null);
  return jsonb_build_object('id', v_id, 'code', v_code);
end;
$$;


-- app.execute_ticket_task (bản 626): phiếu có return_date thì áp dụng theo ngày.
create or replace function app.execute_ticket_task(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  k app.ticket_task;
  t app.ticket;
  v_entity text;
  v_ch jsonb;
  v_target uuid;
  v_before jsonb;
  v_grade smallint;
  v_new uuid;
begin
  select * into k from app.ticket_task where id = p_id for update;
  if k.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phiếu.');
  end if;
  perform app.require_feature('AFTERSALE', k.branch_id);
  perform app.assert_can('TICKET', 'SUA', k.branch_id);
  -- C-23-14 (anh OK 23/11 14:17): chỉ vai trò có quyền «Thực hiện phiếu» (ma trận quyền: CSKH, Trưởng cơ sở, Admin) ở cơ sở của phiếu; Tư vấn, Giáo viên, Trợ giảng chỉ xem.
  perform app.assert_can('TICKET', 'THUC_HIEN', k.branch_id);
  if k.status_code <> 'DA_DUYET' then
    perform app.raise_error('HMT_PHIEU_TRANG_THAI_SAI', 'Chỉ thực hiện phiếu đã duyệt.');
  end if;
  select * into t from app.ticket where id = k.ticket_id;
  -- Luật R-V2-24: phiếu đã có cấp duyệt riêng nên áp dụng THẲNG bảo lưu, chuyển lớp (bản ghi đã duyệt, thực hiện ngay trong giao dịch này), không duyệt lần hai.
  -- Hàm áp dụng kiểm cờ BAO_LUU, CHUYEN_LOP và mọi luật như bản tạo thường (R-GD-09, R-GD-10). Mã ticket gắn vào bản ghi để truy ngược (R-CS-02).
  if k.task_type = 'BAO_LUU' then
    -- C31: Tiếp tục học (quay lại sớm): kết thúc bảo lưu, ghi danh về hàng chờ xếp lớp, giữ nguyên giờ (R-GD-09); không tự xếp lớp.
    if k.payload ->> 'resume' = 'true' then
      v_new := app.apply_enrollment_resume((k.payload ->> 'enrollment_id')::uuid, k.payload ->> 'reason_code', nullif(k.payload ->> 'note', ''), t.code);
    -- 968 (Q-135): phiếu mới mang ngày bắt đầu, ngày học lại; phiếu cũ (tạo trước 968, chỉ có «months») đi đường cũ.
    elsif k.payload ? 'return_date' then
      v_new := app.apply_enrollment_hold_dates((k.payload ->> 'enrollment_id')::uuid, app.enrollment_hold_payload_date(k.payload, 'start_date'),
                                               app.enrollment_hold_payload_date(k.payload, 'return_date'), k.payload ->> 'reason_code',
                                               nullif(k.payload ->> 'note', ''), t.code, nullif(k.payload ->> 'extends_hold_id', '')::uuid);
    else
      v_new := app.apply_enrollment_hold((k.payload ->> 'enrollment_id')::uuid, (k.payload ->> 'months')::integer, k.payload ->> 'reason_code',
                                         nullif(k.payload ->> 'note', ''), t.code, nullif(k.payload ->> 'extends_hold_id', '')::uuid);
    end if;
    update app.ticket_task set status_code = 'DA_THUC_HIEN', executed_at = now(), result = jsonb_build_object('hold_id', v_new) where id = k.id;
    perform app.ticket_task_log(k, 'THUC_HIEN', 'DA_DUYET', 'DA_THUC_HIEN', null);
    perform app.ticket_task_finish_ticket(k.ticket_id, 'Phiếu ' || k.code || ' đã thực hiện.');
    return;
  elsif k.task_type = 'CHUYEN_LOP' then
    v_new := app.apply_class_transfer((k.payload ->> 'enrollment_id')::uuid, (k.payload ->> 'to_class_id')::uuid, (k.payload ->> 'start_date')::date,
                                      k.payload ->> 'kind_code', k.payload ->> 'reason_code', nullif(k.payload ->> 'note', ''), t.code);
    update app.ticket_task set status_code = 'DA_THUC_HIEN', executed_at = now(), result = jsonb_build_object('transfer_id', v_new) where id = k.id;
    perform app.ticket_task_log(k, 'THUC_HIEN', 'DA_DUYET', 'DA_THUC_HIEN', null);
    perform app.ticket_task_finish_ticket(k.ticket_id, 'Phiếu ' || k.code || ' đã thực hiện.');
    return;
  -- Luật R-V2-24, R-TIEN-34, R-CS-02: phiếu Hoàn học phí đã qua cấp quản lý cơ sở và kế toán nên áp dụng THẲNG (tạo yêu cầu đã qua quản lý, tính tiền, ghi sổ giờ ngược dấu, lập phiếu chi), không duyệt lần hai. Cờ HOAN_PHI do hàm áp dụng kiểm (migration 235).
  -- Người duyệt từng cấp lấy từ nhật ký phiếu (cấp 1 quản lý cơ sở, cấp 2 kế toán) và ghi đúng vào yêu cầu hoàn phí, để luật hai người duyệt khác nhau còn hiệu lực (R-TIEN-01).
  elsif k.task_type = 'HOAN_PHI' then
    if nullif(k.payload ->> 'enrollment_id', '') is null or k.payload ->> 'kind' is null or k.payload ->> 'kind' not in ('TOAN_BO', 'MOT_PHAN')
       or nullif(btrim(coalesce(k.payload ->> 'reason_code', '')), '') is null
       or (k.payload ->> 'kind' = 'MOT_PHAN' and coalesce(nullif(k.payload ->> 'hours', '')::numeric, 0) <= 0) then
      perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Phiếu Hoàn học phí cần ghi danh, lý do, hình thức hoàn (toàn bộ hoặc một phần, một phần cần số giờ hoàn).');
    end if;
    v_new := app.apply_refund_request((k.payload ->> 'enrollment_id')::uuid, k.payload ->> 'kind', nullif(k.payload ->> 'hours', '')::numeric,
                                      k.payload ->> 'reason_code', nullif(k.payload ->> 'note', ''), t.code,
                                      (select ev.created_by from app.ticket_task_event ev where ev.task_id = k.id and ev.event_type = 'DUYET' order by ev.seq limit 1),
                                      (select ev.created_by from app.ticket_task_event ev where ev.task_id = k.id and ev.event_type = 'DUYET' order by ev.seq offset 1 limit 1));
    update app.ticket_task set status_code = 'DA_THUC_HIEN', executed_at = now(), result = jsonb_build_object('payment_voucher_id', v_new) where id = k.id;
    perform app.ticket_task_log(k, 'THUC_HIEN', 'DA_DUYET', 'DA_THUC_HIEN', null);
    perform app.ticket_task_finish_ticket(k.ticket_id, 'Phiếu ' || k.code || ' đã thực hiện.');
    return;
  -- C60 CS-14 (R-GD-16, R-TIEN-33, R-V2-24, R-CS-02): phiếu Dừng học đã qua quản lý cơ sở và kế toán nên áp dụng THẲNG: huỷ giờ tặng, ghi sổ giờ ngược dấu, ghi danh sang Dừng, giờ còn lại giữ thành số dư khách hàng. Cờ DUNG_HOC kiểm trong hàm áp dụng.
  elsif k.task_type = 'DUNG_HOC' then
    if nullif(k.payload ->> 'enrollment_id', '') is null or nullif(btrim(coalesce(k.payload ->> 'reason_code', '')), '') is null then
      perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Phiếu Dừng học cần ghi danh và lý do.');
    end if;
    -- CS-14: Hoàn tiền = yêu cầu hoàn phí TOÀN BỘ theo R-TIEN-28 (phí xử lý, phiếu chi), người duyệt từng cấp lấy từ nhật ký phiếu như phiếu Hoàn học phí (R-TIEN-01);
    -- Giữ số dư (mặc định, như trước) = giờ còn lại × giá sau chiết khấu thành số dư khách hàng (R-TIEN-33). Giờ tặng còn lại đều bị huỷ.
    if k.payload ->> 'money_mode' = 'HOAN_TIEN' then
      v_new := app.apply_refund_request((k.payload ->> 'enrollment_id')::uuid, 'TOAN_BO', null, k.payload ->> 'reason_code', nullif(k.payload ->> 'note', ''), t.code,
                                        (select ev.created_by from app.ticket_task_event ev where ev.task_id = k.id and ev.event_type = 'DUYET' order by ev.seq limit 1),
                                        (select ev.created_by from app.ticket_task_event ev where ev.task_id = k.id and ev.event_type = 'DUYET' order by ev.seq offset 1 limit 1));
      update app.ticket_task set status_code = 'DA_THUC_HIEN', executed_at = now(), result = jsonb_build_object('payment_voucher_id', v_new, 'money_mode', 'HOAN_TIEN') where id = k.id;
    else
      v_new := app.apply_enrollment_stop((k.payload ->> 'enrollment_id')::uuid, k.payload ->> 'reason_code', nullif(k.payload ->> 'note', ''), t.code);
      update app.ticket_task set status_code = 'DA_THUC_HIEN', executed_at = now(), result = jsonb_build_object('stop_id', v_new, 'money_mode', 'GIU_SO_DU') where id = k.id;
    end if;
    perform app.ticket_task_log(k, 'THUC_HIEN', 'DA_DUYET', 'DA_THUC_HIEN', null);
    perform app.ticket_task_finish_ticket(k.ticket_id, 'Phiếu ' || k.code || ' đã thực hiện.');
    return;
  -- C60 CS-11 (R-CS-03, R-BUOI-03 thắng canvas CSN06e, R-LOP-10, R-V2-24): phiếu Đổi lịch học đã qua quản lý cơ sở nên áp dụng THẲNG, không duyệt lần hai. Ba hành động:
  --   DOI_BUOI: dời MỘT buổi (ngày, giờ, phòng) bằng app.apply_session_move; DOI_CA: đổi ca cố định = sửa Time Table ở màn Sửa lớp (R-LOP-10), phiếu chỉ ghi nhận làm tay;
  --   HOC_BU: yêu cầu học bù (R-BUOI-03: quản lý duyệt SINH buổi mới, không chọn buổi có sẵn): làm ở PR sau, hiện báo chưa làm.
  elsif k.task_type = 'DOI_LICH' then
    if k.payload ->> 'action' = 'DOI_BUOI' then
      begin
        v_new := app.apply_session_move((k.payload ->> 'session_id')::uuid, (k.payload ->> 'date')::date, (k.payload ->> 'start')::time, (k.payload ->> 'end')::time,
                                        nullif(k.payload ->> 'room_id', '')::uuid, t.branch_id);
      exception when invalid_text_representation or invalid_datetime_format or datetime_field_overflow then
        perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Phiếu Đổi lịch cần buổi, ngày, giờ bắt đầu và giờ kết thúc hợp lệ.');
      end;
      update app.ticket_task set status_code = 'DA_THUC_HIEN', executed_at = now(), result = jsonb_build_object('session_id', v_new) where id = k.id;
    elsif k.payload ->> 'action' = 'DOI_CA' then
      update app.ticket_task set status_code = 'DA_THUC_HIEN', executed_at = now(),
             result = jsonb_build_object('note', 'Đổi ca cố định làm ở màn Sửa lớp (Time Table, R-LOP-10); phiếu ghi nhận.') where id = k.id;
    elsif k.payload ->> 'action' = 'HOC_BU' then
      -- R-BUOI-03: quản lý duyệt (ở phiếu) thì SINH buổi Học bù mới cho em của ticket, không chọn buổi có sẵn; không trừ giờ.
      begin
        v_new := app.apply_makeup_session((k.payload ->> 'class_id')::uuid, t.student_id, (k.payload ->> 'date')::date, (k.payload ->> 'start')::time,
                                          (k.payload ->> 'end')::time, nullif(k.payload ->> 'room_id', '')::uuid, nullif(k.payload ->> 'note', ''), t.branch_id);
      exception when invalid_text_representation or invalid_datetime_format or datetime_field_overflow then
        perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Phiếu Học bù cần lớp, ngày, giờ bắt đầu và giờ kết thúc hợp lệ.');
      end;
      update app.ticket_task set status_code = 'DA_THUC_HIEN', executed_at = now(), result = jsonb_build_object('session_id', v_new) where id = k.id;
    else
      perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Phiếu Đổi lịch cần chọn hành động: dời một buổi hoặc đổi ca cố định.');
    end if;
    perform app.ticket_task_log(k, 'THUC_HIEN', 'DA_DUYET', 'DA_THUC_HIEN', null);
    perform app.ticket_task_finish_ticket(k.ticket_id, 'Phiếu ' || k.code || ' đã thực hiện.');
    return;
  -- CS-10 (anh chốt 23:17; R-GD-10 mục 9, R-TIEN-33): phiếu Chuyển phí đã qua quản lý cơ sở và kế toán nên áp dụng THẲNG: dừng ghi danh cũ, tiền còn = giờ còn × giá sau chiết khấu chụp lúc mua giữ thành số dư khách hàng (không tự hoàn tiền).
  -- Đơn Nháp cho Sale và việc dùng số dư vào đơn mới làm ở bước sau (cơ chế DUNG_CHO_DON chưa có).
  elsif k.task_type = 'CHUYEN_PHI' then
    if nullif(k.payload ->> 'enrollment_id', '') is null or nullif(btrim(coalesce(k.payload ->> 'reason_code', '')), '') is null then
      perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Phiếu Chuyển phí cần ghi danh và lý do.');
    end if;
    v_new := app.apply_fee_transfer((k.payload ->> 'enrollment_id')::uuid, nullif(k.payload ->> 'to_parent_id', '')::uuid,
                                    k.payload ->> 'reason_code', nullif(k.payload ->> 'note', ''), t.code);
    update app.ticket_task set status_code = 'DA_THUC_HIEN', executed_at = now(), result = jsonb_build_object('balance_entry_id', v_new) where id = k.id;
    perform app.ticket_task_log(k, 'THUC_HIEN', 'DA_DUYET', 'DA_THUC_HIEN', null);
    perform app.ticket_task_finish_ticket(k.ticket_id, 'Phiếu ' || k.code || ' đã thực hiện.');
    return;
  elsif k.task_type <> 'CAP_NHAT_HO_SO' then
    perform app.raise_error('HMT_PHIEU_CHUA_LAM', 'Loại phiếu này chưa thực hiện được ở bản hiện tại.');
  end if;
  v_entity := k.payload ->> 'entity';
  v_ch := k.payload -> 'changes';
  if v_entity = 'STUDENT' then
    v_target := t.student_id;
    if v_target is null then
      perform app.raise_error('HMT_TICKET_THIEU_HOC_SINH', 'Ticket chưa gắn học sinh.');
    end if;
    select jsonb_build_object('school', s.school, 'school_type', s.school_type, 'grade', s.grade, 'goal', s.goal, 'gender', s.gender) into v_before from app.student s where s.id = v_target;
    if v_ch ? 'grade' then
      v_grade := nullif(v_ch ->> 'grade', '')::smallint;
    end if;
    -- Luật: chỉ cập nhật khoá có trong phiếu; các trường khác giữ nguyên (không dùng SQL động).
    update app.student s set
      school = case when v_ch ? 'school' then nullif(btrim(v_ch ->> 'school'), '') else s.school end,
      school_type = case when v_ch ? 'school_type' then nullif(btrim(v_ch ->> 'school_type'), '') else s.school_type end,
      grade = case when v_ch ? 'grade' then v_grade else s.grade end,
      goal = case when v_ch ? 'goal' then nullif(btrim(v_ch ->> 'goal'), '') else s.goal end,
      gender = case when v_ch ? 'gender' then nullif(btrim(v_ch ->> 'gender'), '') else s.gender end
     where s.id = v_target;
  else
    -- PARENT: phụ huynh của ticket, hoặc phụ huynh của học sinh gắn ticket.
    v_target := coalesce(t.parent_id, (select s.parent_id from app.student s where s.id = t.student_id));
    if v_target is null then
      perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không xác định được phụ huynh để cập nhật.');
    end if;
    select jsonb_build_object('full_name', p.full_name, 'address', p.address, 'relative_name', p.relative_name) into v_before from app.parent p where p.id = v_target;
    update app.parent p set
      full_name = case when v_ch ? 'full_name' then coalesce(nullif(btrim(v_ch ->> 'full_name'), ''), p.full_name) else p.full_name end,
      address = case when v_ch ? 'address' then nullif(btrim(v_ch ->> 'address'), '') else p.address end,
      relative_name = case when v_ch ? 'relative_name' then nullif(btrim(v_ch ->> 'relative_name'), '') else p.relative_name end
     where p.id = v_target;
  end if;
  update app.ticket_task set status_code = 'DA_THUC_HIEN', executed_at = now(),
         result = jsonb_build_object('entity', v_entity, 'record_id', v_target, 'before', v_before, 'changes', v_ch)
   where id = k.id;
  perform app.ticket_task_log(k, 'THUC_HIEN', 'DA_DUYET', 'DA_THUC_HIEN', null);
  perform app.ticket_task_finish_ticket(k.ticket_id, 'Phiếu ' || k.code || ' đã thực hiện.');
end;
$$;


-- app.build_session_roster (bản 304): loại ghi danh có bảo lưu phủ ngày buổi.
create or replace function app.build_session_roster(p_session_id uuid)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_hours numeric := app.session_hours(p_session_id);
  v_deducts boolean;
  v_ahead integer := app.get_setting_int('max_sessions_ahead', (select branch_id from app.class_session where id = p_session_id));
  r record;
  v_pick uuid;
  v_reason text;
  v_n integer := 0;
begin
  select * into s from app.class_session where id = p_session_id for update;
  if s.status_code <> 'NHAP' then
    perform app.raise_error('HMT_BUOI_KHONG_CHOT_DUOC', 'Chỉ chốt danh sách buổi đang ở Nháp.');
  end if;
  v_deducts := app.session_deducts_hours(s);
  for r in
    select e.student_id,
           (array_agg(e.id order by ec.start_date, e.created_at, e.id)) as enr_ids
      from app.enrollment_class ec
      join app.enrollment e on e.id = ec.enrollment_id
     where ec.class_id = s.class_id and (ec.end_date is null or ec.end_date >= s.session_date)
       -- Luật R-GIO-02: ghi danh sinh sau ngày buổi không lọt vào danh sách.
       and (e.created_at at time zone 'Asia/Ho_Chi_Minh')::date <= s.session_date
       -- Luật R-BUOI-05, R-BUOI-03 (BUOI-09, BUOI-07): buổi học bổ trợ và học bù chỉ có các em yếu được chọn trong yêu cầu (không phải cả lớp).
       and (not (s.type_code in ('BO_TRO', 'HOC_BU') or s.no_charge)
            or e.student_id in (select rs.student_id from app.session_request_student rs
                                  join app.session_request q on q.id = rs.request_id where q.created_session_id = s.id and rs.is_active))
     group by e.student_id
  loop
    v_pick := null;
    v_reason := null;
    -- Mỗi em chọn một ghi danh đủ điều kiện, ưu tiên ghi danh vào lớp sớm nhất (R-GIO-04).
    select e.id into v_pick
      from unnest(r.enr_ids) with ordinality as t (eid, ord)
      join app.enrollment e on e.id = t.eid
      join app.enrollment_class ec on ec.enrollment_id = e.id and ec.class_id = s.class_id
     where ec.start_date <= s.session_date and (ec.end_date is null or ec.end_date >= s.session_date)
       and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')
       -- 968: bảo lưu đã duyệt phủ ngày buổi thì không vào danh sách, kể cả khi lịch hằng ngày chưa kịp đổi tình trạng ghi danh (R-GIO-03).
       and not app.enrollment_on_hold_at(e.id, s.session_date)
       and (not v_deducts
            -- G1: trừ giờ đã giữ chỗ ở các buổi Đã chốt chưa Done diễn ra trước (R-GIO-03).
            or app.enrollment_hours_balance(e.id) - app.enrollment_hours_reserved(e.id, s.id) + case when e.pay_later_enabled then v_ahead * v_hours else 0 end >= v_hours)
     order by t.ord
     limit 1;
    if v_pick is null then
      -- Lý do của ghi danh đầu tiên (Luật R-GIO-03).
      select case
               when ec.start_date > s.session_date then 'CHUA_TOI_NGAY_VAO'
               when e.status_code = 'BAO_LUU' or app.enrollment_on_hold_at(e.id, s.session_date) then 'BAO_LUU'
               when e.status_code in ('DUNG', 'HOAN_PHI', 'HOAN_THANH', 'CHUYEN_LOP') then 'KET_THUC'
               else 'HET_GIO'
             end into v_reason
        from unnest(r.enr_ids) with ordinality as t (eid, ord)
        join app.enrollment e on e.id = t.eid
        join app.enrollment_class ec on ec.enrollment_id = e.id and ec.class_id = s.class_id
       order by t.ord limit 1;
      insert into app.session_attendance (session_id, class_id, branch_id, student_id, is_active, excluded_reason)
      values (s.id, s.class_id, s.branch_id, r.student_id, false, v_reason);
    else
      insert into app.session_attendance (session_id, class_id, branch_id, student_id, enrollment_id)
      values (s.id, s.class_id, s.branch_id, r.student_id, v_pick);
      v_n := v_n + 1;
    end if;
  end loop;
  update app.class_session set status_code = 'DA_CHOT' where id = s.id;
  return v_n;
end;
$$;


-- app.apply_enrollment_resume (bản 424): huỷ bảo lưu chưa bắt đầu.
create or replace function app.apply_enrollment_resume(p_enrollment_id uuid, p_reason_code text, p_note text default null, p_ticket_ref text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  e app.enrollment;
  h app.enrollment_hold;
begin
  select * into e from app.enrollment where id = p_enrollment_id for update;
  if e.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ghi danh.');
  end if;
  perform app.require_feature('BAO_LUU', e.branch_id);
  -- 968: bảo lưu chưa tới ngày bắt đầu thì «tiếp tục học» là huỷ trước khi bắt đầu: ghi danh không đổi, không đóng lớp.
  select * into h from app.enrollment_hold where enrollment_id = e.id and status_code = 'CHO_BAT_DAU' for update;
  if h.id is not null then
    perform app.assert_catalog_code_active('HOLD_REASON', p_reason_code);
    update app.enrollment_hold set status_code = 'KET_THUC', end_kind = 'QUAY_LAI_SOM', ended_at = now(), ended_by = (select auth.uid()),
           note = coalesce(nullif(btrim(concat_ws(' · ', note, p_note)), ''), note)
     where id = h.id;
    return h.id;
  end if;
  select * into h from app.enrollment_hold where enrollment_id = e.id and status_code = 'DANG_BAO_LUU' for update;
  if h.id is null or e.status_code <> 'BAO_LUU' then
    perform app.raise_error('HMT_BAO_LUU_KHONG_DANG_MO', 'Ghi danh này không có bảo lưu đang chạy để tiếp tục học.');
  end if;
  perform app.assert_catalog_code_active('HOLD_REASON', p_reason_code);
  -- Đóng dòng xếp lớp đang mở: ghi danh về hàng chờ xếp lớp, giờ còn lại giữ nguyên (không đụng sổ giờ).
  update app.enrollment_class set end_date = greatest((now() at time zone 'Asia/Ho_Chi_Minh')::date, start_date), end_reason = 'KET_THUC'
   where enrollment_id = e.id and end_date is null;
  update app.enrollment set status_code = 'CHO_XEP_LOP' where id = e.id;
  update app.enrollment_hold set status_code = 'KET_THUC', end_kind = 'QUAY_LAI_SOM', ended_at = now(), ended_by = (select auth.uid()),
         note = coalesce(nullif(btrim(concat_ws(' · ', note, p_note)), ''), note)
   where id = h.id;
  return h.id;
end;
$$;


revoke execute on function app.enrollment_hold_payload_date(jsonb, text), app.enrollment_on_hold_at(uuid, date),
  app.enrollment_last_attended_date(uuid), app.enrollment_hold_check_dates(app.enrollment, date, date, uuid),
  app.apply_enrollment_hold_dates(uuid, date, date, text, text, text, uuid), app.start_enrollment_hold(uuid),
  app.run_enrollment_hold_schedule(), app.release_hold_sessions(uuid), app.cancel_pending_holds(uuid, text),
  app.enrollment_cancel_pending_holds_trg(), app.class_transfer_cancel_pending_holds_trg(), app.payment_voucher_cancel_pending_holds_trg()
  from public, anon, authenticated;
revoke execute on function app.hold_task_backdate_sessions(uuid) from public, anon;
grant execute on function app.hold_task_backdate_sessions(uuid) to authenticated;

-- app.import_enrollment_hold (bản 813): đánh dấu bản nạp bằng cột is_legacy_import (968).
create or replace function app.import_enrollment_hold(p_enrollment_id uuid, p_row jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  e app.enrollment;
  v_end date := app.import_date(p_row, 'bao_luu_den', false);
  v_from date;
  v_months integer;
begin
  select * into e from app.enrollment where id = p_enrollment_id;
  if v_end is null then
    return jsonb_build_array('Bảo lưu chưa có hạn (cột bao_luu_den): lập phiếu bảo lưu tay để có hạn, Tiếp tục học, Gia hạn.');
  end if;
  v_from := coalesce(app.import_date(p_row, 'bao_luu_tu', false), app.get_setting('opening_balance_date', e.branch_id)::date);
  if v_end <= v_from then
    perform app.raise_error('HMT_NAP_NGAY_SAI', 'Cột bao_luu_den phải sau ngày bắt đầu bảo lưu.');
  end if;
  -- Số tháng (làm tròn lên, ít nhất 1) chỉ để hiển thị; hạn thật là end_date.
  v_months := greatest(1, (extract(year from age(v_end, v_from)) * 12 + extract(month from age(v_end, v_from)) -- allow-number: 12 tháng một năm
                          + case when extract(day from age(v_end, v_from)) > 0 then 1 else 0 end)::integer);
  insert into app.enrollment_hold (enrollment_id, student_id, branch_id, kind_code, months, start_date, end_date, return_status_code,
                                   reason_code, note, status_code, approved_by, approved_at, is_legacy_import)
  values (e.id, e.student_id, e.branch_id, 'MOI', v_months, v_from, v_end, 'DANG_HOC', 'KHAC', 'Nạp dữ liệu cũ', 'DANG_BAO_LUU', auth.uid(), now(), true);
  return '[]'::jsonb;
end;
$$;

revoke execute on function app.import_enrollment_hold(uuid, jsonb) from public, anon, authenticated;

select set_config('hmt.migration', '', false);

-- Lịch: 17:05 UTC mỗi ngày = 00:05 giờ Việt Nam (Chat chốt 18:10). Đặt lại cùng tên thì thay lịch cũ.
select cron.schedule('hmt-enrollment-hold-daily', '5 17 * * *', 'select app.run_enrollment_hold_schedule()');
