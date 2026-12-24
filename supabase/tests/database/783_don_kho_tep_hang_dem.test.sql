-- G-DON-KHO, migration 783: việc dọn kho tệp hằng đêm (hạng 3, tệp quá hạn giữ). Dữ liệu giả; chạy thử mặc định, xoá thật chỉ khi Admin tắt tham số.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
grant execute on all functions in schema pg_temp to public;

-- Tham số, lịch, quyền.
select is((select value from app.setting_def where key = 'file_cleanup_url'), 'TAT', 'Mặc định TẮT: địa chỉ Function dọn tệp là TAT');
select is((select value from app.setting_def where key = 'file_cleanup_batch'), '200', 'Lô mặc định 200 tệp');
select is((select value from app.setting_def where key = 'file_cleanup_dry_run'), 'true', 'Mặc định chạy thử (không đổi gì ở tham số cũ)');
select is((select schedule from cron.job where jobname = 'hmt-file-cleanup'), '0 20 * * *', 'Lịch 20:00 UTC = 03:00 giờ Việt Nam');
select ok(not has_function_privilege('authenticated', 'app.file_cleanup_begin()', 'execute')
          and not has_function_privilege('anon', 'app.file_cleanup_tick()', 'execute')
          and not has_function_privilege('authenticated', 'app.file_cleanup_mark(uuid, uuid, boolean, text)', 'execute')
          and not has_function_privilege('anon', 'app.file_cleanup_finish(uuid)', 'execute'), 'Người dùng đăng nhập và khách không gọi được các hàm dọn');
select ok(has_function_privilege('service_role', 'app.file_cleanup_begin()', 'execute')
          and has_function_privilege('service_role', 'app.file_cleanup_mark(uuid, uuid, boolean, text)', 'execute')
          and has_function_privilege('service_role', 'app.file_cleanup_finish(uuid)', 'execute')
          and not has_function_privilege('service_role', 'app.file_cleanup_tick()', 'execute'), 'service_role gọi begin, mark, finish; không gọi tick (chỉ pg_cron)');
select ok(has_table_privilege('authenticated', 'app.file_cleanup_run', 'select')
          and not has_table_privilege('authenticated', 'app.file_cleanup_run', 'insert')
          and not has_table_privilege('service_role', 'app.file_cleanup_run', 'select')
          and not has_table_privilege('anon', 'app.file_cleanup_run', 'select'), 'Sổ dọn: chỉ đọc qua RLS (Admin), không ai ghi trực tiếp');

-- Lịch gọi Function: tắt, địa chỉ sai, đúng.
select is(app.file_cleanup_tick(), 'TAT', 'Chưa điền địa chỉ: không gọi gì');
update app.setting_def set value = 'https://evil.example/functions/v1/login' where key = 'file_cleanup_url';
select is(app.file_cleanup_tick(), 'DIA_CHI_SAI', 'Địa chỉ không kết thúc /functions/v1/file-cleanup thì không gọi');
update app.setting_def set value = 'http://127.0.0.1:1/functions/v1/file-cleanup?x=1' where key = 'file_cleanup_url';
select is(app.file_cleanup_tick(), 'DIA_CHI_SAI', 'Địa chỉ có tham số kèm theo thì không gọi');
update app.setting_def set value = 'http://127.0.0.1:1/functions/v1/file-cleanup' where key = 'file_cleanup_url';
select is(app.file_cleanup_tick(), 'CHUA_CO_TOKEN', 'Địa chỉ đúng nhưng chưa đặt mật khẩu (migration 786): không gọi');
select app.file_cleanup_set_token(repeat('a', 40));
select is(app.file_cleanup_tick(), 'DA_GOI', 'Địa chỉ đúng thì gọi');

-- Dòng giả: gỡ khoá ngoại bằng quyền chủ (trong giao dịch này, rollback cuối bài) để khỏi dựng cả chuỗi lớp, bài giao.
do $$ declare r record; begin
  for r in select conname from pg_constraint where conrelid = 'app.stored_file'::regclass and contype = 'f' loop
    execute format('alter table app.stored_file drop constraint %I', r.conname);
  end loop;
end $$;
-- Tắt trigger điền cột chuẩn (trong giao dịch này) chỉ để đặt created_at lùi quá khứ cho tệp tải dở.
alter table app.stored_file disable trigger stored_file_fill_standard;
create temp table ids as select gen_random_uuid() as branch, gen_random_uuid() as cls, gen_random_uuid() as asg, gen_random_uuid() as stu;
create temp table f (k text primary key, id uuid);
grant select on ids to public;
grant select on f to public;
create function pg_temp.mk(p_key text, p_status text, p_after date, p_hours integer, p_size bigint) returns void language plpgsql as $$
declare v_id uuid;
begin
  insert into app.stored_file (storage_key, sha256, kind, branch_id, class_id, assignment_id, student_id, mime_type, size_bytes, delete_after, status)
  select 'k-' || p_key, repeat('a', 64), 'BAI_NOP', branch, cls, asg, gen_random_uuid(), 'image/webp', p_size, p_after, p_status from ids
  returning id into v_id;
  -- Mig 1091: dòng DA_XOA thật luôn có cleaned_at (việc dọn, tải dở); DA_XOA chưa cleaned_at nay nghĩa là «xoá tay, tệp còn trên Drive».
  update app.stored_file set created_at = now() - make_interval(hours => p_hours),
         cleaned_at = case when p_status = 'DA_XOA' then now() end where id = v_id;
  insert into f values (p_key, v_id);
end $$;
create function pg_temp.st(p_key text) returns text language sql stable as $$ select status from app.stored_file where id = (select id from f where k = p_key) $$;
grant execute on all functions in schema pg_temp to public;
-- A quá hạn (đang dùng), B chưa hạn, C hạn đúng hôm nay (chưa quá), D quá hạn nhưng đã xoá, E tải dở quá 1 giờ, F tải dở mới.
select pg_temp.mk('a', 'DANG_DUNG', current_date - 1, 100, 1000);
select pg_temp.mk('b', 'DANG_DUNG', current_date + 30, 100, 2000);
select pg_temp.mk('c', 'DANG_DUNG', (now() at time zone 'Asia/Ho_Chi_Minh')::date, 100, 3000);
select pg_temp.mk('d', 'DA_XOA', current_date - 5, 100, 4000);
select pg_temp.mk('e', 'CHO_TAI', current_date + 60, 2, 500);
select pg_temp.mk('f', 'CHO_TAI', current_date + 60, 0, 600);
-- Dọn các dòng của dữ liệu khác để số đếm chỉ tính dòng giả của bài.
update app.stored_file set status = 'DA_XOA', cleaned_at = now() where id not in (select id from f) and status in ('DANG_DUNG', 'CHO_TAI'); -- có cleaned_at (mig 1091)
update app.stored_file set cleaned_at = now() where id not in (select id from f) and status = 'DA_XOA' and cleaned_at is null;


-- Chạy thử (mặc định): chỉ ghi sổ, KHÔNG đổi gì.
create temp table r1 as select app.file_cleanup_begin() as j;
grant select on r1 to public;
select is((select (j ->> 'dry_run')::boolean from r1), true, 'Chạy thử: dry_run bật');
select is((select (j ->> 'found')::int from r1), 2, 'Chạy thử: «sẽ xoá 2 tệp» (A quá hạn, E tải dở); B, C, D, F không tính');
select is(jsonb_array_length((select j -> 'files' from r1)), 0, 'Chạy thử: không trả danh sách tệp để xoá');
select is(pg_temp.st('a') || pg_temp.st('e'), 'DANG_DUNGCHO_TAI', 'Chạy thử: trạng thái tệp không đổi');
select is((select found_bytes from app.file_cleanup_run where id = ((select j from r1) ->> 'run_id')::uuid), 1500::bigint, 'Sổ ghi tổng dung lượng sẽ xoá (1000 + 500)');
select ok((select finished_at is not null from app.file_cleanup_run where id = ((select j from r1) ->> 'run_id')::uuid), 'Chạy thử kết thúc ngay');
set local role service_role;
select is(app.file_cleanup_begin() ->> 'skipped', 'VUA_CHAY', 'Gọi dồn trong 10 phút thì bỏ qua');
reset role;
select is((select count(*)::int from app.file_cleanup_run), 1, 'Gọi dồn không thêm dòng sổ');

-- Dọn thật (Admin tắt chạy thử).
update app.setting_def set value = 'false' where key = 'file_cleanup_dry_run';
update app.file_cleanup_run set started_at = now() - interval '1 hour';
create temp table r2 as select app.file_cleanup_begin() as j;
grant select on r2 to public;
select is((select (j ->> 'dry_run')::boolean from r2), false, 'Dọn thật: dry_run tắt');
select is(jsonb_array_length((select j -> 'files' from r2)), 2, 'Dọn thật: trả đúng 2 tệp (A, E)');
select is((select string_agg(x ->> 'storage_key', ',' order by x ->> 'storage_key') from jsonb_array_elements((select j -> 'files' from r2)) x), 'k-a,k-e', 'Đúng tệp quá hạn và tải dở');
select is(pg_temp.st('a'), 'DANG_DUNG', 'Chưa xoá thì chưa đổi trạng thái (Function xoá ở kho rồi mới báo)');
set local role service_role;
select app.file_cleanup_mark(((select j from r2) ->> 'run_id')::uuid, (select id from f where k = 'a'), true);
select app.file_cleanup_mark(((select j from r2) ->> 'run_id')::uuid, (select id from f where k = 'a'), true); -- báo lại: không đếm trùng
select app.file_cleanup_mark(((select j from r2) ->> 'run_id')::uuid, (select id from f where k = 'e'), false, 'HMT_KHO_TEP_LOI');
select app.file_cleanup_mark(((select j from r2) ->> 'run_id')::uuid, (select id from f where k = 'e'), false, 'tên học sinh Nguyễn Văn A bị lỗi');
select app.file_cleanup_finish(((select j from r2) ->> 'run_id')::uuid);
select app.file_cleanup_finish(((select j from r2) ->> 'run_id')::uuid);
reset role;
select is(pg_temp.st('a'), 'DA_XOA', 'Tệp xoá thành công: DA_XOA');
select ok((select cleaned_at is not null from app.stored_file where id = (select id from f where k = 'a')), 'Tệp đã xoá có cleaned_at');
select is(pg_temp.st('e'), 'CHO_TAI', 'Tệp lỗi: giữ nguyên để đêm sau thử lại (lỗi một tệp không chặn tệp khác)');
select is(pg_temp.st('b') || pg_temp.st('c') || pg_temp.st('f'), 'DANG_DUNGDANG_DUNGCHO_TAI', 'Tệp chưa hạn, hạn đúng hôm nay, tải dở mới: không đụng');
select results_eq($$select deleted_count, deleted_bytes, error_count, finished_at is not null from app.file_cleanup_run where dry_run = false$$,
                  $$values (1, 1000::bigint, 2, true)$$, 'Sổ: xoá 1 tệp 1000 byte, 2 lỗi, đã kết thúc (báo lại không đếm trùng)');
select is((select error_codes from app.file_cleanup_run where dry_run = false), '{"HMT_KHO_TEP_LOI": 1, "HMT_LOI": 1}'::jsonb,
          'Sổ chỉ ghi mã lỗi tóm tắt; chữ tự do (có tên) đổi thành HMT_LOI');
set local role service_role;
select is(pg_temp.err($$select app.file_cleanup_mark(gen_random_uuid(), gen_random_uuid(), true)$$), 'HMT_LAN_DON_KHONG_HOP_LE', 'Báo vào lần dọn không có: bị từ chối');
select is(pg_temp.err($$select app.file_cleanup_mark('$$ || ((select j from r2) ->> 'run_id') || $$'::uuid, gen_random_uuid(), true)$$), 'HMT_LAN_DON_KHONG_HOP_LE', 'Báo vào lần dọn đã kết thúc: bị từ chối');
reset role;

-- Chạy lại lần 2 (đêm sau): tệp đã xoá không bị chọn lại; chỉ còn E.
update app.file_cleanup_run set started_at = now() - interval '1 day';
create temp table r3 as select app.file_cleanup_begin() as j;
select is((select (j ->> 'found')::int from r3), 1, 'Chạy lại: không xoá trùng, chỉ còn tệp lỗi E');
select is((select j -> 'files' -> 0 ->> 'storage_key' from r3), 'k-e', 'Chạy lại: đúng tệp E');

-- Giới hạn lô.
update app.setting_def set value = '1' where key = 'file_cleanup_batch';
update app.file_cleanup_run set started_at = now() - interval '1 day';
select pg_temp.mk('g', 'DANG_DUNG', current_date - 2, 100, 10);
set local role service_role;
select is((app.file_cleanup_begin() ->> 'found')::int, 1, 'Lô 1: mỗi lần chỉ chọn 1 tệp, phần còn lại đêm sau');
reset role;

select * from finish();
rollback;
