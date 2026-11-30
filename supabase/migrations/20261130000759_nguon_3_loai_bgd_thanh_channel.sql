-- A-30-25 (anh Trường chốt 30/11): cấu trúc nguồn là Source > Channel > Medium > Campaign; Source chỉ còn Marketing, Telemarketing, Event.
-- Trên màn: tầng SOURCE_TYPE gọi là "Source", tầng SOURCE gọi là "Channel", tầng SOURCE_CHANNEL gọi là "Medium" (tên cột và mã trong DB giữ nguyên).
-- Làm gì:
--  (1) Chuyển mục "Ban Giám Đốc" của tầng SOURCE về dưới loại MARKETING (đổi cha, giữ mã, tên, thứ tự); không có tầng dưới.
--  (2) Lead và cơ hội cũ mang loại BAN_GIAM_DOC: đổi source_type_code sang MARKETING; source_code, channel_code giữ nguyên.
--  (3) Ngừng (không xoá) loại BAN_GIAM_DOC.
--  (4) Sửa tại chỗ app.import_one_opportunity (bản đang có trong DB): chữ "BGĐ" ở cột nguon_goc không còn suy ra loại Ban Giám Đốc.
-- Chạy lại được (idempotent). Không thêm bảng, cột, chỉ mục, quyền.

select set_config('hmt.migration', 'on', false);

do $$
declare
  v_marketing uuid;
  v_lead integer;
  v_opp integer;
begin
  select id into v_marketing from app.catalog_item where catalog_code = 'SOURCE_TYPE' and code = 'MARKETING';
  if v_marketing is null then
    raise exception 'A-30-25: không có loại nguồn MARKETING';
  end if;

  select count(*) into v_lead from app.lead where source_type_code = 'BAN_GIAM_DOC';
  select count(*) into v_opp from app.opportunity where source_type_code = 'BAN_GIAM_DOC';
  raise notice 'A-30-25: lead đổi loại sang MARKETING: %, cơ hội đổi loại: %', v_lead, v_opp;

  update app.catalog_item set parent_id = v_marketing where catalog_code = 'SOURCE' and code = 'BAN_GIAM_DOC';

  update app.lead set source_type_code = 'MARKETING' where source_type_code = 'BAN_GIAM_DOC' and source_code = 'BAN_GIAM_DOC';
  update app.opportunity set source_type_code = 'MARKETING' where source_type_code = 'BAN_GIAM_DOC' and source_code = 'BAN_GIAM_DOC';

  if exists (select from app.lead where source_type_code = 'BAN_GIAM_DOC')
     or exists (select from app.opportunity where source_type_code = 'BAN_GIAM_DOC') then
    raise exception 'A-30-25: còn lead hoặc cơ hội mang loại Ban Giám Đốc mà nguồn khác Ban Giám Đốc: dừng migration, cần xem tay.';
  end if;

  update app.catalog_item set is_active = false where catalog_code = 'SOURCE_TYPE' and code = 'BAN_GIAM_DOC';
end;
$$;

-- (4) SQL động có chủ đích (như migration 697): lấy định nghĩa ĐANG CÓ trong DB rồi chỉ thay một câu. KHÔNG chép lại thân hàm từ file cũ, vì
-- migration 616 đã vá tại chỗ (thêm «parent_code is null»); chép lại là mất bản vá. Thiếu câu cần thay thì migration dừng.
do $do$
declare
  v_old constant text := $old$v_type_code := case when app.fold_text(v_type_name) in ('bgd', 'ban giam doc') then 'BAN_GIAM_DOC' else 'MARKETING' end;$old$;
  v_new constant text := $new$v_type_code := 'MARKETING'; -- 30/11 (A-30-25): không còn loại Ban Giám Đốc, kể cả chữ "BGĐ"; Ban Giám Đốc là Channel của Marketing.$new$;
  v_def text := pg_get_functiondef('app.import_one_opportunity(jsonb)'::regprocedure);
begin
  if position(v_new in v_def) > 0 then
    return;
  end if;
  if position(v_old in v_def) = 0 then
    raise exception 'Migration 759: hàm import_one_opportunity không còn câu suy loại nguồn cần thay.';
  end if;
  execute replace(v_def, v_old, v_new);
end;
$do$;

select set_config('hmt.migration', '', false);
