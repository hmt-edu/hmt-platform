// Thẻ «Bài tập về nhà buổi trước» của màn Nhận xét từng em (anh Trường 08/12 23:44: chấm BTVN chuyển vào màn này, thay nút
// «Chấm BTVN buổi trước»). Trạng thái · Điểm 1–5 (chỉ khi trạng thái có điểm) · Nhận xét BTVN. Luật giữ nguyên: R-GV-10 (BTVN buổi N
// chấm ở buổi N+1), R-GV-11 (5 trạng thái; điểm chỉ cho Đã chấm và Làm chưa xong; vắng buổi giao bài = Không áp dụng đặt sẵn),
// R-GV-12 (Không làm không phải điểm 0), R-V2-35 (buổi trước không giao BTVN thì bỏ qua). Lưu cùng nút lưu của màn.
import type { UseQueryResult } from '@tanstack/react-query';
import { Button } from '../../ui/Button';
import { Alert, Spinner } from '../../ui/Feedback';
import { Field, TextAreaField } from '../../ui/Field';
import { Select } from '../../ui/Overlays';
import { errorOf } from '../../lib/db';
import { formatDate } from '../../lib/format';
import { ChoiceButton } from './ChoiceButton';
import { draftOf } from './reviewHomework';
import {
  HOMEWORK_STATUSES,
  isGradingEditable,
  needsScore,
  SCORES,
  withStatus,
  type Draft,
  type GradingSheet,
  type HomeworkStatus,
} from './homework';

export function HomeworkCard({
  query,
  studentId,
  drafts,
  setDrafts,
  onTextBlur,
}: {
  query: UseQueryResult<GradingSheet>;
  studentId: string;
  drafts: Record<string, Draft>;
  setDrafts: (next: Record<string, Draft>, typing?: boolean) => void;
  onTextBlur: () => void;
}) {
  const sheet = query.data;
  const body = (() => {
    if (query.isPending) return <Spinner />;
    if (query.isError || !sheet)
      return (
        <div className="flex flex-col items-start gap-2">
          <Alert tone="danger">{errorOf(query.error).message}</Alert>
          <Button size="sm" onClick={() => void query.refetch()}>
            Thử lại
          </Button>
        </div>
      );
    if (sheet.state === 'DAU_LOP')
      return <p className="text-body text-fg-muted">Buổi đầu của lớp: chưa có BTVN buổi trước.</p>;
    if (sheet.state === 'KHONG_GIAO')
      return <p className="text-body text-fg-muted">Buổi trước không giao BTVN</p>;
    const draft = draftOf(sheet, drafts, studentId);
    if (!draft)
      return (
        <p className="text-body text-fg-muted">Em không có trong danh sách chấm BTVN buổi này.</p>
      );
    const editable = isGradingEditable(sheet.session.status_code);
    const change = (next: Draft, typing = false) =>
      setDrafts({ ...drafts, [studentId]: next }, typing);
    return (
      <>
        {sheet.prev && (
          <p className="text-caption text-fg-muted">
            Giao ở Buổi {sheet.prev.session_no ?? ''} ({formatDate(sheet.prev.session_date)}):{' '}
            {sheet.prev.homework_text}
          </p>
        )}
        <Field label="Trạng thái">
          {(field) => (
            <Select
              id={field.id}
              label="Trạng thái BTVN"
              placeholder="Chọn trạng thái"
              disabled={!editable}
              value={draft.status ?? ''}
              onChange={(code) => change(withStatus(draft, code as HomeworkStatus))}
              options={HOMEWORK_STATUSES.map((s) => ({ value: s.code, label: s.label }))}
            />
          )}
        </Field>
        {needsScore(draft.status) && (
          <div role="group" aria-label="Điểm BTVN" className="flex flex-wrap items-center gap-1">
            <span className="mr-2 text-body font-medium">Điểm</span>
            {SCORES.map((score) => (
              <ChoiceButton
                key={score}
                size="touch"
                tone="strong"
                selected={draft.score === score}
                aria-label={`Điểm ${score}`}
                disabled={!editable}
                onClick={() => change({ ...draft, score })}
              >
                {score}
              </ChoiceButton>
            ))}
          </div>
        )}
        <TextAreaField
          label="Nhận xét BTVN"
          value={draft.note}
          disabled={!editable}
          onBlur={onTextBlur}
          onChange={(event) => change({ ...draft, note: event.target.value }, true)}
        />
      </>
    );
  })();
  return (
    <section
      aria-labelledby="gv07-homework"
      className="flex flex-col gap-2 rounded-lg border border-border bg-surface p-3"
    >
      <h2 id="gv07-homework" className="text-h4">
        Bài tập về nhà buổi trước
      </h2>
      {body}
    </section>
  );
}
