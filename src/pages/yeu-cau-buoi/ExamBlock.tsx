// A25: khối «Buổi kiểm tra» dùng chung ở ba form yêu cầu buổi (khung 9189 BUOI07/08/09_bs_loai_kiem_tra): tích để sinh buổi Kiểm tra, rồi nhập phạm vi kiến thức, điểm tối đa,
// chỉ chấm điểm tổng (anh chốt 20/12, Q-58: bỏ cách nhập theo ba nhóm). Luật ở examFields.ts; máy chủ kiểm lại.
import { Checkbox, Field, TextAreaField, TextField } from '../../ui/Field';
import { Select } from '../../ui/Overlays';
import { useSessionTypeForms } from '../danh-muc/useCatalogData';
import { examChargeNote, type ExamError, type ExamInput } from './examFields';

export function ExamBlock({
  kind,
  enabled,
  onEnabled,
  value,
  onChange,
  errors,
}: {
  kind: 'CUNG_CO' | 'BO_TRO' | 'HOC_BU';
  enabled: boolean;
  onEnabled: (on: boolean) => void;
  value: ExamInput;
  onChange: (next: ExamInput) => void;
  errors: ExamError;
}) {
  const set = (patch: Partial<ExamInput>) => onChange({ ...value, ...patch });
  // Loại kiểm tra chọn được: các loại buổi đang dùng form điểm (tra ở Danh mục · Loại buổi, không viết cứng).
  const types = useSessionTypeForms();
  const typeOptions = (types.data ?? [])
    .filter((t) => t.form_code === 'DIEM' && t.is_active)
    .map((t) => ({ value: t.type_code, label: t.name }));
  return (
    <fieldset className="flex flex-col gap-2 rounded-lg border border-border p-3">
      <legend className="px-1 text-body font-semibold">Loại buổi</legend>
      <Checkbox
        label="Buổi kiểm tra"
        checked={enabled}
        onChange={(e) => onEnabled(e.target.checked)}
      />
      <p className="text-caption text-fg-muted">{examChargeNote(kind)}</p>
      {enabled && (
        <div className="flex flex-col gap-3">
          {typeOptions.length > 1 && (
            <Field label="Loại kiểm tra">
              {(field) => (
                <Select
                  id={field.id}
                  label="Loại kiểm tra"
                  value={value.typeCode}
                  onChange={(v) => set({ typeCode: v })}
                  options={typeOptions}
                />
              )}
            </Field>
          )}
          <TextAreaField
            label="Phạm vi kiến thức"
            placeholder="Nội dung được kiểm tra"
            value={value.scope}
            onChange={(e) => set({ scope: e.target.value })}
          />
          <TextField
            label="Điểm tối đa"
            inputMode="decimal"
            help="Mặc định 10"
            value={value.maxScore}
            error={errors.maxScore ?? null}
            onChange={(e) => set({ maxScore: e.target.value })}
          />
        </div>
      )}
    </fieldset>
  );
}
