-- 12.1 (thư Chat 10:52 21/12, mức CAO, mig 910): LỊCH SỬ GIAI ĐOẠN CƠ HỘI, nền cho Báo cáo Tuyển sinh. Chỉ dữ liệu, chưa giao diện.
-- Làm gì:
--  (1) Bảng app.opportunity_stage_history: mỗi lần cơ hội đổi giai đoạn (stage_code) hoặc nhóm con (substage_code) một dòng, và một dòng «tạo» khi
--      cơ hội được tạo (changed_at = created_at; cơ hội nạp lấy ngày gốc vì mig 909 đặt created_at ngay lúc chèn). Chỉ thêm: không sửa, không xoá.
--  (2) Trigger trên app.opportunity ghi lịch sử trong cùng giao dịch.
--  (3) Hàm app.backfill_opportunity_stage_history(): đổ lại từ app.audit_log cho cơ hội CHƯA có dòng lịch sử nào; chạy lại không nhân đôi.
--  (4) View report.opportunity_reached: mỗi cơ hội đã TỪNG đạt L4, L5, L6, L7, L8 chưa và ngày đạt lần đầu.
-- Luật đường chuẩn (thư Chat 10:52): L1 → L4 → L5 → L6 → L7 → L8; L2, L3 là nhánh rơi. «Đã đạt Lk» = từng ở Lk hoặc một giai đoạn sau Lk trên
--  đường chuẩn (vào thẳng L5 cũng tính đã qua L4). Rơi về L2, L3 sau đó KHÔNG làm mất mốc đã đạt.
-- Quyền (RLS): đọc được dòng lịch sử khi đọc được cơ hội đó (đi qua chính sách opportunity_read, nên cơ hội chuyển cơ sở thì lịch sử theo cơ sở mới).
--  Ghi chỉ qua trigger và hàm đổ lại (security definer), không cấp ghi cho ai.
-- Bảng nhật ký nên KHÔNG gắn khung chung (app.apply_standard): không có updated_*, không ghi audit_log (tránh ghi đôi), không legacy_ref.

-- ---------------------------------------------------------------------------
-- (1) Bảng lịch sử
-- ---------------------------------------------------------------------------
create table app.opportunity_stage_history (
  id bigint generated always as identity primary key,
  -- on delete cascade: ứng dụng không bao giờ xoá cơ hội (tg_block_delete); chỉ công cụ dọn dữ liệu cơ sở trên staging (mig 853) xoá, khi đó lịch sử
  -- đi theo cơ hội, kể cả dòng ghi theo cơ sở cũ của cơ hội đã chuyển cơ sở.
  opportunity_id uuid not null references app.opportunity (id) on delete cascade,
  -- Cơ sở của cơ hội LÚC đổi (để báo cáo theo cơ sở tại thời điểm); quyền đọc đi theo cơ hội hiện tại.
  branch_id uuid not null references app.branch (id),
  from_stage text,
  to_stage text not null,
  from_substage text,
  to_substage text,
  changed_at timestamptz not null,
  changed_by uuid,
  -- Nguồn dòng: TAO (cơ hội mới), DOI (đổi giai đoạn/nhóm con), DO_LAI (đổ lại từ nhật ký thao tác).
  source text not null check (source in ('TAO', 'DOI', 'DO_LAI')),
  -- Dòng đổ lại từ audit_log trỏ về đúng dòng nhật ký (truy vết; mỗi dòng nhật ký đổ một lần).
  audit_log_id bigint unique
);
comment on table app.opportunity_stage_history is
  'Lịch sử giai đoạn cơ hội (mig 910): dòng tạo + mỗi lần đổi stage/substage. Chỉ thêm. Nền cho Báo cáo Tuyển sinh (report.opportunity_reached).';

-- Chỉ mục:
-- Khoá ngoại và tra lịch sử của một cơ hội theo thời gian (view report.opportunity_reached, kiểm «đã có lịch sử chưa» khi đổ lại).
create index opportunity_stage_history_opp_idx on app.opportunity_stage_history (opportunity_id, changed_at);
-- Báo cáo Tuyển sinh lọc theo cơ sở và khoảng thời gian đổi giai đoạn; kiêm chỉ mục khoá ngoại branch_id.
create index opportunity_stage_history_branch_time_idx on app.opportunity_stage_history (branch_id, changed_at);

-- Luật: lịch sử chỉ thêm, không sửa, không xoá, không truncate (kể cả qua API).
create or replace function app.tg_opportunity_stage_history_immutable()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  perform app.raise_error('HMT_LICH_SU_KHONG_SUA', 'Lịch sử giai đoạn cơ hội chỉ được thêm, không sửa hay xoá.');
  return null;
end;
$$;
create trigger opportunity_stage_history_no_change before update or delete on app.opportunity_stage_history
  for each row execute function app.tg_opportunity_stage_history_immutable();
create trigger opportunity_stage_history_no_truncate before truncate on app.opportunity_stage_history
  for each statement execute function app.tg_opportunity_stage_history_immutable();

-- RLS: đọc khi đọc được cơ hội (chính sách opportunity_read áp theo người đọc trong câu exists).
alter table app.opportunity_stage_history enable row level security;
revoke all on app.opportunity_stage_history from public, anon, authenticated;
create policy opportunity_stage_history_read on app.opportunity_stage_history for select to authenticated
  using (exists (select from app.opportunity o where o.id = opportunity_id));
grant select on app.opportunity_stage_history to authenticated;

-- Công cụ dọn dữ liệu một cơ sở (staging, mig 852, 853): bảng có branch_id phải được phân loại. Lịch sử là dữ liệu nghiệp vụ của cơ sở → XOA, pha 1.
insert into app.purge_scope (table_name, action, phase) values ('app.opportunity_stage_history'::regclass, 'XOA', 1);

-- ---------------------------------------------------------------------------
-- (3) Đổ lại từ app.audit_log. Ai gọi: chỉ migration này (và bài kiểm thử); không cấp cho ai.
-- Đầu vào: không. Kết quả: số dòng lịch sử đã thêm.
-- Luật: chỉ cơ hội CHƯA có dòng lịch sử nào (chạy lại không nhân đôi).
-- Luật: giai đoạn lúc tạo = giá trị CŨ của lần đổi stage đầu tiên trong nhật ký; không có lần đổi nào thì là giai đoạn hiện tại (nhóm con cũng vậy).
-- Luật: cơ sở của từng dòng = cơ sở của cơ hội lúc đó, dựng lại từ các lần đổi branch_id trong nhật ký (cơ sở lúc tạo = giá trị cũ của lần đổi đầu tiên).
-- Luật: dòng tạo lấy created_at, created_by của cơ hội; mỗi dòng nhật ký có đổi stage_code hoặc substage_code thành một dòng, giữ thời điểm và người làm.
-- Luật cơ hội nạp: hàm nạp tạo ở L1 rồi nâng lên giai đoạn trong file NGAY trong giao dịch nạp (nhật ký ghi at = imported_at); lần đổi đó tính tại ngày gốc
--  (created_at), không tính ngày nạp, để mốc «đã đạt» của dữ liệu cũ không dồn về ngày nạp.
-- ---------------------------------------------------------------------------
create or replace function app.backfill_opportunity_stage_history()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_table smallint;
  v_opp record;
  v_ev record;
  v_stage text;
  v_sub text;
  v_new_stage text;
  v_new_sub text;
  v_branch uuid;
  v_count integer := 0;
begin
  select id into v_table from app.audited_table where table_name = 'app.opportunity';

  for v_opp in
    select o.id, o.branch_id, o.stage_code, o.substage_code, o.created_at, o.created_by, o.imported_at
      from app.opportunity o
     where not exists (select from app.opportunity_stage_history h where h.opportunity_id = o.id)
  loop
    -- Giai đoạn, nhóm con lúc tạo: giá trị cũ của lần đổi đầu tiên; không đổi lần nào thì giá trị hiện tại.
    select coalesce((select a.changes -> 'stage_code' ->> 0 from app.audit_log a
                      where a.table_id = v_table and a.record_id = v_opp.id and a.action = 'U' and a.changes ? 'stage_code'
                      order by a.at, a.id limit 1), v_opp.stage_code),
           case when exists (select from app.audit_log a
                              where a.table_id = v_table and a.record_id = v_opp.id and a.action = 'U' and a.changes ? 'substage_code')
                then (select a.changes -> 'substage_code' ->> 0 from app.audit_log a
                       where a.table_id = v_table and a.record_id = v_opp.id and a.action = 'U' and a.changes ? 'substage_code'
                       order by a.at, a.id limit 1)
                else v_opp.substage_code end
      into v_stage, v_sub;
    v_branch := coalesce((select (a.changes -> 'branch_id' ->> 0)::uuid from app.audit_log a
                           where a.table_id = v_table and a.record_id = v_opp.id and a.action = 'U' and a.changes ? 'branch_id'
                           order by a.at, a.id limit 1), v_opp.branch_id);

    insert into app.opportunity_stage_history
      (opportunity_id, branch_id, from_stage, to_stage, from_substage, to_substage, changed_at, changed_by, source)
    values (v_opp.id, v_branch, null, v_stage, null, v_sub, v_opp.created_at, v_opp.created_by, 'DO_LAI');
    v_count := v_count + 1;

    -- Mỗi lần đổi stage/substage trong nhật ký, theo thứ tự thời gian; cột không đổi ở dòng đó giữ giá trị đang có.
    -- Lần đổi cơ sở chỉ cập nhật cơ sở đang có, không thành dòng lịch sử.
    for v_ev in
      select a.id, a.at, a.actor, a.changes from app.audit_log a
       where a.table_id = v_table and a.record_id = v_opp.id and a.action = 'U'
         and (a.changes ? 'stage_code' or a.changes ? 'substage_code' or a.changes ? 'branch_id')
       order by a.at, a.id
    loop
      if v_ev.changes ? 'branch_id' then
        v_branch := (v_ev.changes -> 'branch_id' ->> 1)::uuid;
      end if;
      continue when not (v_ev.changes ? 'stage_code' or v_ev.changes ? 'substage_code');
      v_new_stage := case when v_ev.changes ? 'stage_code' then v_ev.changes -> 'stage_code' ->> 1 else v_stage end;
      v_new_sub := case when v_ev.changes ? 'substage_code' then v_ev.changes -> 'substage_code' ->> 1 else v_sub end;
      insert into app.opportunity_stage_history
        (opportunity_id, branch_id, from_stage, to_stage, from_substage, to_substage, changed_at, changed_by, source, audit_log_id)
      values (v_opp.id, v_branch, v_stage, v_new_stage, v_sub, v_new_sub,
              case when v_ev.at = v_opp.imported_at then v_opp.created_at else v_ev.at end, v_ev.actor, 'DO_LAI', v_ev.id);
      v_count := v_count + 1;
      v_stage := v_new_stage;
      v_sub := v_new_sub;
    end loop;
  end loop;

  return v_count;
end;
$$;
revoke all on function app.backfill_opportunity_stage_history() from public, anon, authenticated;

do $$
declare
  v_rows integer;
begin
  v_rows := app.backfill_opportunity_stage_history();
  raise notice 'Mig 910: đổ lại % dòng lịch sử giai đoạn cơ hội', v_rows;
end;
$$;

-- ---------------------------------------------------------------------------
-- (2) Trigger ghi lịch sử. Chạy trong cùng giao dịch với thao tác trên cơ hội (tạo, đổi giai đoạn, hệ thống tự chuyển L6, L8…).
-- Luật: tạo cơ hội → một dòng TAO (changed_at = created_at). Đổi stage_code hoặc substage_code → một dòng DOI. Đổi cột khác → không ghi.
-- Luật cơ hội nạp: đổi trong chính giao dịch nạp (imported_at = now()) thì changed_at = created_at (ngày gốc), như khi đổ lại.
-- ---------------------------------------------------------------------------
create or replace function app.tg_opportunity_stage_history()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if TG_OP = 'INSERT' then
    insert into app.opportunity_stage_history
      (opportunity_id, branch_id, from_stage, to_stage, from_substage, to_substage, changed_at, changed_by, source)
    values (new.id, new.branch_id, null, new.stage_code, null, new.substage_code, new.created_at, app.current_actor(), 'TAO');
    return null;
  end if;

  if new.stage_code is distinct from old.stage_code or new.substage_code is distinct from old.substage_code then
    insert into app.opportunity_stage_history
      (opportunity_id, branch_id, from_stage, to_stage, from_substage, to_substage, changed_at, changed_by, source)
    values (new.id, new.branch_id, old.stage_code, new.stage_code, old.substage_code, new.substage_code,
            case when new.imported_at = now() then new.created_at else now() end, app.current_actor(), 'DOI');
  end if;
  return null;
end;
$$;
revoke all on function app.tg_opportunity_stage_history() from public, anon, authenticated;
create trigger opportunity_stage_history after insert or update of stage_code, substage_code on app.opportunity
  for each row execute function app.tg_opportunity_stage_history();

-- ---------------------------------------------------------------------------
-- (4) View report.opportunity_reached: mỗi cơ hội một dòng. security_invoker: người đọc chỉ thấy cơ hội mình xem được.
-- Cột: max_stage (giai đoạn cao nhất từng đạt trên đường chuẩn; chỉ từng ở L1/L2/L3 thì là giai đoạn lúc tạo), reached_l4_at … reached_l8_at
-- (lần đầu đạt; trống = chưa từng đạt). Thứ hạng đường chuẩn L4 < L5 < L6 < L7 < L8; L1, L2, L3 không có hạng.
-- ---------------------------------------------------------------------------
create or replace view report.opportunity_reached with (security_invoker = true) as
with ranked as (
  select h.opportunity_id, h.changed_at,
         case h.to_stage when 'L4' then 4 when 'L5' then 5 when 'L6' then 6 when 'L7' then 7 when 'L8' then 8 end as lvl -- allow-number: hạng đường chuẩn L4–L8, luật lõi
    from app.opportunity_stage_history h
)
select o.id as opportunity_id,
       o.branch_id,
       o.owner_id,
       o.source_type_code,
       o.source_code,
       o.created_at,
       o.stage_code as current_stage,
       coalesce('L' || max(r.lvl), (select h.to_stage from app.opportunity_stage_history h
                                      where h.opportunity_id = o.id order by h.changed_at, h.id limit 1)) as max_stage,
       min(r.changed_at) filter (where r.lvl >= 4) as reached_l4_at, -- allow-number: hạng đường chuẩn
       min(r.changed_at) filter (where r.lvl >= 5) as reached_l5_at, -- allow-number: hạng đường chuẩn
       min(r.changed_at) filter (where r.lvl >= 6) as reached_l6_at, -- allow-number: hạng đường chuẩn
       min(r.changed_at) filter (where r.lvl >= 7) as reached_l7_at, -- allow-number: hạng đường chuẩn
       min(r.changed_at) filter (where r.lvl >= 8) as reached_l8_at  -- allow-number: hạng đường chuẩn
  from app.opportunity o
  left join ranked r on r.opportunity_id = o.id
 where o.record_status = 'DANG_DUNG'
 group by o.id;
comment on view report.opportunity_reached is
  'Mỗi cơ hội đã TỪNG đạt L4–L8 chưa và ngày đạt lần đầu (đường chuẩn L1→L4→L5→L6→L7→L8; L2, L3 nhánh rơi). Mig 910.';
grant select on report.opportunity_reached to authenticated;
