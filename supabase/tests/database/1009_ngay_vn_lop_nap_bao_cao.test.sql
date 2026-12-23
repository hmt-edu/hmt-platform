-- Migration 1009: hàm lớp, nạp học sinh, báo cáo tổng quan so «hôm nay» theo ngày Việt Nam (app.vn_today), không theo current_date (UTC).
-- Đọc thân hàm đang chạy: xanh ở mọi giờ (lỗi chỉ lộ ra từ 00:00 tới 07:00 giờ VN). Ca gọi thật (góp ý Code E 03:33) ở bài 063.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.has_utc(p_fn text) returns boolean language sql stable as $$
  select pg_get_functiondef(p_fn::regprocedure) ~* '\mcurrent_date\M' $$;
create function pg_temp.has_vn(p_fn text) returns boolean language sql stable as $$
  select position('app.vn_today()' in pg_get_functiondef(p_fn::regprocedure)) > 0 $$;

select ok(not pg_temp.has_utc('app.apply_fee_transfer(uuid, uuid, text, text, text)') and pg_temp.has_vn('app.apply_fee_transfer(uuid, uuid, text, text, text)'),
          'Chuyển phí sang phụ huynh khác: ngày kết thúc lớp theo ngày Việt Nam');
select ok(not pg_temp.has_utc('app.finish_enrollment_stop(uuid)') and pg_temp.has_vn('app.finish_enrollment_stop(uuid)'),
          'Hoàn tất dừng học: ngày kết thúc lớp theo ngày Việt Nam');
select ok(not pg_temp.has_utc('app.finish_refund_request(uuid)') and pg_temp.has_vn('app.finish_refund_request(uuid)'),
          'Hoàn tất hoàn phí: ngày kết thúc lớp theo ngày Việt Nam');
select ok(not pg_temp.has_utc('app.class_clash_warnings(uuid)') and pg_temp.has_vn('app.class_clash_warnings(uuid)'),
          'Cảnh báo trùng lịch lớp: buổi từ hôm nay theo ngày Việt Nam');
select ok(not pg_temp.has_utc('app.save_class_timetable(uuid, jsonb, date, boolean)') and pg_temp.has_vn('app.save_class_timetable(uuid, jsonb, date, boolean)'),
          'Lưu lịch lớp: «áp dụng từ» so với ngày Việt Nam');
select ok(not pg_temp.has_utc('app.import_one_student(jsonb)') and pg_temp.has_vn('app.import_one_student(jsonb)'),
          'Nạp học sinh: chặn ngày sinh tương lai theo ngày Việt Nam');
select ok(not pg_temp.has_utc('app.report_overview(date, date, uuid)') and pg_temp.has_vn('app.report_overview(date, date, uuid)'),
          'Báo cáo tổng quan: «tính đến» theo ngày Việt Nam');

-- Không còn hàm app.* nào (bản đang chạy) dùng current_date: lần sau ai chép lại hàm từ file cũ thì bài này đỏ.
select is((select string_agg(p.proname, ', ' order by p.proname) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'app' and p.prokind = 'f' and pg_get_functiondef(p.oid) ~* '\mcurrent_date\M'), null,
          'Không còn hàm nghiệp vụ nào so ngày với current_date (UTC)');

select * from finish();
rollback;
