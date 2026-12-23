// Khối «Thông tin học sinh» của lead, cơ hội (TS-02, TS-08, canvas 9933; R-CRM-23; A-26-01): thẻ em, «+ Thêm em», sáu trường của em đang chọn, sửa, bỏ em.
// Em đầu: ô nhập của trang (lưu cùng bản ghi). Em từ số 2: ô nhập ở đây, bản nháp ở useEmEditing; đã gắn hồ sơ học sinh thì chỉ đọc («Sửa ở hồ sơ học sinh»).
// Thêm, Sửa em, Bỏ em mờ khi màn đang ở chế độ sửa (tránh lệch với bản nháp của màn).
// Luật do hàm DB kiểm; hộp chỉ hiện lỗi của chúng. Số em tối đa lấy từ tham số prospect_max_students.
import { useState, type ReactNode } from 'react';
import { errorOf, useDb, useIntSetting } from '../../lib/db';
import { formatDate } from '../../lib/format';
import { DetailField, type DetailMode } from '../../record/Detail';
import { IconButton } from '../../ui/Button';
import { cn } from '../../ui/cn';
import { ConfirmDialog, FormDialog } from '../../ui/Dialogs';
import { Field, TextField } from '../../ui/Field';
import { DateInput } from '../../ui/Inputs';
import { useToast } from '../../ui/toastContext';
import { dateToIso, isoToDate } from '../../pages/lead/leadRecord';
import {
  EMPTY_EM_DRAFT,
  addEmText,
  draftOfStudent,
  emLabel,
  emPayload,
  emptyListText,
  fullListText,
  validateEmDraft,
  type EmDraft,
  type ProspectStudent,
} from './prospectLogic';
import {
  addProspectStudent,
  removeProspectStudent,
  updateProspectStudent,
  useParentChildren,
  type Entity,
} from './useProspect';
import type { EmEditing } from './useEmEditing';
import { FromLink } from '../../layout/FromLink';

type Props = {
  entity: Entity;
  /** Id lead hoặc cơ hội; chưa có (đang tạo) thì không có thẻ em và nút «Thêm em». */
  recordId?: string | undefined;
  students: ProspectStudent[];
  /** Cơ hội: phụ huynh để chọn con có sẵn. */
  parent?: { id: string; code: string; name: string } | undefined;
  /** Từ L5 trở lên (cơ hội): bắt buộc năm sinh. */
  requireYear: boolean;
  canEdit: boolean;
  mode: DetailMode;
  ems: EmEditing;
  /** Sáu trường của em đầu, nối với bản nháp của trang. */
  firstFields: ReactNode;
  onChanged: () => void;
};

export function ProspectStudents({
  entity,
  recordId,
  students,
  parent,
  requireYear,
  canEdit,
  mode,
  ems,
  firstFields,
  onChanged,
}: Props) {
  const supabase = useDb();
  const toast = useToast();
  const max = useIntSetting('prospect_max_students');
  const [dialog, setDialog] = useState<
    | { kind: 'add' }
    | { kind: 'edit'; line: ProspectStudent }
    | { kind: 'remove'; line: ProspectStudent }
    | null
  >(null);
  const { selected } = ems;
  const pageEditing = mode !== 'view';
  const fullText = fullListText(students.length, max);
  const locked = !canEdit || pageEditing;

  return (
    <section aria-labelledby="prospect-students-title" className="flex min-w-0 flex-col">
      {/* Anh 22:42 (B2): nút gọn (biểu tượng + chú thích khi rê chuột) cùng hàng tiêu đề; tiêu đề cao bằng tiêu đề khối Phụ
          huynh bên trái (h-4 = dòng chữ caption 16px) để các cặp nhãn–giá trị hai khối thẳng hàng; câu ghi chú dời xuống dưới các trường. */}
      <div className="mb-1 flex h-4 items-center gap-1">
        <h3
          id="prospect-students-title"
          className="mr-auto text-caption font-semibold tracking-wide text-fg-muted uppercase"
        >
          Thông tin học sinh
        </h3>
        {recordId !== undefined && canEdit && selected !== null && !selected.student_id && (
          <IconButton
            icon="edit"
            label="Sửa học sinh"
            className="size-7 max-md:size-9"
            disabled={locked}
            onClick={() => setDialog({ kind: 'edit', line: selected })}
          />
        )}
        {recordId !== undefined && canEdit && selected !== null && (
          <IconButton
            icon="close"
            label="Bỏ học sinh"
            className="size-7 max-md:size-9"
            disabled={locked}
            onClick={() => setDialog({ kind: 'remove', line: selected })}
          />
        )}
        {recordId !== undefined && canEdit && (
          <IconButton
            icon="plus"
            label="Thêm học sinh"
            bordered
            className="size-7 max-md:size-9"
            disabled={fullText !== null || pageEditing}
            onClick={() => setDialog({ kind: 'add' })}
          />
        )}
      </div>
      <div className="flex flex-col gap-2">
        {recordId !== undefined && students.length > 0 && (
          <div className="flex flex-wrap items-center gap-2">
            {students.map((s) => (
              <button
                key={s.id}
                type="button"
                aria-pressed={selected?.id === s.id}
                onClick={() => ems.select(s.id)}
                className={`rounded-control border px-3 py-1 text-body ${
                  selected?.id === s.id
                    ? 'border-accent bg-accent-subtle font-semibold'
                    : 'border-border bg-surface'
                }`}
              >
                {emLabel(s)}
                {s.student_code && (
                  <span className="ml-2 text-caption text-fg-muted">{s.student_code}</span>
                )}
                {ems.dirtyIds.includes(s.id) && (
                  <span className="ml-2 text-caption text-fg-muted">chưa lưu</span>
                )}
              </button>
            ))}
          </div>
        )}
        <dl className="flex flex-col">
          {ems.isFirst || selected === null ? (
            firstFields
          ) : (
            <EmFields key={selected.id} line={selected} mode={mode} ems={ems} />
          )}
        </dl>
        {selected?.student_id && (
          <FromLink
            className="text-body font-medium text-link hover:underline"
            to={`/crm/hoc-sinh/${selected.student_id}`}
          >
            Sửa ở hồ sơ học sinh
          </FromLink>
        )}
        {recordId !== undefined && selected === null && !pageEditing && (
          <p className="text-caption text-fg-muted">{emptyListText(entity)}</p>
        )}
        {recordId !== undefined && pageEditing && canEdit && (
          <p className="text-caption text-fg-muted">
            Lưu hoặc Huỷ chỉnh sửa trước khi thêm, sửa, bỏ học sinh.
          </p>
        )}
        {fullText && <p className="text-caption text-fg-muted">{fullText}</p>}
      </div>
      {recordId !== undefined && (dialog?.kind === 'add' || dialog?.kind === 'edit') ? (
        <EmDialog
          key={dialog.kind === 'edit' ? dialog.line.id : 'add'}
          entity={entity}
          recordId={recordId}
          line={dialog.kind === 'edit' ? dialog.line : null}
          students={students}
          parent={parent}
          requireYear={requireYear}
          onClose={() => setDialog(null)}
          onSaved={(message) => {
            setDialog(null);
            toast({ title: message });
            onChanged();
          }}
          supabase={supabase}
        />
      ) : null}
      {dialog?.kind === 'remove' && (
        <RemoveDialog
          line={dialog.line}
          onClose={() => setDialog(null)}
          onDone={() => {
            setDialog(null);
            ems.select(null);
            toast({ title: 'Đã bỏ học sinh khỏi danh sách.' });
            onChanged();
          }}
        />
      )}
    </section>
  );
}

const FIELD_INPUT = 'w-full rounded-control border border-border px-3 py-2';

/** Sáu trường của một em từ số 2: xem, hoặc sửa khi trang đang sửa (em đã gắn hồ sơ luôn chỉ đọc). Trường trống vẫn hiện nhãn. */
function EmFields({
  line,
  mode,
  ems,
}: {
  line: ProspectStudent;
  mode: DetailMode;
  ems: EmEditing;
}) {
  const draft = ems.draftOf(line);
  const fieldMode: DetailMode = line.student_id ? 'view' : mode;
  const text = (
    key: 'fullName' | 'birthYear' | 'school' | 'selfRating' | 'goal',
    label: string,
  ) => (
    <input
      aria-label={label}
      value={draft[key]}
      inputMode={key === 'birthYear' ? 'numeric' : undefined}
      onChange={(e) => ems.change(line, { [key]: e.target.value })}
      className={FIELD_INPUT}
    />
  );
  return (
    <>
      <DetailField
        label="Tên học sinh"
        mode={fieldMode}
        value={line.full_name ?? ''}
        editor={text('fullName', 'Tên học sinh')}
      />
      <DetailField
        label="Ngày sinh"
        mode={fieldMode}
        value={line.birth_date ? formatDate(`${line.birth_date}T00:00:00+07:00`) : ''}
        editor={
          <DateInput
            label="Ngày sinh"
            compact
            value={isoToDate(draft.birthDate)}
            onChange={(d) => ems.change(line, { birthDate: dateToIso(d) })}
          />
        }
      />
      <DetailField
        label="Năm sinh"
        mode={fieldMode}
        value={line.birth_year === null ? '' : String(line.birth_year)}
        editor={text('birthYear', 'Năm sinh')}
      />
      <DetailField
        label="Trường học"
        mode={fieldMode}
        value={line.school ?? ''}
        editor={text('school', 'Trường học')}
      />
      <DetailField
        label="Học lực tự đánh giá"
        mode={fieldMode}
        value={line.self_rating ?? ''}
        editor={text('selfRating', 'Học lực tự đánh giá')}
      />
      <DetailField
        label="Mục tiêu"
        mode={fieldMode}
        value={line.goal ?? ''}
        editor={text('goal', 'Mục tiêu')}
      />
    </>
  );
}

function EmDialog({
  entity,
  recordId,
  line,
  students,
  parent,
  requireYear,
  onClose,
  onSaved,
  supabase,
}: {
  entity: Entity;
  recordId: string;
  line: ProspectStudent | null;
  students: ProspectStudent[];
  parent: Props['parent'];
  requireYear: boolean;
  onClose: () => void;
  onSaved: (message: string) => void;
  supabase: ReturnType<typeof useDb>;
}) {
  const [mode, setMode] = useState<'new' | 'existing'>('new');
  const [draft, setDraft] = useState<EmDraft>(line ? draftOfStudent(line) : EMPTY_EM_DRAFT);
  const [childId, setChildId] = useState('');
  const [tried, setTried] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const canPickExisting = entity === 'OPPORTUNITY' && line === null && parent !== undefined;
  const children = useParentChildren(parent?.id ?? null, canPickExisting && mode === 'existing');
  const taken = new Set(students.map((s) => s.student_id).filter(Boolean));
  const available = (children.data ?? []).filter((c) => !taken.has(c.id));
  const errors = validateEmDraft(draft, requireYear, new Date().getFullYear());
  const set = (patch: Partial<EmDraft>) => setDraft((d) => ({ ...d, ...patch }));
  const picking = mode === 'existing';
  const canSubmit = picking ? childId !== '' : true;

  const submit = async () => {
    if (!picking) {
      setTried(true);
      if (errors.fullName || errors.birthYear) return;
    }
    setBusy(true);
    setError(null);
    try {
      if (line) await updateProspectStudent(supabase, line.id, emPayload(draft));
      else
        await addProspectStudent(
          supabase,
          entity,
          recordId,
          picking ? { student_id: childId } : emPayload(draft),
        );
      onSaved(line ? 'Đã lưu học sinh.' : 'Đã thêm học sinh.');
    } catch (e) {
      setError(errorOf(e).message);
    } finally {
      setBusy(false);
    }
  };

  return (
    <FormDialog
      open
      onOpenChange={(open) => !open && onClose()}
      title={line ? 'Sửa học sinh' : 'Thêm học sinh'}
      confirmLabel={line ? 'Lưu' : 'Thêm học sinh'}
      canSubmit={canSubmit}
      busy={busy}
      error={error}
      onSubmit={() => void submit()}
    >
      <div className="flex flex-col gap-3">
        {!line && <p className="text-caption text-fg-muted">{addEmText.note(entity)}</p>}
        {canPickExisting && (
          <fieldset className="flex gap-4">
            <legend className="sr-only">Cách thêm học sinh</legend>
            <label className="flex items-center gap-2 text-body">
              <input
                type="radio"
                name="em-mode"
                checked={mode === 'new'}
                onChange={() => setMode('new')}
              />
              Học sinh mới
            </label>
            <label className="flex items-center gap-2 text-body">
              <input
                type="radio"
                name="em-mode"
                checked={mode === 'existing'}
                onChange={() => setMode('existing')}
              />
              Chọn con có sẵn
            </label>
          </fieldset>
        )}
        {picking && parent ? (
          <fieldset className="flex flex-col gap-2">
            <legend className="text-caption text-fg-muted">
              {addEmText.existingNote(parent.name, parent.code)}
            </legend>
            {children.isPending && <p className="text-body text-fg-muted">Đang tải…</p>}
            {children.isError && (
              <p className="text-body text-danger">{errorOf(children.error).message}</p>
            )}
            {children.isSuccess && available.length === 0 && (
              <p className="text-body text-fg-muted">Không còn con nào của phụ huynh để chọn.</p>
            )}
            {available.map((c) => (
              <label key={c.id} className="flex items-center gap-2 text-body">
                <input
                  type="radio"
                  name="em-child"
                  checked={childId === c.id}
                  onChange={() => setChildId(c.id)}
                />
                {c.full_name}
                <span className="text-caption text-fg-muted">{c.code}</span>
              </label>
            ))}
          </fieldset>
        ) : (
          <>
            {/* Soi UX TS dòng 26: đã bấm Thêm một lần thì giữ chỗ cho dòng lỗi, sửa xong hộp không co lại làm nút dời chỗ. */}
            <div className={cn(tried && 'min-h-24')}>
              <TextField
                label="Họ tên học sinh"
                required
                value={draft.fullName}
                error={tried ? errors.fullName : undefined}
                onChange={(e) => set({ fullName: e.target.value })}
              />
            </div>
            <div className={cn('grid grid-cols-2 gap-3', tried && 'min-h-24')}>
              <DateInput
                label="Ngày sinh"
                value={isoToDate(draft.birthDate)}
                onChange={(d) => set({ birthDate: dateToIso(d) })}
              />
              <TextField
                label="Năm sinh"
                inputMode="numeric"
                value={draft.birthYear}
                help={requireYear ? 'Cần trước khi hẹn test.' : undefined}
                error={tried ? errors.birthYear : undefined}
                onChange={(e) => set({ birthYear: e.target.value })}
              />
            </div>
            <TextField
              label="Trường học"
              value={draft.school}
              onChange={(e) => set({ school: e.target.value })}
            />
            <Field label="Học lực tự đánh giá">
              {(f) => (
                <input
                  {...f}
                  value={draft.selfRating}
                  placeholder="Ví dụ: Khá, yếu phần Hình"
                  onChange={(e) => set({ selfRating: e.target.value })}
                  className="w-full rounded-control border border-border px-3 py-2"
                />
              )}
            </Field>
            <TextField
              label="Mục tiêu"
              value={draft.goal}
              onChange={(e) => set({ goal: e.target.value })}
            />
          </>
        )}
      </div>
    </FormDialog>
  );
}

function RemoveDialog({
  line,
  onClose,
  onDone,
}: {
  line: ProspectStudent;
  onClose: () => void;
  onDone: () => void;
}) {
  const supabase = useDb();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  return (
    <ConfirmDialog
      open
      onOpenChange={(open) => !open && onClose()}
      title={`Bỏ học sinh ${emLabel(line)}?`}
      description="Học sinh bị bỏ khỏi danh sách. Hồ sơ học sinh (nếu có) không bị xoá. Học sinh đã có phiếu kiểm tra, báo giá hoặc đơn thì không bỏ được."
      confirmLabel="Bỏ học sinh"
      tone="danger"
      busy={busy}
      error={error}
      onConfirm={() => {
        setBusy(true);
        setError(null);
        removeProspectStudent(supabase, line.id)
          .then(onDone)
          .catch((e: unknown) => setError(errorOf(e).message))
          .finally(() => setBusy(false));
      }}
    />
  );
}
