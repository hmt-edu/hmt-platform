-- Mig 976 (Chat 20:02 22/12, Soi UX TS-L10 dòng 29): tham số dung lượng tối đa của file nhập lead (CSV hoặc .xlsx).
-- Lý do: Nhập lead nay nhận thẳng .xlsx đọc ngay trong trình duyệt; giới hạn số dòng (lead_import_max_rows) chỉ biết sau khi đã đọc
-- cả file, nên cần chặn theo dung lượng TRƯỚC khi đọc. Giao diện đọc qua app.get_setting (useIntSetting); không viết số trong code.
-- Khai báo tham số chỉ được ghi khi bật cờ migration (trigger setting_def_rules, mig 005).
select set_config('hmt.migration', 'on', false);
insert into app.setting_def
  (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('lead_import_max_mb', 'Dung lượng tối đa của file nhập lead', 'INT', 'MB', 1, 20, '5', false, 'BAN_HANG', null,
   'File CSV hoặc Excel (.xlsx) lớn hơn mức này bị chặn ngay khi chọn, trước khi đọc (giới hạn số dòng xem lead_import_max_rows).')
on conflict (key) do nothing;
select set_config('hmt.migration', '', false);
