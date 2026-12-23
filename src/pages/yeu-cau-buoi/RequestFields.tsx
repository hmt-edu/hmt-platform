// Ô dùng chung của ba biểu mẫu tạo yêu cầu buổi (Soi UX 2, khung SOI2_YC02_form; Soi UX Đào tạo dòng 83, 100, 121, 125):
// - ClassCombobox: MỘT ô chọn lớp có tìm (tìm ở máy chủ, lớp đã duyệt), thay cặp «Tìm lớp» + «Chọn lớp».
// - RequestDateField: ô ngày dd/mm/yyyy của gói, dưới ô ghi ngày có thứ («T7 26/12/2026», HMT-11).
// - RequestSelect: ô chọn có nhãn nhìn thấy (Giáo viên, Phòng) và dấu * khi bắt buộc.
import { useState } from 'react';
import { errorOf } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import { fromIsoDate, toIsoDate } from '../../lib/dateText';
import { formatDateWeekday } from '../../lib/format';
import { Field } from '../../ui/Field';
import { Combobox, DateInput, type ComboOption } from '../../ui/Inputs';
import { OptionalSelect } from '../../ui/OptionalSelect';
import type { ClassRow } from '../lop/classTypes';
import { classLabel, useApprovedClasses } from './useApprovedClasses';

/** Một ô chọn lớp có tìm. Lớp đã chọn được giữ lại trong danh sách để nhãn không mất khi gõ tìm lớp khác. */
export function ClassCombobox({
  value,
  onChange,
  initialSearch = '',
  error,
}: {
  value: string;
  onChange: (classId: string, row: ClassRow | undefined) => void;
  initialSearch?: string | undefined;
  error?: string | null | undefined;
}) {
  const [search, setSearch] = useState(initialSearch);
  const [picked, setPicked] = useState<ClassRow | undefined>(undefined);
  // Trễ gõ như các ô tìm khác (Tester 19:18): không gọi máy chủ theo từng phím.
  const debouncedSearch = useDebounced(search);
  const classes = useApprovedClasses(debouncedSearch);
  const rows = classes.data?.rows ?? [];
  const all = picked && !rows.some((c) => c.id === picked.id) ? [picked, ...rows] : rows;
  const options: ComboOption[] = all.map((c) => ({
    value: c.id,
    label: classLabel(c),
    hint: c.branch_code,
  }));
  return (
    <Combobox
      label="Lớp"
      required
      placeholder="Chọn lớp"
      options={options}
      value={value === '' ? [] : [value]}
      onChange={(v) => {
        const id = v[0] ?? '';
        const row = all.find((c) => c.id === id);
        setPicked(row);
        onChange(id, row);
      }}
      onSearch={setSearch}
      loading={classes.isFetching}
      error={error ?? (classes.isError ? errorOf(classes.error).message : null)}
    />
  );
}

/** Ô ngày yyyy-mm-dd; dưới ô ghi ngày có thứ. */
export function RequestDateField({
  label,
  value,
  onChange,
  error,
}: {
  label: string;
  value: string;
  onChange: (iso: string) => void;
  error?: string | undefined;
}) {
  return (
    <DateInput
      label={label}
      required
      value={value === '' ? null : fromIsoDate(value)}
      onChange={(d) => onChange(d ? toIsoDate(d) : '')}
      error={error}
      help={value === '' ? undefined : formatDateWeekday(value)}
    />
  );
}

/** Ô chọn có nhãn nhìn thấy (Field), bỏ chọn được. */
export function RequestSelect({
  label,
  value,
  onChange,
  options,
  placeholder,
  required,
  error,
  disabled,
}: {
  label: string;
  value: string;
  onChange: (value: string) => void;
  options: { value: string; label: string }[];
  placeholder: string;
  required?: boolean | undefined;
  error?: string | undefined;
  disabled?: boolean | undefined;
}) {
  return (
    <Field label={label} required={required} error={error}>
      {(f) => (
        <OptionalSelect
          label={label}
          value={value}
          onChange={onChange}
          options={options}
          placeholder={placeholder}
          {...(disabled !== undefined ? { disabled } : {})}
          {...(error !== undefined ? { invalid: true } : {})}
          {...f}
        />
      )}
    </Field>
  );
}
