-- Mig 918 (việc 13.2, thư Chat 15:26 21/12, mức CAO): Báo cáo Khối Kinh doanh, phần TÁI TỤC + QUY MÔ + LỚP (chỉ số 9–16).
-- Thiết kế: HOP-THU/BC-THIET-KE-DU-LIEU-E.md (Code E), quyết định QUYET-DINH-ANH 14:45 (Q-83..Q-88) và 15:26 (E1..E4), chỗ nối với mig 917 ở
-- «Mục C» của BC-THIET-KE-DU-LIEU.md. Hàm chung app.report_business (mig 917, Code A) gọi app.bckd_section_e và ghép vào «metrics».
-- Chỉ dữ liệu, chưa giao diện.
--
-- Định nghĩa chung (ghi một chỗ để hàm và người đọc số hiểu như nhau):
--  * Kỳ theo ngày lịch giờ Việt Nam (Q-86). Ngày chốt cuối kỳ = min(ngày cuối kỳ, hôm nay).
--  * «Đang học tại ngày d» (E1, chỉ dùng cho báo cáo mới; R-BC-02 và mục Báo cáo cũ giữ nguyên):
--      có dòng xếp lớp hiệu lực ngày d (start_date ≤ d < end_date hoặc chưa có end_date), bỏ dòng xếp nhầm, bỏ dữ liệu mẫu,
--      lớp Đã duyệt hoặc Đã đóng, KHÔNG đang bảo lưu ngày d, và CHƯA «hết giờ không tái tục» (E2 cách a, xem dưới).
--  * Hết giờ không tái tục (E2 cách a): ghi danh có số dư giờ cuối cùng ≤ 0; ngày rời = muộn hơn của (ngày số dư về ≤ 0, buổi có mặt cuối cùng);
--      chỉ tính rời khi đã qua thêm bc_hours_out_idle_days ngày (mặc định 14) mà không học buổi nào.
--  * Phiếu tái tục kết thúc: L8 hoặc L5 có closed_at (ngày đóng); phiếu còn mở quá expected_end_date + upsale_overdue_days ngày (Q-84, 14)
--      tính «Mất (quá hạn)», ngày kết thúc = expected_end_date + upsale_overdue_days.
--  * L5 do dừng học (Q-84): loại khỏi cả tử và mẫu. Nhận ra bằng lý do hệ thống RENEWAL_LOST_REASON.DUNG_HOC mà lịch đối soát
--      ghi khi tự đóng phiếu (mục 1b); phiếu cũ đã đóng theo cách cũ được đổi mã một lần ở mục 1b.
--  * Lý do mất tái tục: giai đoạn con L5A..L5G của phiếu (danh mục giai đoạn con hiện hành, mig 713), không dùng lost_reason_code cũ.
--  * Chấm trạng thái: TOT / CHU_Y / XAU, null khi cỡ mẫu < bc_min_sample (Q-87) hoặc không có số.

-- ---------------------------------------------------------------------------
-- (1) Tham số (Q-84, Q-87, E2). bc_min_sample, bc_pace_* đã khai ở mig 917 (nhóm BAO_CAO); ở đây chỉ thêm khoá riêng của phần E.
-- ---------------------------------------------------------------------------
select set_config('hmt.migration', 'on', false);
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('bc_renew_good_pct', 'Báo cáo: tỉ lệ tái tục tốt từ', 'INT', '%', 0, 100, '75', true, 'BAO_CAO', null,
   'Tỉ lệ tái tục từ mức này là tốt (Q-87).'),
  ('bc_renew_bad_pct', 'Báo cáo: tỉ lệ tái tục xấu dưới', 'INT', '%', 0, 100, '65', true, 'BAO_CAO', null,
   'Tỉ lệ tái tục dưới mức này là xấu; giữa hai mức là chú ý (Q-87).'),
  ('bc_attend_good_pct', 'Báo cáo: chuyên cần tốt từ', 'INT', '%', 0, 100, '90', true, 'BAO_CAO', null,
   'Chuyên cần từ mức này là tốt (Q-87).'),
  ('bc_attend_bad_pct', 'Báo cáo: chuyên cần xấu dưới', 'INT', '%', 0, 100, '85', true, 'BAO_CAO', null,
   'Chuyên cần dưới mức này là xấu (Q-87).'),
  ('bc_dropout_good_pct', 'Báo cáo: dừng giữa chừng tốt đến', 'NUMERIC', '%', 0, 100, '2', true, 'BAO_CAO', null,
   'Tỉ lệ dừng giữa chừng không quá mức này là tốt (Q-87).'),
  ('bc_dropout_bad_pct', 'Báo cáo: dừng giữa chừng xấu trên', 'NUMERIC', '%', 0, 100, '3', true, 'BAO_CAO', null,
   'Tỉ lệ dừng giữa chừng trên mức này là xấu (Q-87).'),
  ('bc_fill_low_pct', 'Báo cáo: lớp nhóm vắng dưới', 'INT', '%', 0, 100, '50', true, 'BAO_CAO', null,
   'Lớp nhóm có sĩ số dưới mức này so với tối đa xếp nhóm «vắng» (Q-87).'),
  ('bc_fill_high_pct', 'Báo cáo: lớp nhóm đầy trên', 'INT', '%', 0, 200, '90', true, 'BAO_CAO', null,
   'Lớp nhóm có sĩ số trên mức này so với tối đa xếp nhóm «đầy» (Q-87).'),
  ('upsale_overdue_days', 'Tái tục: số ngày quá hạn thì tính mất', 'INT', 'ngày', 1, 120, '14', true, 'BAN_HANG', null,
   'Phiếu tái tục còn mở quá ngày hết giờ dự kiến cộng số ngày này thì báo cáo tính là chưa tái tục (Q-84).'),
  ('bc_hours_out_idle_days', 'Báo cáo: số ngày không học sau khi hết giờ thì tính rời', 'INT', 'ngày', 1, 120, '14', false, 'BAO_CAO', null,
   'Em hết giờ mà không học buổi nào trong số ngày này thì báo cáo tính là đã rời lớp (hết giờ không tái tục, E2).'),
  ('bc_potential_months', 'Báo cáo: số tháng tính tỉ lệ cho tái tục tiềm năng', 'INT', 'tháng', 1, 12, '3', false, 'BAO_CAO', null,
   'Tái tục tiềm năng tháng sau dùng tỉ lệ tái tục và doanh số mỗi phiếu chốt của số tháng gần nhất này.'),
  ('bc_attend_window_days', 'Báo cáo: số ngày tính chuyên cần gần đây', 'INT', 'ngày', 7, 120, '30', false, 'BAO_CAO', null,
   'Chuyên cần «gần đây» trên báo cáo và nhóm chuyên cần của phiếu tái tục tính trong số ngày này.'),
  ('bc_tenure_buckets', 'Báo cáo: mốc nhóm số tháng đã học', 'TEXT', null, null, null, '1,3,6', false, 'BAO_CAO', null,
   'Các mốc (tháng, tăng dần, cách nhau dấu phẩy) chia em rời lớp theo số tháng đã học: mặc định 0–1, 2–3, 4–6, trên 6.');
select set_config('hmt.migration', '', false);

-- ---------------------------------------------------------------------------
-- (1b) Lý do hệ thống «Học sinh dừng học» (RENEWAL_LOST_REASON.DUNG_HOC, thiết kế E mục 2, Chat 15:46).
-- extra.system = true: chỉ hệ thống gắn, ô chọn tay ẩn đi (cùng cách lý do hệ thống của Dừng chăm sóc, mig 895).
-- Phiếu cũ do lịch đối soát đóng (lý do KHAC kèm đúng câu ghi chú hệ thống) đổi sang mã mới một lần; phiếu người dùng đóng tay không đụng.
-- Lịch đối soát app.generate_upsale_tickets: giữ nguyên mọi luật của mig 713, chỉ đổi mã lý do ở bước (a1).
-- ---------------------------------------------------------------------------
select set_config('hmt.migration', 'on', false);
insert into app.catalog_item (catalog_code, code, name, sort_order, is_locked, requires_note, extra) values
  ('RENEWAL_LOST_REASON', 'DUNG_HOC', 'Học sinh dừng học', 8, true, false, '{"system": true}');
update app.upsale_ticket
   set lost_reason_code = 'DUNG_HOC'
 where stage_code = 'L5' and lost_reason_code = 'KHAC' and lost_note = 'Học sinh đã dừng học (hệ thống đóng phiếu)';
select set_config('hmt.migration', '', false);

-- Đợt quét: đóng do dừng học là L5G, lý do DUNG_HOC; không sinh phiếu mới khi còn phiếu chưa kết thúc (kể cả L8A, L8B) hoặc đã từng L5.
create or replace function app.generate_upsale_tickets()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_created integer := 0;
  v_updated integer := 0;
  v_closed integer := 0;
  v_moved integer := 0;
  r record;
  v_id uuid;
begin
  -- Luật: chỉ cron hoặc Admin (hai bước).
  if auth.uid() is not null and not ('ADMIN' = any (app.current_roles()) and app.mfa_satisfied()) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ Admin (đã xác thực hai bước) chạy tự sinh phiếu tái tục.');
  end if;
  -- (a1) Dừng học: em không còn ghi danh hiệu lực ở lớp, có ghi danh Dừng ở lớp đó và không còn chỗ nào khác để chuyển theo: đóng phiếu.
  for r in
    select t.id, t.stage_code from app.upsale_ticket t
     where t.stage_code in ('L1', 'L2', 'L3', 'L4', 'L6') and app.get_setting_bool('upsale_auto_generate_enabled', t.branch_id)
       and app.feature_enabled('BAN_HANG', t.branch_id)
       and not exists (select from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
                        where e.student_id = t.student_id and ec.class_id = t.class_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU'))
       and not exists (select from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
                        where e.student_id = t.student_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC'))
       and exists (select from app.enrollment e
                    join app.enrollment_class ec on ec.enrollment_id = e.id and ec.class_id = t.class_id
                   where e.student_id = t.student_id and e.status_code = 'DUNG')
     for update of t
  loop
    -- Mig 918: lý do hệ thống DUNG_HOC (trước là KHAC kèm chữ trong ghi chú) để báo cáo loại khỏi tỉ lệ tái tục (Q-84).
    update app.upsale_ticket set stage_code = 'L5', substage_code = 'L5G', lost_reason_code = 'DUNG_HOC',
           lost_note = 'Học sinh đã dừng học (hệ thống đóng phiếu)', closed_at = now() where id = r.id;
    perform app.upsale_add_event(r.id, 'DOI_GIAI_DOAN', r.stage_code, 'L5', 'Hệ thống đóng phiếu: học sinh đã dừng học');
    v_closed := v_closed + 1;
  end loop;
  -- (a2) Chuyển lớp: phiếu mở ở lớp cũ, em không còn hiệu lực ở lớp cũ mà đang hiệu lực ở đúng một lớp mới chưa có phiếu mở: chuyển phiếu sang lớp mới.
  for r in
    select t.id, t.class_id as old_class, n.class_id as new_class
      from app.upsale_ticket t
      join lateral (select ec.class_id from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
                     where e.student_id = t.student_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC') group by ec.class_id) n on true
     where t.stage_code in ('L1', 'L2', 'L3', 'L4', 'L6') and app.get_setting_bool('upsale_auto_generate_enabled', t.branch_id)
       and app.feature_enabled('BAN_HANG', t.branch_id)
       and not exists (select from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
                        where e.student_id = t.student_id and ec.class_id = t.class_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU'))
       and (select count(distinct ec.class_id) from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
             where e.student_id = t.student_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')) = 1
       and exists (select from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.class_id = t.class_id
                    where e.student_id = t.student_id and e.status_code = 'CHUYEN_LOP')
       and not exists (select from app.upsale_ticket o where o.student_id = t.student_id and o.class_id = n.class_id and o.closed_at is null)
     for update of t
  loop
    update app.upsale_ticket set class_id = r.new_class where id = r.id;
    perform app.upsale_add_event(r.id, 'DOI_GIAI_DOAN', null, null, 'Hệ thống chuyển phiếu theo lớp mới (học sinh chuyển lớp)');
    v_moved := v_moved + 1;
  end loop;
  -- (b) Cập nhật phiếu mở L1 đến L4: giờ còn, ngày hết giờ, cờ rủi ro.
  update app.upsale_ticket t set hours_left = c.hours_left, expected_end_date = c.expected_end_date, risk_flag = c.risk_flag
    from app.upsale_candidates() c
   where c.student_id = t.student_id and c.class_id = t.class_id and t.stage_code in ('L1', 'L2', 'L3', 'L4')
     and app.get_setting_bool('upsale_auto_generate_enabled', t.branch_id) and app.feature_enabled('BAN_HANG', t.branch_id)
     and (t.hours_left, t.expected_end_date, t.risk_flag) is distinct from (c.hours_left, c.expected_end_date, c.risk_flag);
  get diagnostics v_updated = row_count;
  -- (c) Sinh phiếu mới cho (học sinh, lớp) chạm ngưỡng: chưa có phiếu mở, chưa từng L5 (R-GD-13: L5 không tự sinh lại).
  for r in
    select c.* from app.upsale_candidates() c
     where app.get_setting_bool('upsale_auto_generate_enabled', c.branch_id) and app.feature_enabled('BAN_HANG', c.branch_id)
       and (c.hours_left <= app.get_setting_numeric('upsale_hours_left_threshold', c.branch_id)
            or (c.expected_end_date is not null
                and c.expected_end_date - (now() at time zone 'Asia/Ho_Chi_Minh')::date <= app.get_setting_int('upsale_days_left_threshold', c.branch_id)))
       and not exists (select from app.upsale_ticket t where t.student_id = c.student_id and t.class_id = c.class_id
                        and (t.stage_code = 'L5' or t.closed_at is null))
  loop
    insert into app.upsale_ticket (code, branch_id, student_id, parent_id, class_id, stage_code, substage_code, origin_code, hours_left, expected_end_date, risk_flag)
    values (app.issue_upsale_code(), r.branch_id, r.student_id, r.parent_id, r.class_id, 'L1', 'L1A', 'HE_THONG', r.hours_left, r.expected_end_date, r.risk_flag)
    returning id into v_id;
    perform app.upsale_add_event(v_id, 'TAO', null, 'L1', 'Hệ thống sinh khi chạm ngưỡng giờ hoặc ngày');
    v_created := v_created + 1;
  end loop;
  return jsonb_build_object('created', v_created, 'updated', v_updated, 'closed', v_closed, 'moved', v_moved);
end;
$$;


-- Đổi giai đoạn phiếu bằng tay: chép bản mig 800, chỉ thêm luật chặn lý do hệ thống (Tester 17:03 21/12). Quyền gọi giữ nguyên.
create or replace function app.change_upsale_stage(p_id uuid, p_to text, p_reason_code text default null, p_note text default null, p_substage text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  t app.upsale_ticket;
  v_sub text;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_lines text[] := '{}';
  v_from_name text;
  v_to_name text;
  v_reason_name text;
begin
  select * into t from app.upsale_ticket where id = p_id for update;
  if t.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phiếu tái tục.');
  end if;
  perform app.assert_can('UPSALE', 'SUA', t.branch_id);
  perform app.require_feature('BAN_HANG', t.branch_id);
  if p_to is null or p_to not in ('L1', 'L2', 'L3', 'L4', 'L5', 'L6', 'L7', 'L8') then
    perform app.raise_error('HMT_GIAI_DOAN_KHONG_HOP_LE', 'Giai đoạn mới không hợp lệ.');
  end if;
  -- Giai đoạn con: bắt buộc, đang dùng, thuộc đúng giai đoạn đích (docs/spec/06 mục 1.4). Riêng L8 hệ thống đặt theo đơn của phiếu, người dùng không chọn.
  v_sub := case when p_to = 'L8' then app.upsale_l8_substage(t.id) else p_substage end;
  if not exists (select from app.catalog_item s join app.catalog_item p on p.id = s.parent_id
                  where s.catalog_code = 'UPSALE_SUBSTAGE' and s.code = v_sub and s.is_active and p.code = p_to) then
    perform app.raise_error('HMT_GIAI_DOAN_KHONG_HOP_LE', 'Chọn giai đoạn con của giai đoạn mới.');
  end if;
  -- Cùng giai đoạn chỉ được đổi giai đoạn con; đang ở L8 thì không chuyển tay vào L8 nữa.
  if p_to = t.stage_code and (p_to = 'L8' or v_sub is not distinct from t.substage_code) then
    perform app.raise_error('HMT_GIAI_DOAN_KHONG_HOP_LE', 'Phiếu đang ở giai đoạn này.');
  end if;
  -- Luật mig 918: lý do hệ thống (extra.system, ví dụ DUNG_HOC «Học sinh dừng học») chỉ lịch đối soát gắn; chọn tay thì phiếu bị loại khỏi
  -- tỉ lệ tái tục (Q-84), nên chặn ở đây cả khi gọi thẳng rpc.
  if p_reason_code is not null and exists (select from app.catalog_item r
                                             where r.catalog_code = 'RENEWAL_LOST_REASON' and r.code = p_reason_code
                                               and coalesce((r.extra ->> 'system')::boolean, false)) then
    perform app.raise_error('HMT_LY_DO_HE_THONG', 'Lý do này do hệ thống tự gắn, không chọn tay được.');
  end if;
  -- Luật A-1205-06 (2): rời L5 «Không tái tục» phải có ghi chú (quay xe cần nêu lý do quay lại).
  if t.stage_code = 'L5' and p_to <> 'L5' and v_note is null then
    perform app.raise_error('HMT_THIEU_GHI_CHU', 'Nhập ghi chú: vì sao phiếu quay lại từ Không tái tục.');
  end if;
  -- Luật R-GD-13: mỗi học sinh ở mỗi lớp tối đa một phiếu đang mở; mở lại phiếu đã kết thúc thì kiểm trước.
  if t.closed_at is not null and not app.upsale_is_closed(p_to, v_sub)
     and exists (select from app.upsale_ticket o
                  where o.student_id = t.student_id and o.class_id = t.class_id and o.id <> t.id and o.closed_at is null) then
    perform app.raise_error('HMT_DA_CO_PHIEU_TAI_TUC', 'Học sinh này đã có phiếu tái tục đang mở ở lớp này.');
  end if;

  -- Luật A-1205-06 (1): nội dung dòng nhật ký. Giai đoạn con cũ → mới.
  select name into v_from_name from app.catalog_item where catalog_code = 'UPSALE_SUBSTAGE' and code = t.substage_code;
  select name into v_to_name from app.catalog_item where catalog_code = 'UPSALE_SUBSTAGE' and code = v_sub;
  v_lines := v_lines || ('Giai đoạn con: ' || coalesce(t.substage_code || ' ' || v_from_name, '(chưa có)') || ' → ' || coalesce(v_sub || ' ' || v_to_name, v_sub, '(chưa có)'));
  -- Vào L5: ghi lý do không tái tục vừa chọn (danh mục RENEWAL_LOST_REASON).
  if p_to = 'L5' and p_reason_code is not null then
    select name into v_reason_name from app.catalog_item where catalog_code = 'RENEWAL_LOST_REASON' and code = p_reason_code;
    v_lines := v_lines || ('Lý do không tái tục: ' || coalesce(v_reason_name, p_reason_code));
  end if;
  -- Rời L5 (quay xe): ghi lại lý do và ghi chú đã nhập lúc vào L5, vì phiếu sẽ bỏ hai trường này.
  if t.stage_code = 'L5' and p_to <> 'L5' then
    select name into v_reason_name from app.catalog_item where catalog_code = 'RENEWAL_LOST_REASON' and code = t.lost_reason_code;
    if t.lost_reason_code is not null then
      v_lines := v_lines || ('Lý do không tái tục trước đó: ' || coalesce(v_reason_name, t.lost_reason_code));
    end if;
    if t.lost_note is not null then
      v_lines := v_lines || ('Ghi chú lúc không tái tục: ' || t.lost_note);
    end if;
  end if;
  if v_note is not null then
    v_lines := v_lines || ('Ghi chú: ' || v_note);
  end if;

  -- L5, L8C là kết thúc: ghi thời điểm đóng; rời khỏi thì bỏ ngày đóng. Rời L5 thì bỏ lý do (đã ghi vào nhật ký ở trên).
  update app.upsale_ticket
     set stage_code = p_to, substage_code = v_sub,
         lost_reason_code = case when p_to = 'L5' then p_reason_code end,
         lost_note = case when p_to = 'L5' then v_note end,
         closed_at = case when app.upsale_is_closed(p_to, v_sub) then coalesce(closed_at, now()) end
   where id = p_id;
  perform app.upsale_add_event(p_id, 'DOI_GIAI_DOAN', t.stage_code, p_to, array_to_string(v_lines, E'\n'));
  return jsonb_build_object('id', p_id, 'stage_code', p_to, 'substage_code', v_sub);
end;
$$;


-- ---------------------------------------------------------------------------
-- (2) Chỉ mục (lý do từng cái).
-- ---------------------------------------------------------------------------
-- Dựng sĩ số theo ngày: dòng xếp lớp theo lớp và ngày bắt đầu.
create index if not exists enrollment_class_class_start_idx on app.enrollment_class (class_id, start_date);
-- Loại em đang bảo lưu tại ngày d.
create index if not exists enrollment_hold_enrollment_start_idx on app.enrollment_hold (enrollment_id, start_date);
-- Phiếu kết thúc trong kỳ, phiếu đến lượt theo tháng hết giờ.
create index if not exists upsale_ticket_branch_closed_idx on app.upsale_ticket (branch_id, closed_at);
create index if not exists upsale_ticket_branch_end_idx on app.upsale_ticket (branch_id, expected_end_date);
-- Doanh số đơn của phiếu tái tục.
create index if not exists sales_order_renewal_ticket_idx on app.sales_order (renewal_ticket_id) where renewal_ticket_id is not null;
-- Ngày số dư giờ về 0 và buổi có mặt cuối của ghi danh.
create index if not exists session_attendance_enrollment_idx on app.session_attendance (enrollment_id) where enrollment_id is not null;
-- ---------------------------------------------------------------------------
-- (3) Chấm trạng thái và phần trăm: dùng hàm chung của mig 917 (app.bckd_rate_status, app.bckd_pct), chỗ nối Mục C (Chat 15:46).
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- (4) Ngày rời vì hết giờ không tái tục (E2 cách a), mỗi ghi danh một dòng.
-- Ai gọi: app.bckd_e_active. Đầu vào: mảng cơ sở (null = tất cả). Kết quả: (enrollment_id, exit_date) chỉ với ghi danh đã đủ điều kiện rời.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_e_exits(p_branches uuid[])
returns table (enrollment_id uuid, exit_date date)
language sql
stable
security definer
set search_path = ''
as $$
  with led as (
    select h.enrollment_id,
           coalesce(s.session_date, (h.created_at at time zone 'Asia/Ho_Chi_Minh')::date) as d,
           row_number() over w as rn,
           sum(h.hours) over (w rows between unbounded preceding and current row) as bal
      from app.hour_ledger h
      left join app.class_session s on s.id = h.session_id
     where p_branches is null or h.branch_id = any (p_branches)
    window w as (partition by h.enrollment_id
                 order by coalesce(s.session_date, (h.created_at at time zone 'Asia/Ho_Chi_Minh')::date), h.seq)),
  agg as (
    select l.enrollment_id, coalesce(max(l.rn) filter (where l.bal > 0), 0) as last_pos, (array_agg(l.bal order by l.rn desc))[1] as final_bal
      from led l group by l.enrollment_id),
  zero as (
    -- Ngày số dư về ≤ 0 lần cuối (sau lần dương cuối cùng), chỉ với ghi danh đang ≤ 0.
    select l.enrollment_id, min(l.d) as zero_d
      from led l join agg a on a.enrollment_id = l.enrollment_id
     where a.final_bal <= 0 and l.rn > a.last_pos
     group by l.enrollment_id),
  att as (
    select sa.enrollment_id, max(s.session_date) as last_att
      from app.session_attendance sa
      join app.class_session s on s.id = sa.session_id and s.status_code = 'DONE'
     where sa.enrollment_id in (select z.enrollment_id from zero z)
       and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
     group by sa.enrollment_id)
  select z.enrollment_id, greatest(z.zero_d, a.last_att)
    from zero z
    left join att a on a.enrollment_id = z.enrollment_id
   where greatest(z.zero_d, a.last_att) + app.get_setting_int('bc_hours_out_idle_days')::integer
         <= (now() at time zone 'Asia/Ho_Chi_Minh')::date;
$$;

-- ---------------------------------------------------------------------------
-- (5) Em đang học tại từng ngày (E1).
-- Ai gọi: các hàm bckd_e_*. Đầu vào: mảng cơ sở (theo cơ sở của lớp), mảng ngày. Kết quả: mỗi (ngày, dòng xếp lớp hiệu lực) một dòng.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_e_active(p_branches uuid[], p_dates date[])
returns table (d date, student_id uuid, branch_id uuid, class_id uuid, enrollment_id uuid, grade_code text, first_start date)
language sql
stable
security definer
set search_path = ''
as $$
  with ex as (select * from app.bckd_e_exits(p_branches))
  select x.d, e.student_id, c.branch_id, c.id, e.id, c.grade_code,
         -- Ngày bắt đầu học đầu tiên của em ở cơ sở này (để tính số tháng đã học).
         (select min(f.start_date) from app.enrollment_class f join app.enrollment fe on fe.id = f.enrollment_id
           join app.class fc on fc.id = f.class_id
           where fe.student_id = e.student_id and fc.branch_id = c.branch_id and f.end_reason is distinct from 'NHAP_NHAM')
    from unnest(p_dates) as x (d)
    join app.enrollment_class ec on ec.start_date <= x.d and (ec.end_date is null or ec.end_date > x.d)
                                and ec.end_reason is distinct from 'NHAP_NHAM'
    join app.enrollment e on e.id = ec.enrollment_id and not e.is_demo
    join app.class c on c.id = ec.class_id and not c.is_demo and c.status_code in ('DA_DUYET', 'DA_DONG')
    left join ex on ex.enrollment_id = e.id
   where (p_branches is null or c.branch_id = any (p_branches))
     -- E2: đã rời vì hết giờ trước ngày d thì không còn đang học.
     and not (ex.exit_date is not null and ex.exit_date < x.d)
     -- Đang bảo lưu ngày d thì không tính.
     and not exists (select from app.enrollment_hold h
                      where h.enrollment_id = e.id and h.status_code in ('DANG_BAO_LUU', 'KET_THUC')
                        and h.start_date <= x.d and (h.end_date is null or h.end_date >= x.d));
$$;

-- ---------------------------------------------------------------------------
-- (6) Phiếu tái tục kèm kết cục (chỉ số 9–12).
-- Ai gọi: các hàm bckd_e_*. Đầu vào: mảng cơ sở (cơ sở của phiếu; null = tất cả).
-- Kết quả: mỗi phiếu một dòng: tháng đến lượt (tháng của ngày hết giờ dự kiến), kết cục, ngày kết thúc, tiền các đơn đã duyệt của phiếu.
--   CHOT = L8; DUNG = L5 do em dừng học ở lớp đó (Q-84, loại khỏi tỉ lệ); MAT = L5 khác;
--   QUA_HAN = còn mở quá ngày hết giờ dự kiến + upsale_overdue_days (Q-84); MO = còn mở.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_e_tickets(p_branches uuid[])
returns table (ticket_id uuid, branch_id uuid, class_id uuid, student_id uuid, grade_code text, substage_code text,
               due_month date, expected_end_date date, outcome text, end_date date, revenue bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select t.id, t.branch_id, t.class_id, t.student_id, c.grade_code, t.substage_code,
         date_trunc('month', t.expected_end_date)::date, t.expected_end_date, o.outcome,
         case o.outcome
           when 'QUA_HAN' then t.expected_end_date + app.get_setting_int('upsale_overdue_days', t.branch_id)::integer
           when 'MO' then null
           else (t.closed_at at time zone 'Asia/Ho_Chi_Minh')::date
         end,
         -- E3: tiền của chính phiếu = tổng đơn đã duyệt gắn phiếu, bỏ đơn mẫu và đơn đầu kỳ.
         coalesce((select sum(so.total_amount) from app.sales_order so
                    where so.renewal_ticket_id = t.id and so.status_code = 'DA_DUYET'
                      and not coalesce(so.is_demo, false) and not coalesce(so.is_opening, false)), 0)::bigint
    from app.upsale_ticket t
    join app.class c on c.id = t.class_id and not c.is_demo
    cross join lateral (
      select case
               when t.stage_code = 'L8' then 'CHOT'
               -- L5 do dừng học (Q-84): lịch đối soát đóng phiếu với lý do hệ thống DUNG_HOC (mục 1b dưới).
               when t.stage_code = 'L5' and t.lost_reason_code = 'DUNG_HOC' then 'DUNG'
               when t.stage_code = 'L5' then 'MAT'
               -- Q-84: phiếu còn mở quá hạn tính là chưa tái tục.
               when t.closed_at is null and t.expected_end_date is not null
                    and t.expected_end_date + app.get_setting_int('upsale_overdue_days', t.branch_id)::integer
                        < (now() at time zone 'Asia/Ho_Chi_Minh')::date then 'QUA_HAN'
               else 'MO'
             end as outcome) o
   where p_branches is null or t.branch_id = any (p_branches);
$$;

-- ---------------------------------------------------------------------------
-- (7) Chuyên cần một em ở một lớp trong khoảng ngày (nhóm chuyên cần của phiếu tái tục). Luật R-DD-02 như report.class_attendance:
-- (Có mặt + Đi muộn) ÷ số ô giáo viên đã điểm danh, buổi Done, bỏ học thử, bỏ dòng không hiệu lực. Không có ô nào thì null.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_e_student_attend(p_student uuid, p_class uuid, p_from date, p_to date)
returns numeric
language sql
stable
security definer
set search_path = ''
as $$
  select app.bckd_pct(count(*) filter (where a.teacher_status_code in ('CO_MAT', 'DI_MUON')),
                        count(*) filter (where a.teacher_status_code is not null))
    from app.session_attendance a
    join app.class_session s on s.id = a.session_id and s.status_code = 'DONE' and s.session_date between p_from and p_to
   where a.student_id = p_student and a.class_id = p_class and a.is_active and not a.is_trial;
$$;

-- ---------------------------------------------------------------------------
-- (8) Gói một chỉ số theo khuôn chung A1 (mig 917): T1 có by_branch, T2 có system_avg và by_dim.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_e_pack(p_tier text, p_value numeric, p_cmp numeric, p_n bigint, p_status text,
                                           p_by_branch jsonb, p_system_avg numeric, p_by_dim jsonb, p_series jsonb, p_extra jsonb default '{}')
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select jsonb_build_object('value', p_value, 'cmp', p_cmp, 'target', null, 'status', p_status, 'n', p_n, 'series', p_series)
         || case when p_tier = 'T1' then jsonb_build_object('by_branch', coalesce(p_by_branch, '[]'))
                 else jsonb_build_object('system_avg', p_system_avg, 'by_dim', coalesce(p_by_dim, '{}')) end
         || coalesce(p_extra, '{}');
$$;

-- ---------------------------------------------------------------------------
-- (9) Chỉ số 9 · Phiếu đến lượt tháng này và tháng sau: Đã chốt / Mất / Dừng học / Còn mở / Chưa có phiếu.
-- «Chưa có phiếu» = cặp (em, lớp) có hết giờ dự kiến trong tháng theo app.upsale_candidates() (luật GD-07) mà chưa có phiếu đang mở
-- hay phiếu cùng tháng. Chỉ đúng cho tháng này và tháng sau (hàm ứng viên tính theo giờ còn hiện tại).
-- Đầu vào: mảng cơ sở, tháng (ngày 1). Kết quả: mỗi cơ sở một dòng và một dòng tổng (branch_id null).
-- ---------------------------------------------------------------------------
create or replace function app.bckd_e_due(p_branches uuid[], p_month date)
returns table (branch_id uuid, chot bigint, lost bigint, stopped bigint, open_cnt bigint, no_ticket bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with rows as (
    select t.branch_id, t.outcome from app.bckd_e_tickets(p_branches) t where t.due_month = p_month
    union all
    select c.branch_id, 'CHUA_CO'
      from app.upsale_candidates() c
      join app.class k on k.id = c.class_id and not k.is_demo
     where date_trunc('month', c.expected_end_date)::date = p_month
       and (p_branches is null or c.branch_id = any (p_branches))
       and not exists (select from app.upsale_ticket t where t.student_id = c.student_id and t.class_id = c.class_id
                         and (t.closed_at is null or date_trunc('month', t.expected_end_date)::date = p_month)))
  select r.branch_id,
         count(*) filter (where r.outcome = 'CHOT'), count(*) filter (where r.outcome in ('MAT', 'QUA_HAN')),
         count(*) filter (where r.outcome = 'DUNG'), count(*) filter (where r.outcome = 'MO'),
         count(*) filter (where r.outcome = 'CHUA_CO')
    from rows r
   group by grouping sets ((r.branch_id), ());
$$;

-- ---------------------------------------------------------------------------
-- (10) Tỉ lệ tái tục và tiền mỗi phiếu chốt trong một kỳ (chỉ số 10, 11). Phiếu kết thúc trong kỳ; bỏ phiếu do dừng học (Q-84).
-- Kết quả: mỗi cơ sở một dòng và dòng tổng: số chốt, số mất (kể cả quá hạn), tiền của các phiếu chốt.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_e_renew(p_branches uuid[], p_from date, p_to date)
returns table (branch_id uuid, chot bigint, lost bigint, revenue bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select t.branch_id, count(*) filter (where t.outcome = 'CHOT'), count(*) filter (where t.outcome in ('MAT', 'QUA_HAN')),
         coalesce(sum(t.revenue) filter (where t.outcome = 'CHOT'), 0)::bigint
    from app.bckd_e_tickets(p_branches) t
   where t.outcome in ('CHOT', 'MAT', 'QUA_HAN') and t.end_date between p_from and p_to
   group by grouping sets ((t.branch_id), ());
$$;

-- ---------------------------------------------------------------------------
-- (11) Dòng học sinh trong kỳ (chỉ số 13, 14): mỗi (cơ sở, em) có mặt đầu kỳ hoặc cuối kỳ một dòng.
-- Đầu kỳ = p_from; cuối kỳ = min(p_to, hôm nay). Vào = không đang học đầu kỳ, đang học cuối kỳ; Rời = ngược lại.
-- Lý do vào: CHUYEN_DEN (chuyển cơ sở đến) > MOI (lần đầu học ở cơ sở) > BAO_LUU_VE (hết bảo lưu trong kỳ) > QUAY_LAI.
-- Lý do rời, xét theo thứ tự (E thiết kế mục 13): CHUYEN_DI > BAO_LUU > DUNG (đơn dừng đã duyệt) > HET_GIO (E2) > KHAC.
-- Chuyển lớp trong cùng cơ sở không là vào hay rời (em vẫn đang học ở cơ sở).
-- ---------------------------------------------------------------------------
create or replace function app.bckd_e_flow(p_branches uuid[], p_from date, p_to date)
returns table (branch_id uuid, student_id uuid, grade_code text, at_start boolean, at_end boolean, in_kind text, out_kind text, tenure_months integer)
language sql
stable
security definer
set search_path = ''
as $$
  with lim as (select p_from as d0, least(p_to, (now() at time zone 'Asia/Ho_Chi_Minh')::date) as d1),
  act as materialized (select a.* from lim, app.bckd_e_active(p_branches, array[lim.d0, lim.d1]) a),
  per as (
    select a.branch_id, a.student_id, min(a.grade_code) as grade_code, min(a.first_start) as first_start,
           bool_or(a.d = l.d0) as s, bool_or(a.d = l.d1) as e
      from act a, lim l group by a.branch_id, a.student_id),
  ex as materialized (select * from app.bckd_e_exits(p_branches)),
  -- Ghi danh của em ở cơ sở (để tra bảo lưu, dừng, hết giờ).
  enr as (
    select distinct p.branch_id, p.student_id, e.id as enrollment_id
      from per p join app.enrollment e on e.student_id = p.student_id
      join app.enrollment_class ec on ec.enrollment_id = e.id
      join app.class c on c.id = ec.class_id and c.branch_id = p.branch_id)
  select p.branch_id, p.student_id, p.grade_code, p.s, p.e,
         case when p.s or not p.e then null
              when exists (select from app.class_transfer x where x.student_id = p.student_id and x.to_branch_id = p.branch_id
                             and x.kind_code = 'CHUYEN_CO_SO' and x.status_code = 'DA_CHUYEN' and x.start_date between l.d0 and l.d1) then 'CHUYEN_DEN'
              when p.first_start >= l.d0 then 'MOI'
              when exists (select from enr n join app.enrollment_hold h on h.enrollment_id = n.enrollment_id
                            where n.branch_id = p.branch_id and n.student_id = p.student_id
                              and h.end_date between l.d0 and l.d1) then 'BAO_LUU_VE'
              else 'QUAY_LAI' end,
         case when not p.s or p.e then null
              when exists (select from app.class_transfer x where x.student_id = p.student_id and x.from_branch_id = p.branch_id
                             and x.kind_code = 'CHUYEN_CO_SO' and x.status_code = 'DA_CHUYEN' and x.start_date between l.d0 and l.d1) then 'CHUYEN_DI'
              when exists (select from enr n join app.enrollment_hold h on h.enrollment_id = n.enrollment_id
                            where n.branch_id = p.branch_id and n.student_id = p.student_id
                              and h.status_code in ('DANG_BAO_LUU', 'KET_THUC') and h.start_date between l.d0 and l.d1) then 'BAO_LUU'
              when exists (select from enr n join app.enrollment_stop st on st.enrollment_id = n.enrollment_id
                            where n.branch_id = p.branch_id and n.student_id = p.student_id and st.status_code = 'DA_DUYET') then 'DUNG'
              when exists (select from enr n join ex on ex.enrollment_id = n.enrollment_id
                            where n.branch_id = p.branch_id and n.student_id = p.student_id and ex.exit_date between l.d0 and l.d1) then 'HET_GIO'
              else 'KHAC' end,
         -- Số tháng đã học: từ ngày bắt đầu học đầu tiên ở cơ sở đến cuối kỳ.
         (extract(year from age(l.d1, p.first_start)) * 12 + extract(month from age(l.d1, p.first_start)))::integer -- allow-number: 12 tháng một năm
    from per p, lim l;
$$;

-- Nhóm số tháng đã học theo mốc tham số bc_tenure_buckets ('1,3,6' → 0–1, 2–3, 4–6, trên 6).
create or replace function app.bckd_e_tenure_label(p_months integer)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  with m as (select x::integer as hi, row_number() over () as k
               from unnest(string_to_array(app.get_setting('bc_tenure_buckets'), ',')) as x),
       b as (select m.hi, coalesce(lag(m.hi) over (order by m.k) + 1, 0) as lo from m)
  select coalesce((select b.lo || '–' || b.hi from b where p_months between b.lo and b.hi order by b.hi limit 1),
                  'Trên ' || (select max(m.hi) from m));
$$;

-- ---------------------------------------------------------------------------
-- (12) Chuyên cần theo lớp và tuần (chỉ số 15). Luật R-DD-02 như report.class_attendance.
-- Kết quả: mỗi (cơ sở, lớp, tuần bắt đầu thứ Hai) số ô đã điểm danh và số ô có mặt.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_e_attend(p_branches uuid[], p_from date, p_to date)
returns table (branch_id uuid, class_id uuid, grade_code text, week date, marked bigint, present bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select c.branch_id, c.id, c.grade_code, date_trunc('week', s.session_date)::date,
         count(*) filter (where a.teacher_status_code is not null),
         count(*) filter (where a.teacher_status_code in ('CO_MAT', 'DI_MUON'))
    from app.class_session s
    join app.class c on c.id = s.class_id and not c.is_demo
    join app.session_attendance a on a.session_id = s.id and a.is_active and not a.is_trial
   where s.status_code = 'DONE' and s.session_date between p_from and p_to
     and (p_branches is null or c.branch_id = any (p_branches))
   group by c.branch_id, c.id, c.grade_code, date_trunc('week', s.session_date);
$$;

-- ---------------------------------------------------------------------------
-- (13) Lấp đầy lớp nhóm tại một ngày (chỉ số 16): lớp đang chạy (Đã duyệt), không phải lớp riêng (LR), không phải lớp mẫu.
-- Sĩ số = số em đang học ngày đó (định nghĩa E1). Lớp chưa đặt sĩ số tối đa (0) trả fill_pct null để đếm riêng, không giấu.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_e_fill(p_branches uuid[], p_day date)
returns table (branch_id uuid, class_id uuid, class_code text, grade_code text, students bigint, max_students integer, fill_pct numeric, bucket text)
language sql
stable
security definer
set search_path = ''
as $$
  with act as materialized (select a.class_id, count(distinct a.student_id) as n from app.bckd_e_active(p_branches, array[p_day]) a group by a.class_id)
  select c.branch_id, c.id, c.code, c.grade_code, coalesce(a.n, 0), c.max_students,
         case when c.max_students > 0 then app.bckd_pct(coalesce(a.n, 0), c.max_students) end,
         case when c.max_students <= 0 then 'CHUA_DAT'
              when app.bckd_pct(coalesce(a.n, 0), c.max_students) < app.get_setting_int('bc_fill_low_pct', c.branch_id) then 'VANG'
              when app.bckd_pct(coalesce(a.n, 0), c.max_students) > app.get_setting_int('bc_fill_high_pct', c.branch_id) then 'DAY'
              else 'VUA' end
    from app.class c
    left join act a on a.class_id = c.id
   where c.status_code = 'DA_DUYET' and not c.is_demo and c.class_type_code <> 'LR'
     and (p_branches is null or c.branch_id = any (p_branches));
$$;

-- Dãy n tháng (ngày 1) kết thúc ở tháng chứa p_day, cũ trước.
create or replace function app.bckd_e_months(p_day date, p_n integer)
returns table (k integer, m date)
language sql
immutable
set search_path = ''
as $$
  select g, (date_trunc('month', p_day::timestamp) - make_interval(months => p_n - 1 - g))::date from generate_series(0, p_n - 1) g;
$$;

-- ---------------------------------------------------------------------------
-- (15) M09_PHIEU_DEN_LUOT. value = tổng đến lượt tháng này; extra this_month / next_month chia 5 cột. Không chấm trạng thái.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_e_m09(p_tier text, p_to date, p_branches uuid[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_m date := date_trunc('month', p_to)::date;
  v_next date := (date_trunc('month', p_to) + interval '1 month')::date;
  v_cur jsonb;
  v_nx jsonb;
begin
  select jsonb_object_agg(coalesce(d.branch_id::text, 'TONG'), to_jsonb(d) - 'branch_id') into v_cur from app.bckd_e_due(p_branches, v_m) d;
  select jsonb_object_agg(coalesce(d.branch_id::text, 'TONG'), to_jsonb(d) - 'branch_id') into v_nx from app.bckd_e_due(p_branches, v_next) d;
  return app.bckd_e_pack(
    p_tier,
    (select coalesce(sum(x::bigint), 0) from jsonb_each_text(coalesce(v_cur -> 'TONG', '{}')) as j (k, x)),
    null, null, null,
    (select jsonb_agg(jsonb_build_object('branch_id', b, 'this_month', v_cur -> b::text, 'next_month', v_nx -> b::text))
       from unnest(p_branches) b),
    null, '{}', null,
    jsonb_build_object('month', v_m, 'this_month', v_cur -> 'TONG', 'next_month_start', v_next, 'next_month', v_nx -> 'TONG'));
end;
$$;

-- ---------------------------------------------------------------------------
-- (16) M10_TAI_TUC: L8 ÷ (L8 + L5 + quá hạn) theo ngày kết thúc trong kỳ, bỏ L5 do dừng học (R-BC-03 sửa theo Q-84).
-- by_dim (T2): lý do (giai đoạn con, kèm phía mình/khách), khối, nhóm chuyên cần (cửa sổ bc_attend_window_days trước ngày hết giờ).
-- series: 12 tháng.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_e_m10(p_tier text, p_from date, p_to date, p_cmp_from date, p_cmp_to date, p_branches uuid[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_b uuid := case when p_tier = 'T2' then p_branches[1] end;
  v_tot record; v_cmp record; v_sys record;
  v_by_branch jsonb; v_dim jsonb; v_series jsonb; v_win integer := app.get_setting_int('bc_attend_window_days')::integer;
begin
  select * into v_tot from app.bckd_e_renew(p_branches, p_from, p_to) r where r.branch_id is null;
  select * into v_cmp from app.bckd_e_renew(p_branches, p_cmp_from, p_cmp_to) r where r.branch_id is null;
  -- T1 không có số chung hệ thống: gán bản ghi toàn null cùng tên cột (không gọi hàm) để câu return đọc được trường.
  select null::uuid as branch_id, null::bigint as chot, null::bigint as lost, null::bigint as revenue into v_sys;
  if p_tier = 'T2' then
    select * into v_sys from app.bckd_e_renew(null, p_from, p_to) r where r.branch_id is null;
  end if;
  select jsonb_agg(jsonb_build_object('branch_id', b, 'value', app.bckd_pct(c.chot, c.chot + c.lost), 'n', c.chot + c.lost,
           'cmp', app.bckd_pct(k.chot, k.chot + k.lost),
           'status', app.bckd_rate_status(app.bckd_pct(c.chot, c.chot + c.lost), (c.chot + c.lost)::integer,
                       app.get_setting_int('bc_renew_good_pct', b), app.get_setting_int('bc_renew_bad_pct', b), true, b)))
    into v_by_branch
    from unnest(p_branches) b
    left join app.bckd_e_renew(p_branches, p_from, p_to) c on c.branch_id = b
    left join app.bckd_e_renew(p_branches, p_cmp_from, p_cmp_to) k on k.branch_id = b;
  if p_tier = 'T2' then
    with t as materialized (
      select t.*, app.bckd_e_student_attend(t.student_id, t.class_id, t.expected_end_date - v_win, t.expected_end_date) as att
        from app.bckd_e_tickets(p_branches) t
       where t.outcome in ('CHOT', 'MAT', 'QUA_HAN') and t.end_date between p_from and p_to)
    select jsonb_build_object(
      -- Mất tái tục hiện theo từng lý do (giai đoạn con L5), không chia «phía mình / phía khách» (anh bác 15:41, thư Chat 15:46).
      'reason', (select coalesce(jsonb_agg(jsonb_build_object('key', x.key, 'name', x.name, 'value', x.n) order by x.n desc), '[]')
                   from (select case when t.outcome = 'QUA_HAN' then 'QUA_HAN' else t.substage_code end as key,
                                case when t.outcome = 'QUA_HAN' then 'Quá hạn chưa chốt' else coalesce(ci.name, t.substage_code) end as name,
                                count(*) as n
                           from t left join app.catalog_item ci on ci.catalog_code = 'UPSALE_SUBSTAGE' and ci.code = t.substage_code
                          where t.outcome <> 'CHOT' group by 1, 2) x), -- allow-number: vị trí cột trong group by
      'grade', (select coalesce(jsonb_agg(jsonb_build_object('key', g.k, 'value', app.bckd_pct(g.c, g.n), 'n', g.n) order by g.k), '[]')
                  from (select coalesce(t.grade_code, '') as k, count(*) filter (where t.outcome = 'CHOT') as c, count(*) as n from t group by 1) g),
      'attendance', (select coalesce(jsonb_agg(jsonb_build_object('key', a.k, 'value', app.bckd_pct(a.c, a.n), 'n', a.n) order by a.k), '[]')
                       from (select coalesce(app.bckd_rate_status(t.att, null::integer, app.get_setting_int('bc_attend_good_pct', t.branch_id),
                                       app.get_setting_int('bc_attend_bad_pct', t.branch_id), true, t.branch_id), 'CHUA_CO') as k,
                                    count(*) filter (where t.outcome = 'CHOT') as c, count(*) as n from t group by 1) a))
      into v_dim from (select 1) one;
  end if;
  select jsonb_agg(jsonb_build_object('month', mo.m, 'value', app.bckd_pct(r.chot, r.chot + r.lost), 'n', coalesce(r.chot + r.lost, 0)) order by mo.k)
    into v_series
    from app.bckd_e_months(p_to, 12) mo -- allow-number: đường 12 tháng (concept mục 6)
    left join lateral (select * from app.bckd_e_renew(p_branches, mo.m, (mo.m + interval '1 month - 1 day')::date) r where r.branch_id is null) r on true;
  return app.bckd_e_pack(p_tier, app.bckd_pct(v_tot.chot, v_tot.chot + v_tot.lost), app.bckd_pct(v_cmp.chot, v_cmp.chot + v_cmp.lost),
           coalesce(v_tot.chot + v_tot.lost, 0),
           app.bckd_rate_status(app.bckd_pct(v_tot.chot, v_tot.chot + v_tot.lost), (v_tot.chot + v_tot.lost)::integer,
             app.get_setting_int('bc_renew_good_pct', v_b), app.get_setting_int('bc_renew_bad_pct', v_b), true, v_b),
           v_by_branch, app.bckd_pct(v_sys.chot, v_sys.chot + v_sys.lost), v_dim, v_series);
end;
$$;

-- ---------------------------------------------------------------------------
-- (17) M11_DS_MOI_PHIEU (E3): tổng tiền đơn đã duyệt của chính các phiếu L8 kết thúc trong kỳ ÷ số phiếu đó. Không chấm trạng thái.
-- «Tái tục ngoài phiếu» (đơn từ cơ hội cho em đã ghi danh) thuộc chỉ số 1 của mig 917 (TAI_TUC_NGOAI), không tính ở đây.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_e_m11(p_tier text, p_from date, p_to date, p_cmp_from date, p_cmp_to date, p_branches uuid[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_tot record; v_cmp record; v_sys record; v_by_branch jsonb; v_dim jsonb; v_series jsonb;
begin
  select * into v_tot from app.bckd_e_renew(p_branches, p_from, p_to) r where r.branch_id is null;
  select * into v_cmp from app.bckd_e_renew(p_branches, p_cmp_from, p_cmp_to) r where r.branch_id is null;
  -- T1 không có số chung hệ thống: gán bản ghi toàn null cùng tên cột (không gọi hàm) để câu return đọc được trường.
  select null::uuid as branch_id, null::bigint as chot, null::bigint as lost, null::bigint as revenue into v_sys;
  if p_tier = 'T2' then
    select * into v_sys from app.bckd_e_renew(null, p_from, p_to) r where r.branch_id is null;
    select jsonb_build_object('grade', coalesce(jsonb_agg(jsonb_build_object('key', g.k, 'value', round(g.s::numeric / nullif(g.n, 0)), 'n', g.n) order by g.k), '[]'))
      into v_dim
      from (select coalesce(t.grade_code, '') as k, sum(t.revenue) as s, count(*) as n from app.bckd_e_tickets(p_branches) t
             where t.outcome = 'CHOT' and t.end_date between p_from and p_to group by 1) g;
  end if;
  select jsonb_agg(jsonb_build_object('branch_id', b, 'value', round(c.revenue::numeric / nullif(c.chot, 0)), 'n', c.chot,
                                      'cmp', round(k.revenue::numeric / nullif(k.chot, 0))))
    into v_by_branch
    from unnest(p_branches) b
    left join app.bckd_e_renew(p_branches, p_from, p_to) c on c.branch_id = b
    left join app.bckd_e_renew(p_branches, p_cmp_from, p_cmp_to) k on k.branch_id = b;
  select jsonb_agg(jsonb_build_object('month', mo.m, 'value', round(r.revenue::numeric / nullif(r.chot, 0)), 'n', coalesce(r.chot, 0)) order by mo.k)
    into v_series
    from app.bckd_e_months(p_to, 12) mo -- allow-number: đường 12 tháng (concept mục 6)
    left join lateral (select * from app.bckd_e_renew(p_branches, mo.m, (mo.m + interval '1 month - 1 day')::date) r where r.branch_id is null) r on true;
  return app.bckd_e_pack(p_tier, round(v_tot.revenue::numeric / nullif(v_tot.chot, 0)), round(v_cmp.revenue::numeric / nullif(v_cmp.chot, 0)),
           coalesce(v_tot.chot, 0), null, v_by_branch, round(v_sys.revenue::numeric / nullif(v_sys.chot, 0)), v_dim, v_series);
end;
$$;

-- ---------------------------------------------------------------------------
-- (18) Tái tục tiềm năng tháng sau của một tập cơ sở (một số): phiếu đến lượt tháng sau còn mở + chưa có phiếu
-- × tỉ lệ tái tục bc_potential_months tháng trước × tiền mỗi phiếu chốt cùng khoảng, cộng tiền phiếu đến lượt tháng sau đã chốt.
-- Mẫu dưới bc_min_sample thì dùng tỉ lệ và tiền của toàn hệ thống (ghi chú DUNG_TI_LE_HE_THONG).
-- ---------------------------------------------------------------------------
create or replace function app.bckd_e_potential(p_branches uuid[], p_to date)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_next date := (date_trunc('month', p_to) + interval '1 month')::date;
  v_hist_to date := (date_trunc('month', p_to) - interval '1 day')::date;
  v_hist_from date := (date_trunc('month', p_to) - make_interval(months => app.get_setting_int('bc_potential_months')::integer))::date;
  v_due record; v_r record; v_secured bigint; v_note text;
begin
  select * into v_due from app.bckd_e_due(p_branches, v_next) d where d.branch_id is null;
  select * into v_r from app.bckd_e_renew(p_branches, v_hist_from, v_hist_to) r where r.branch_id is null;
  if coalesce(v_r.chot + v_r.lost, 0) < app.get_setting_int('bc_min_sample') or coalesce(v_r.chot, 0) = 0 then
    select * into v_r from app.bckd_e_renew(null, v_hist_from, v_hist_to) r where r.branch_id is null;
    v_note := 'DUNG_TI_LE_HE_THONG';
  end if;
  select coalesce(sum(t.revenue), 0) into v_secured from app.bckd_e_tickets(p_branches) t where t.due_month = v_next and t.outcome = 'CHOT';
  return jsonb_build_object(
    'value', v_secured + coalesce(round((v_due.open_cnt + v_due.no_ticket) * v_r.chot::numeric / nullif(v_r.chot + v_r.lost, 0)
                                        * v_r.revenue / nullif(v_r.chot, 0)), 0),
    'secured', v_secured, 'due_open', v_due.open_cnt + v_due.no_ticket, 'rate', app.bckd_pct(v_r.chot, v_r.chot + v_r.lost),
    'per_ticket', round(v_r.revenue::numeric / nullif(v_r.chot, 0)), 'note', v_note,
    'target', (select sum(st.value) from app.sales_target st
                where st.target_month = v_next and st.kind = 'DS_TAI_TUC' and (p_branches is null or st.branch_id = any (p_branches))));
end;
$$;

-- (19) M12_TIEM_NANG: so với mục tiêu DS_TAI_TUC tháng sau (mig 911); chấm theo nhịp bc_pace_good_pct / bc_pace_warn_pct (Q-87). Không có mục tiêu thì không chấm.
create or replace function app.bckd_e_m12(p_tier text, p_to date, p_branches uuid[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_b uuid := case when p_tier = 'T2' then p_branches[1] end;
  v_p jsonb := app.bckd_e_potential(p_branches, p_to);
  v_pct numeric := app.bckd_pct((v_p ->> 'value')::numeric, nullif((v_p ->> 'target')::numeric, 0));
begin
  return app.bckd_e_pack(p_tier, (v_p ->> 'value')::numeric, null, null,
           app.bckd_rate_status(v_pct, null::integer, app.get_setting_int('bc_pace_good_pct', v_b), app.get_setting_int('bc_pace_warn_pct', v_b), true, v_b),
           (select jsonb_agg(app.bckd_e_potential(array[b], p_to) || jsonb_build_object('branch_id', b)) from unnest(p_branches) b),
           null, '{}', null,
           jsonb_build_object('target', (v_p ->> 'target')::numeric, 'detail', v_p - 'value' - 'target'));
end;
$$;

-- ---------------------------------------------------------------------------
-- (20) M13_DANG_HOC: số em đang học cuối kỳ (E1), thác nước đầu kỳ → vào theo lý do → rời theo lý do → cuối kỳ.
-- Tổng (T1, system_avg) đếm theo em, không cộng thẳng các cơ sở (em học hai cơ sở tính một). series: cuối 12 tháng.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_e_m13(p_tier text, p_from date, p_to date, p_cmp_from date, p_cmp_to date, p_branches uuid[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_end integer; v_start integer; v_cmp integer; v_flow jsonb; v_by_branch jsonb; v_dim jsonb; v_series jsonb;
begin
  with f as materialized (select * from app.bckd_e_flow(p_branches, p_from, p_to))
  select count(distinct f.student_id) filter (where f.at_end), count(distinct f.student_id) filter (where f.at_start),
         jsonb_build_object(
           'in', (select coalesce(jsonb_object_agg(x.k, x.n), '{}') from (select f2.in_kind as k, count(*) as n from f f2 where f2.in_kind is not null group by 1) x),
           'out', (select coalesce(jsonb_object_agg(x.k, x.n), '{}') from (select f2.out_kind as k, count(*) as n from f f2 where f2.out_kind is not null group by 1) x)),
         (select jsonb_agg(y.j) from (
            select jsonb_build_object('branch_id', b, 'value', count(f2.student_id) filter (where f2.at_end), 'start', count(f2.student_id) filter (where f2.at_start),
                   'in', count(f2.in_kind), 'out', count(f2.out_kind)) as j
              from unnest(p_branches) b left join f f2 on f2.branch_id = b group by b) y),
         jsonb_build_object('grade', (select coalesce(jsonb_agg(jsonb_build_object('key', x.k, 'value', x.n) order by x.k), '[]')
                                        from (select coalesce(f2.grade_code, '') as k, count(*) as n from f f2 where f2.at_end group by 1) x))
    into v_end, v_start, v_flow, v_by_branch, v_dim
    from f;
  select count(distinct a.student_id) into v_cmp from app.bckd_e_active(p_branches, array[least(p_cmp_to, v_today)]) a;
  select jsonb_agg(jsonb_build_object('month', mo.m, 'value', (select count(distinct a.student_id) from app.bckd_e_active(p_branches,
                     array[least((mo.m + interval '1 month - 1 day')::date, v_today)]) a)) order by mo.k)
    into v_series
    from app.bckd_e_months(p_to, 12) mo; -- allow-number: đường 12 tháng (concept mục 6)
  return app.bckd_e_pack(p_tier, v_end, v_cmp, null, null, v_by_branch,
           case when p_tier = 'T2' then (select count(distinct a.student_id) from app.bckd_e_active(null, array[least(p_to, v_today)]) a) end,
           v_dim, v_series, jsonb_build_object('start', v_start, 'flow', v_flow));
end;
$$;

-- ---------------------------------------------------------------------------
-- (21) M14_TI_LE_ROI: số em rời ÷ số em đang học đầu kỳ. Chấm trạng thái theo «dừng giữa chừng» = chỉ lý do DUNG (thấp là tốt, Q-87).
-- by_dim (T2): lý do, khối, nhóm số tháng đã học.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_e_rates_out(p_branches uuid[], p_from date, p_to date)
returns table (branch_id uuid, start_n bigint, out_n bigint, stop_n bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select f.branch_id, count(*) filter (where f.at_start), count(*) filter (where f.out_kind is not null), count(*) filter (where f.out_kind = 'DUNG')
    from app.bckd_e_flow(p_branches, p_from, p_to) f
   group by grouping sets ((f.branch_id), ());
$$;

create or replace function app.bckd_e_m14(p_tier text, p_from date, p_to date, p_cmp_from date, p_cmp_to date, p_branches uuid[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_b uuid := case when p_tier = 'T2' then p_branches[1] end;
  v_cur record; v_cmp record; v_sys record; v_by_branch jsonb; v_dim jsonb;
begin
  select * into v_cur from app.bckd_e_rates_out(p_branches, p_from, p_to) r where r.branch_id is null;
  select * into v_cmp from app.bckd_e_rates_out(p_branches, p_cmp_from, p_cmp_to) r where r.branch_id is null;
  select jsonb_agg(jsonb_build_object('branch_id', b, 'value', app.bckd_pct(c.out_n, c.start_n), 'n', c.start_n,
           'dropout', app.bckd_pct(c.stop_n, c.start_n),
           'status', app.bckd_rate_status(app.bckd_pct(c.stop_n, c.start_n), c.start_n::integer, app.get_setting_numeric('bc_dropout_good_pct', b),
                       app.get_setting_numeric('bc_dropout_bad_pct', b), false, b)))
    into v_by_branch
    from unnest(p_branches) b left join app.bckd_e_rates_out(p_branches, p_from, p_to) c on c.branch_id = b;
  -- T1 không có số chung hệ thống: gán bản ghi toàn null cùng tên cột (không gọi hàm) để câu return đọc được trường.
  select null::uuid as branch_id, null::bigint as start_n, null::bigint as out_n, null::bigint as stop_n into v_sys;
  if p_tier = 'T2' then
    select * into v_sys from app.bckd_e_rates_out(null, p_from, p_to) r where r.branch_id is null;
    with f as materialized (select * from app.bckd_e_flow(p_branches, p_from, p_to) f where f.out_kind is not null)
    select jsonb_build_object(
      'reason', (select coalesce(jsonb_agg(jsonb_build_object('key', x.k, 'value', x.n) order by x.n desc), '[]')
                   from (select f.out_kind as k, count(*) as n from f group by 1) x),
      'grade', (select coalesce(jsonb_agg(jsonb_build_object('key', x.k, 'value', x.n) order by x.k), '[]')
                  from (select coalesce(f.grade_code, '') as k, count(*) as n from f group by 1) x),
      'tenure', (select coalesce(jsonb_agg(jsonb_build_object('key', x.k, 'value', x.n) order by x.lo), '[]')
                   from (select app.bckd_e_tenure_label(f.tenure_months) as k, min(f.tenure_months) as lo, count(*) as n from f group by 1) x))
      into v_dim;
  end if;
  return app.bckd_e_pack(p_tier, app.bckd_pct(v_cur.out_n, v_cur.start_n), app.bckd_pct(v_cmp.out_n, v_cmp.start_n), coalesce(v_cur.start_n, 0),
           app.bckd_rate_status(app.bckd_pct(v_cur.stop_n, v_cur.start_n), v_cur.start_n::integer, app.get_setting_numeric('bc_dropout_good_pct', v_b),
             app.get_setting_numeric('bc_dropout_bad_pct', v_b), false, v_b),
           v_by_branch, app.bckd_pct(v_sys.out_n, v_sys.start_n), v_dim, null,
           jsonb_build_object('dropout', app.bckd_pct(v_cur.stop_n, v_cur.start_n), 'dropout_cmp', app.bckd_pct(v_cmp.stop_n, v_cmp.start_n)));
end;
$$;

-- ---------------------------------------------------------------------------
-- (22) M15_CHUYEN_CAN: (Có mặt + Đi muộn) ÷ ô đã điểm danh trong kỳ (R-DD-02). n = số ô. by_dim (T2): lớp, khối. series: 12 tuần.
-- Điểm danh trước khi chạy hệ thống (legacy_attendance_record) không trộn vào.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_e_m15(p_tier text, p_from date, p_to date, p_cmp_from date, p_cmp_to date, p_branches uuid[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_b uuid := case when p_tier = 'T2' then p_branches[1] end;
  v_weeks integer := 12; -- allow-number: đường 12 tuần (concept mục 6)
  v_val numeric; v_n bigint; v_cmp numeric; v_sys numeric; v_by_branch jsonb; v_dim jsonb; v_series jsonb;
begin
  with a as materialized (select * from app.bckd_e_attend(p_branches, p_from, p_to))
  select app.bckd_pct(sum(a.present), sum(a.marked)), coalesce(sum(a.marked), 0),
         (select jsonb_agg(y.j) from (select jsonb_build_object('branch_id', b, 'value', app.bckd_pct(x.p, x.m), 'n', coalesce(x.m, 0),
                   'status', app.bckd_rate_status(app.bckd_pct(x.p, x.m), x.m::integer, app.get_setting_int('bc_attend_good_pct', b),
                                 app.get_setting_int('bc_attend_bad_pct', b), true, b)) as j
            from unnest(p_branches) b
            left join (select a2.branch_id, sum(a2.present) as p, sum(a2.marked) as m from a a2 group by 1) x on x.branch_id = b) y),
         jsonb_build_object(
           'class', (select coalesce(jsonb_agg(jsonb_build_object('key', x.code, 'class_id', x.class_id, 'value', app.bckd_pct(x.p, x.m), 'n', x.m)
                                               order by app.bckd_pct(x.p, x.m) nulls last), '[]')
                       from (select a2.class_id, c.code, sum(a2.present) as p, sum(a2.marked) as m from a a2 join app.class c on c.id = a2.class_id group by 1, 2) x), -- allow-number: vị trí cột trong group by
           'grade', (select coalesce(jsonb_agg(jsonb_build_object('key', x.k, 'value', app.bckd_pct(x.p, x.m), 'n', x.m) order by x.k), '[]')
                       from (select coalesce(a2.grade_code, '') as k, sum(a2.present) as p, sum(a2.marked) as m from a a2 group by 1) x))
    into v_val, v_n, v_by_branch, v_dim
    from a;
  select app.bckd_pct(sum(a.present), sum(a.marked)) into v_cmp from app.bckd_e_attend(p_branches, p_cmp_from, p_cmp_to) a;
  if p_tier = 'T2' then
    select app.bckd_pct(sum(a.present), sum(a.marked)) into v_sys from app.bckd_e_attend(null, p_from, p_to) a;
  end if;
  select jsonb_agg(jsonb_build_object('week', w.wk, 'value', app.bckd_pct(x.p, x.m), 'n', coalesce(x.m, 0)) order by w.wk)
    into v_series
    from generate_series(date_trunc('week', p_to) - make_interval(weeks => v_weeks - 1), date_trunc('week', p_to), interval '1 week') w (wk)
    left join (select a.week, sum(a.present) as p, sum(a.marked) as m
                 from app.bckd_e_attend(p_branches, (date_trunc('week', p_to) - make_interval(weeks => v_weeks - 1))::date, p_to) a group by 1) x
           on x.week = w.wk::date;
  return app.bckd_e_pack(p_tier, v_val, v_cmp, v_n,
           app.bckd_rate_status(v_val, v_n::integer, app.get_setting_int('bc_attend_good_pct', v_b), app.get_setting_int('bc_attend_bad_pct', v_b), true, v_b),
           v_by_branch, v_sys, case when p_tier = 'T2' then v_dim end, v_series);
end;
$$;

-- ---------------------------------------------------------------------------
-- (23) M16_LAP_DAY: lớp nhóm đang chạy tại cuối kỳ, chia VANG / VUA / DAY theo bc_fill_low_pct / bc_fill_high_pct (Q-87);
-- lớp chưa đặt sĩ số tối đa đếm riêng CHUA_DAT. value = tổng sĩ số ÷ tổng tối đa của các lớp đã đặt.
-- max_students không có lịch sử: kỳ quá khứ dùng giá trị hiện tại (Chat chốt 13:33). T2 by_dim.class: mỗi lớp một chấm.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_e_m16(p_tier text, p_to date, p_branches uuid[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_day date := least(p_to, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  v_val numeric; v_n bigint; v_buckets jsonb; v_by_branch jsonb; v_dim jsonb; v_sys numeric;
begin
  with f as materialized (select * from app.bckd_e_fill(p_branches, v_day))
  select app.bckd_pct(sum(f.students) filter (where f.max_students > 0), sum(f.max_students) filter (where f.max_students > 0)),
         count(*) filter (where f.max_students > 0),
         (select jsonb_object_agg(x.bucket, x.n) from (select f2.bucket, count(*) as n from f f2 group by 1) x),
         (select jsonb_agg(y.j) from (select jsonb_build_object('branch_id', b,
                   'value', app.bckd_pct(sum(f2.students) filter (where f2.max_students > 0), sum(f2.max_students) filter (where f2.max_students > 0)),
                   'VANG', count(f2.class_id) filter (where f2.bucket = 'VANG'), 'VUA', count(f2.class_id) filter (where f2.bucket = 'VUA'),
                   'DAY', count(f2.class_id) filter (where f2.bucket = 'DAY'), 'CHUA_DAT', count(f2.class_id) filter (where f2.bucket = 'CHUA_DAT')) as j
            from unnest(p_branches) b left join f f2 on f2.branch_id = b group by b) y),
         jsonb_build_object('class', (select coalesce(jsonb_agg(jsonb_build_object('key', f2.class_code, 'class_id', f2.class_id, 'value', f2.fill_pct,
                                                 'students', f2.students, 'max', f2.max_students, 'bucket', f2.bucket) order by f2.fill_pct nulls last), '[]') from f f2))
    into v_val, v_n, v_buckets, v_by_branch, v_dim
    from f;
  if p_tier = 'T2' then
    select app.bckd_pct(sum(f.students) filter (where f.max_students > 0), sum(f.max_students) filter (where f.max_students > 0))
      into v_sys from app.bckd_e_fill(null, v_day) f;
  end if;
  return app.bckd_e_pack(p_tier, v_val, null, v_n, null, v_by_branch, v_sys, case when p_tier = 'T2' then v_dim end, null,
           jsonb_build_object('as_of', v_day, 'buckets', coalesce(v_buckets, '{}')));
end;
$$;

-- ---------------------------------------------------------------------------
-- (23b) QUY_MO_LOP · «Quy mô lớp · xem theo chiều» (thư Chat 15:52, bản mẫu id t1-scale / t2-scale). Ảnh chụp tại ngày chốt
-- (min(cuối kỳ, hôm nay)), không có số so sánh, không chấm trạng thái.
-- Lớp đang chạy = lớp Đã duyệt có ít nhất một em đang học ngày đó (E1). Lượt học sinh: một em học hai lớp tính hai lượt.
-- Kèm riêng = loại lớp LR: vào số lớp và số lượt, KHÔNG vào sĩ số trung bình và % lấp đầy. % lấp đầy = lượt ÷ sĩ số tối đa, chỉ lớp nhóm
-- đã đặt sĩ số tối đa. Chiều chỉ nhận danh sách cố định (không SQL động): grade, subject, ctype, level, mode; T1 thêm branch.
-- Hình thức lấy theo ghi danh, nên một lớp có thể nằm ở hai hình thức: hàng theo hình thức không có sĩ số TB và % lấp đầy.
-- ---------------------------------------------------------------------------
-- Mỗi (chiều, giá trị) một dòng. Ai gọi: app.bckd_e_scale. Khoá rỗng '' = chưa có (lớp chưa có trình độ, ghi danh chưa có hình thức).
create or replace function app.bckd_e_scale_dims(p_branches uuid[], p_day date)
returns table (dim text, key text, classes bigint, students bigint, group_classes bigint, group_students bigint,
               avg_size numeric, fill_pct numeric, fill_num bigint, fill_den bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with seat as materialized (
    select a.class_id, c.class_type_code = 'LR' as is_private, c.max_students,
           jsonb_build_object('branch', c.branch_id::text, 'grade', c.grade_code, 'subject', c.subject_code, 'ctype', c.class_type_code,
                              'level', coalesce(c.level_code, ''), 'mode', coalesce(e.delivery_mode_code, '')) as dims
      from (select distinct x.class_id, x.enrollment_id from app.bckd_e_active(p_branches, array[p_day]) x) a
      join app.class c on c.id = a.class_id and c.status_code = 'DA_DUYET'
      join app.enrollment e on e.id = a.enrollment_id),
  per_class as (
    select d.dim, coalesce(s.dims ->> d.dim, '') as key, s.class_id, s.is_private, s.max_students, count(*) as n
      from seat s cross join unnest(array['branch', 'grade', 'subject', 'ctype', 'level', 'mode']) as d (dim)
     group by 1, 2, 3, 4, 5) -- allow-number: vị trí cột trong group by
  select p.dim, p.key, count(*), sum(p.n), count(*) filter (where not p.is_private), coalesce(sum(p.n) filter (where not p.is_private), 0),
         case when p.dim <> 'mode' and count(*) filter (where not p.is_private) > 0
              then round(sum(p.n) filter (where not p.is_private) / count(*) filter (where not p.is_private)::numeric, 1) end, -- allow-number: một chữ số lẻ
         case when p.dim <> 'mode'
              then app.bckd_pct(sum(p.n) filter (where not p.is_private and p.max_students > 0),
                                sum(p.max_students) filter (where not p.is_private and p.max_students > 0)) end,
         coalesce(sum(p.n) filter (where not p.is_private and p.max_students > 0), 0),
         coalesce(sum(p.max_students) filter (where not p.is_private and p.max_students > 0), 0)
    from per_class p
   group by p.dim, p.key;
$$;

-- Kết quả: khuôn chung; value = số lớp đang chạy; extra: group_classes, private_classes, students (lượt), avg_size, fill_pct (lớp nhóm),
--   by_dim {grade|subject|ctype|level|mode[|branch]: [{key, label, classes, students, avg_size, fill_pct}]}. Khối xếp theo danh mục,
--   chiều khác xếp nhiều lượt trước (như bản mẫu). Nhãn lấy từ danh mục chung (khối, môn, loại lớp, trình độ, hình thức) và tên cơ sở.
create or replace function app.bckd_e_scale(p_tier text, p_to date, p_branches uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with v as (select least(p_to, (now() at time zone 'Asia/Ho_Chi_Minh')::date) as d),
  r as materialized (select x.* from v cross join lateral app.bckd_e_scale_dims(p_branches, v.d) x),
  -- Tổng toàn phạm vi cộng từ chiều cơ sở (mỗi lớp thuộc đúng một cơ sở, nên không đếm trùng).
  tot as (select sum(r.classes) as classes, sum(r.group_classes) as gc, sum(r.students) as st, sum(r.group_students) as gs,
                 app.bckd_pct(sum(r.fill_num), sum(r.fill_den)) as fill from r where r.dim = 'branch'),
  lab as (
    select r.*, coalesce(case r.dim when 'branch' then b.name else ci.name end, nullif(r.key, ''), 'Chưa có') as label,
           case r.dim when 'branch' then b.sort_order else ci.sort_order end as ord
      from r
      left join app.branch b on r.dim = 'branch' and b.id::text = r.key
      left join app.catalog_item ci on r.dim <> 'branch' and ci.code = r.key
                                   and ci.catalog_code = case r.dim when 'grade' then 'GRADE' when 'subject' then 'SUBJECT'
                                                                    when 'ctype' then 'CLASS_TYPE' when 'level' then 'LEVEL'
                                                                    when 'mode' then 'STUDY_MODE' end
     where r.dim <> 'branch' or p_tier = 'T1'),
  dims as (
    select jsonb_object_agg(g.dim, g.rows) as j
      from (select l.dim, jsonb_agg(jsonb_build_object('key', l.key, 'label', l.label, 'classes', l.classes, 'students', l.students,
                                                       'avg_size', l.avg_size, 'fill_pct', l.fill_pct)
                                    order by case when l.dim = 'grade' then l.ord end nulls last, l.students desc, l.label) as rows
              from lab l group by l.dim) g)
  select app.bckd_e_pack(p_tier, coalesce(t.classes, 0), null, coalesce(t.classes, 0)::bigint, null, null, null, null, null,
           jsonb_build_object('as_of', (select v.d from v), 'group_classes', coalesce(t.gc, 0), 'private_classes', coalesce(t.classes - t.gc, 0),
                              'students', coalesce(t.st, 0),
                              'avg_size', case when t.gc > 0 then round(t.gs / t.gc::numeric, 1) end, -- allow-number: một chữ số lẻ
                              'fill_pct', t.fill,
                              'by_dim', coalesce((select dims.j from dims), '{}')))
    from tot t;
$$;

-- ---------------------------------------------------------------------------
-- (24) Phần E của báo cáo Khối Kinh doanh: hàm chung app.report_business (mig 917) gọi khi p_sections có TAI_TUC (9–12) hoặc LOP (13–16).
-- Không kiểm quyền: nhận mảng cơ sở đã lọc bởi app.bckd_scope. Không cấp cho ai.
-- Đầu vào: tầng (T1/T2), kỳ, kỳ so sánh, mảng cơ sở (T2: đúng một), cơ sở người xem chọn (chỉ để khớp lời gọi của mig 917; phạm vi
--   đã nằm trong p_branches), các phần cần (null = cả hai).
-- Kết quả: { "M09_PHIEU_DEN_LUOT": {...}, …, "M16_LAP_DAY": {...}, "QUY_MO_LOP": {...} } theo khuôn chung của mig 917.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_section_e(p_tier text, p_from date, p_to date, p_cmp_from date, p_cmp_to date,
                                              p_branches uuid[], p_branch uuid, p_sections text[] default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v jsonb := '{}';
begin
  if p_tier is null or p_tier not in ('T1', 'T2') then
    perform app.raise_error('HMT_BC_TANG_SAI', 'Tầng báo cáo phải là T1 hoặc T2.');
  end if;
  if p_tier = 'T2' and coalesce(cardinality(p_branches), 0) <> 1 then
    perform app.raise_error('HMT_BC_CAN_MOT_CO_SO', 'Chi tiết cơ sở cần đúng một cơ sở.');
  end if;
  if p_sections is null or 'TAI_TUC' = any (p_sections) then
    v := v || jsonb_build_object(
      'M09_PHIEU_DEN_LUOT', app.bckd_e_m09(p_tier, p_to, p_branches),
      'M10_TAI_TUC', app.bckd_e_m10(p_tier, p_from, p_to, p_cmp_from, p_cmp_to, p_branches),
      'M11_DS_MOI_PHIEU', app.bckd_e_m11(p_tier, p_from, p_to, p_cmp_from, p_cmp_to, p_branches),
      'M12_TIEM_NANG', app.bckd_e_m12(p_tier, p_to, p_branches));
  end if;
  if p_sections is null or 'LOP' = any (p_sections) then
    v := v || jsonb_build_object(
      'M13_DANG_HOC', app.bckd_e_m13(p_tier, p_from, p_to, p_cmp_from, p_cmp_to, p_branches),
      'M14_TI_LE_ROI', app.bckd_e_m14(p_tier, p_from, p_to, p_cmp_from, p_cmp_to, p_branches),
      'M15_CHUYEN_CAN', app.bckd_e_m15(p_tier, p_from, p_to, p_cmp_from, p_cmp_to, p_branches),
      'M16_LAP_DAY', app.bckd_e_m16(p_tier, p_to, p_branches),
      'QUY_MO_LOP', app.bckd_e_scale(p_tier, p_to, p_branches));
  end if;
  return v;
end;
$$;

-- ---------------------------------------------------------------------------
-- (25) Bảng lớp Tầng 2 (lớp đang chạy của một cơ sở), lớp yếu nhất lên đầu, phân trang ở DB.
-- Ai gọi: người có quyền xem Chi tiết cơ sở (kiểm bằng app.bckd_scope của mig 917; Q-88: thấy đủ số của cơ sở mình).
-- Cột: sĩ số và % lấp đầy (chỉ số 16, lớp riêng không có %), chuyên cần bc_attend_window_days ngày (15), % làm BTVN (report.homework_summary, R-GV-12),
--      tỉ lệ tái tục bc_potential_months tháng của lớp (10). «Yếu» = số chỉ tiêu chấm XAU (lấp đầy VANG tính là xấu), rồi chuyên cần thấp.
-- Kết quả: { total, rows: [...] }.
-- ---------------------------------------------------------------------------
create or replace function app.report_class_table(p_branch uuid, p_limit integer default 50, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branches uuid[] := app.bckd_scope('T2', p_branch);
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_win_from date := (now() at time zone 'Asia/Ho_Chi_Minh')::date - app.get_setting_int('bc_attend_window_days', p_branch)::integer;
  v_renew_from date := ((now() at time zone 'Asia/Ho_Chi_Minh')::date - make_interval(months => app.get_setting_int('bc_potential_months')::integer))::date;
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 100); -- allow-number: phân trang mặc định 50, tối đa 100 (luật Hiệu năng)
begin
  return (
    with cls as (
      select c.id, c.code, c.grade_code, c.class_type_code from app.class c
       where c.branch_id = any (v_branches) and c.status_code = 'DA_DUYET' and not c.is_demo),
    fill as (select * from app.bckd_e_fill(v_branches, v_today)),
    att as (select a.class_id, app.bckd_pct(sum(a.present), sum(a.marked)) as pct, sum(a.marked) as n
              from app.bckd_e_attend(v_branches, v_win_from, v_today) a group by a.class_id),
    hw as (select h.class_id, app.bckd_pct(sum(h.done_count), sum(h.required_count)) as pct
             from report.homework_summary h
            where h.branch_id = any (v_branches) and h.month_start >= date_trunc('month', v_win_from)::date group by h.class_id),
    rn as (select t.class_id, app.bckd_pct(count(*) filter (where t.outcome = 'CHOT'), count(*)) as pct, count(*) as n
             from app.bckd_e_tickets(v_branches) t
            where t.outcome in ('CHOT', 'MAT', 'QUA_HAN') and t.end_date between v_renew_from and v_today group by t.class_id),
    r as (
      select c.id, c.code, c.grade_code, c.class_type_code,
             coalesce(f.students, (select count(distinct a.student_id) from app.bckd_e_active(v_branches, array[v_today]) a where a.class_id = c.id)) as students,
             f.max_students, f.fill_pct, f.bucket, att.pct as attend_pct, hw.pct as homework_pct, rn.pct as renew_pct, rn.n as renew_n,
             app.bckd_rate_status(att.pct, null::integer, app.get_setting_int('bc_attend_good_pct', p_branch), app.get_setting_int('bc_attend_bad_pct', p_branch), true, p_branch) as attend_status,
             app.bckd_rate_status(rn.pct, rn.n::integer, app.get_setting_int('bc_renew_good_pct', p_branch), app.get_setting_int('bc_renew_bad_pct', p_branch), true, p_branch) as renew_status
        from cls c left join fill f on f.class_id = c.id left join att on att.class_id = c.id
        left join hw on hw.class_id = c.id left join rn on rn.class_id = c.id),
    s as (
      select r.*, (case when r.bucket = 'VANG' then 1 else 0 end + case when r.attend_status = 'XAU' then 1 else 0 end
                   + case when r.renew_status = 'XAU' then 1 else 0 end) as bad_count
        from r)
    select jsonb_build_object(
      'total', (select count(*) from s),
      'rows', coalesce((select jsonb_agg(to_jsonb(p) order by p.bad_count desc, p.attend_pct nulls last, p.code)
                          from (select * from s order by s.bad_count desc, s.attend_pct nulls last, s.code limit v_limit offset greatest(coalesce(p_offset, 0), 0)) p), '[]')));
end;
$$;

-- ---------------------------------------------------------------------------
-- (26) Quyền gọi: hàm con nội bộ không cấp cho ai; chỉ bảng lớp cấp cho người đăng nhập (hàm tự kiểm quyền).
-- ---------------------------------------------------------------------------
revoke all on function app.bckd_e_exits(uuid[]) from public, anon, authenticated;
revoke all on function app.bckd_e_active(uuid[], date[]) from public, anon, authenticated;
revoke all on function app.bckd_e_tickets(uuid[]) from public, anon, authenticated;
revoke all on function app.bckd_e_student_attend(uuid, uuid, date, date) from public, anon, authenticated;
revoke all on function app.bckd_e_due(uuid[], date) from public, anon, authenticated;
revoke all on function app.bckd_e_renew(uuid[], date, date) from public, anon, authenticated;
revoke all on function app.bckd_e_flow(uuid[], date, date) from public, anon, authenticated;
revoke all on function app.bckd_e_tenure_label(integer) from public, anon, authenticated;
revoke all on function app.bckd_e_attend(uuid[], date, date) from public, anon, authenticated;
revoke all on function app.bckd_e_fill(uuid[], date) from public, anon, authenticated;
revoke all on function app.bckd_e_potential(uuid[], date) from public, anon, authenticated;
revoke all on function app.bckd_e_rates_out(uuid[], date, date) from public, anon, authenticated;
revoke all on function app.bckd_e_m09(text, date, uuid[]) from public, anon, authenticated;
revoke all on function app.bckd_e_m10(text, date, date, date, date, uuid[]) from public, anon, authenticated;
revoke all on function app.bckd_e_m11(text, date, date, date, date, uuid[]) from public, anon, authenticated;
revoke all on function app.bckd_e_m12(text, date, uuid[]) from public, anon, authenticated;
revoke all on function app.bckd_e_m13(text, date, date, date, date, uuid[]) from public, anon, authenticated;
revoke all on function app.bckd_e_m14(text, date, date, date, date, uuid[]) from public, anon, authenticated;
revoke all on function app.bckd_e_m15(text, date, date, date, date, uuid[]) from public, anon, authenticated;
revoke all on function app.bckd_e_m16(text, date, uuid[]) from public, anon, authenticated;
revoke all on function app.bckd_e_scale_dims(uuid[], date) from public, anon, authenticated;
revoke all on function app.bckd_e_scale(text, date, uuid[]) from public, anon, authenticated;
revoke all on function app.bckd_section_e(text, date, date, date, date, uuid[], uuid, text[]) from public, anon, authenticated;
revoke all on function app.report_class_table(uuid, integer, integer) from public, anon;
grant execute on function app.report_class_table(uuid, integer, integer) to authenticated;
