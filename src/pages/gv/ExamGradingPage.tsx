import { useState, type ReactNode } from 'react';
import { GvStepFooter } from './GvStepFooter';
import { EmptySessionNotice } from './EmptySessionNotice';
import { useEmptySessionNotice } from './useEmptySessionNotice';
import { TEXT_SAVE_DELAY_MS, useAutoSave } from './useAutoSave';
import { Navigate, useParams } from 'react-router';
import { Button, ButtonLink } from '../../ui/Button';
import { SessionHeader } from './SessionHeader';
import { SessionStepBar } from './SessionStepBar';
import { Tag } from '../../ui/Data';
import { Icon, type IconName } from '../../ui/icons';
import { UnsavedGuard } from '../../ui/Dialogs';
import { cn } from '../../ui/cn';
import { INPUT_CLASS } from '../../ui/Field';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';
import { errorOf, FORBIDDEN_CODE } from '../../lib/db';
import {
  anyDirty,
  buildExamSave,
  entryOf,
  GROUPS,
  gradedProgress,
  initialDraft,
  isExamEditable,
  isPresent,
  statusOf,
  type ExamConfig,
  type ExamDraft,
  type ExamDrafts,
  type ExamSheet,
  type ExamStudent,
} from './exam';
import type { MenuItem } from '../../ui/Overlays';
import { ClassReportExport } from './ClassReportExport';
import { buildExamCard } from './exportCard';
import { ExportPanel } from './ExportPanel';
import { ReviewSessionActions } from './ReviewSessionActions';
import { useExportedStudents } from './useExported';
import { useExamSheet, useSaveExam } from './useExam';
import { useSessionOverview } from './useSessionContent';

/**
 * GV-07K · Chấm kiểm tra (buổi Kiểm tra). Điểm tổng hoặc 3 nhóm Nhớ, Hiểu, Vận dụng theo cấu hình do vận hành đặt; tổng tự cộng.
 * Ô trống là chưa chấm, khác điểm 0. Em vắng không nhập điểm, không tự nhận 0. Tự lưu (Chat 09/12 00:45): lưu khi rời ô hoặc ngừng gõ;
 * còn ô nhập sai thì chưa gửi, báo ngay ô đó (R-V2-20, R-GV-04).
 */
export function ExamGradingPage() {
  const { sessionId } = useParams();
  const query = useExamSheet(sessionId);

  if (query.isPending) {
    return (
      <div className="flex min-h-40 items-center justify-center p-4">
        <Spinner />
      </div>
    );
  }
  if (query.isError) {
    const error = errorOf(query.error);
    const forbidden = error.code === FORBIDDEN_CODE;
    return (
      <StateView
        kind={forbidden ? 'forbidden' : 'error'}
        title={forbidden ? 'Bạn không xem được buổi này' : 'Không mở được màn chấm kiểm tra'}
        actions={
          forbidden ? (
            <ButtonLink to="/gv" variant="primary">
              Về Trang chủ
            </ButtonLink>
          ) : (
            <Button variant="primary" onClick={() => void query.refetch()}>
              Thử lại
            </Button>
          )
        }
      >
        {forbidden
          ? 'Giáo viên và trợ giảng chỉ thấy buổi của lớp mình được phân công.'
          : error.message}
      </StateView>
    );
  }
  // Buổi thường chấm bằng 9 tiêu chí, không ở màn này.
  if (query.data.session.review_form !== 'DIEM') {
    return <Navigate to={`/gv/buoi/${query.data.session.session_id}/cham-nhan-xet`} replace />;
  }
  return <ExamForm key={query.data.session.session_id} sheet={query.data} />;
}

function ExamForm({ sheet }: { sheet: ExamSheet }) {
  const sessionId = sheet.session.session_id;
  const typeName = useSessionOverview(sessionId).data?.type_name ?? 'Kiểm tra';
  const save = useSaveExam(sessionId);
  const [drafts, setDrafts] = useState<ExamDrafts>({});
  // Điện thoại (canvas GV-07K): chấm từng em một; máy tính giữ danh sách cả lớp (K14).
  const phone = useMedia(NARROW_TABLE);
  const [selected, setSelected] = useState(0);
  const exam = sheet.exam;
  const editable = isExamEditable(sheet.session.status_code, exam);
  const done = sheet.session.status_code === 'DONE';
  const changed = anyDirty(sheet, drafts);
  // Tự lưu: còn ô nhập sai (điểm ngoài thang…) thì chưa gửi lần nào, tô lỗi ngay ô đó.
  const payload = changed ? buildExamSave(sheet, drafts) : null;
  const invalid = changed && payload === null;
  const auto = useAutoSave({
    enabled: editable,
    signature: payload ? JSON.stringify(payload) : '',
    run: async () => {
      if (payload) await save.mutateAsync(payload);
    },
  });
  const dirty = changed && (invalid || auto.pending);
  const saveError =
    auto.status.state === 'error'
      ? // Canvas GV-07K (loi_luu): lỗi mạng báo rõ dữ liệu vừa nhập vẫn còn trên màn hình.
        auto.status.message
      : null;
  const progress = gradedProgress(sheet);
  const unmarked = sheet.students.some((s) => s.attendance_code === null);
  const exported = useExportedStudents(sessionId);
  const exportedSet = new Set(exported.data ?? []);
  // Buổi không còn em nào (Chat 10:26 15/12): nói rõ vì sao thay bảng rỗng «0 / 0», khoá đánh dấu xong.
  const empty = useEmptySessionNotice(sessionId, sheet.students.length === 0);
  const exportItems = sheet.students.map((s) => ({
    studentId: s.student_id,
    name: s.full_name,
    card: buildExamCard(sheet, s),
    exported: exportedSet.has(s.student_id),
  }));
  // Chat 03:24 15/12: buổi Kiểm tra không qua S07 nên hai lối xuất nằm ở menu ⌄ cạnh «Đánh dấu đã xong» (đang chấm)
  // và ở đầu trang khi buổi đã Hoàn thành (chân trang không còn), để không mất lối xuất phiếu điểm, báo cáo lớp.
  const [exportOpen, setExportOpen] = useState<'scores' | 'report' | null>(null);
  const exportMenu: MenuItem[] = [
    ...(exam
      ? [
          {
            kind: 'action' as const,
            label: 'Xuất phiếu điểm cả lớp',
            icon: 'download' as const,
            onSelect: () => setExportOpen('scores'),
            ...(dirty
              ? { unavailable: 'Lưu xong mới xuất' }
              : exportItems.every((i) => i.card === null)
                ? { unavailable: 'Chưa có em chấm xong' }
                : {}),
          },
        ]
      : []),
    {
      kind: 'action',
      label: 'Xuất báo cáo lớp',
      icon: 'download',
      onSelect: () => setExportOpen('report'),
      ...(dirty ? { unavailable: 'Lưu xong mới xuất' } : {}),
    },
  ];

  const draftOf = (s: ExamStudent): ExamDraft => drafts[s.student_id] ?? initialDraft(s);
  const setDraft = (s: ExamStudent, next: ExamDraft) => {
    setDrafts((current) => ({ ...current, [s.student_id]: next }));
    auto.schedule(TEXT_SAVE_DELAY_MS);
  };
  /** Đổi em: lưu ngay phần đang gõ. */
  const select = (i: number) => {
    void auto.flush();
    setSelected(i);
  };

  return (
    <div
      className="flex w-full flex-1 flex-col gap-3 p-4 lg:p-0"
      onBlurCapture={() => void auto.flush()}
    >
      <UnsavedGuard
        when={dirty && !auto.onlySaving}
        title="Rời trang khi còn phần chưa lưu?"
        description="Có điểm nhập sai hoặc chưa lưu được. Rời trang thì các thay đổi này sẽ mất."
      />
      <SessionHeader
        sessionId={sessionId}
        heading={`${sheet.session.session_no ? `Buổi ${sheet.session.session_no} · ` : ''}Chấm kiểm tra`}
        session={sheet.session}
        badge={
          <>
            <Tag tone="warning">{typeName}</Tag>
            {done && <span className="text-caption text-fg-muted">Buổi đã Hoàn thành</span>}
            {done && exam && (
              <ExportPanel
                compact
                showOne={false}
                sessionId={sessionId}
                classCode={sheet.session.class_code}
                sessionDate={sheet.session.session_date}
                currentStudentId={null}
                dirty={dirty}
                items={exportItems}
              />
            )}
            <ReviewSessionActions
              sessionId={sessionId}
              unsaved={dirty}
              ticketLabel="Gửi ticket sửa điểm"
              ticketOnly
            />
          </>
        }
      />
      <SessionStepBar sessionId={sessionId} current={3} exam />

      {empty ? (
        <EmptySessionNotice notice={empty} />
      ) : exam ? (
        <section
          aria-label="Thông tin bài kiểm tra"
          className="flex flex-wrap items-center gap-x-8 gap-y-2 rounded-panel border border-brand-100 bg-brand-50 shadow-panel px-4 py-3"
        >
          <Fact label="Loại buổi">{typeName}</Fact>
          <Fact label="Phạm vi">{exam.scope_text ?? 'Chưa nhập phạm vi kiến thức.'}</Fact>
          <Fact label="Điểm tối đa">
            {exam.max_score}
            {exam.entry_mode === 'NHOM' &&
              ` (Nhớ ${exam.max_memory} · Hiểu ${exam.max_understand} · Vận dụng ${exam.max_apply})`}
          </Fact>
          <div className="ml-auto flex items-center gap-3">
            {/* Artifact S08: số đã chấm to màu cam, thanh cam. */}
            <p className="font-semibold tabular">
              Đã chấm <span className="text-h3 font-bold text-brand-800">{progress.done}</span> /{' '}
              {progress.total} em có mặt.
            </p>
            <progress
              aria-label="Tiến độ chấm"
              className="h-2 w-32 accent-brand-600"
              value={progress.done}
              max={progress.total || 1}
            />
          </div>
        </section>
      ) : (
        <Alert tone="warning" title="Buổi kiểm tra chưa đặt điểm tối đa và cách nhập điểm.">
          Nhờ người xếp lịch đặt cấu hình buổi kiểm tra trước, rồi mới nhập điểm được.
        </Alert>
      )}
      {done && (
        <Alert tone="info" title="Buổi đã Hoàn thành: giáo viên không sửa được điểm.">
          Cần sửa thì bấm «Gửi ticket sửa điểm» ở đầu trang để gửi quản lý đào tạo; chỉ quản lý đào
          tạo sửa điểm và phải ghi lý do.
        </Alert>
      )}
      {unmarked && !done && (
        <Alert tone="info" title="Chưa điểm danh.">
          Điểm danh trước thì mới biết em nào làm bài, em nào vắng.{' '}
          <ButtonLink to={`/gv/buoi/${sessionId}/diem-danh`} size="sm">
            Đi điểm danh
          </ButtonLink>
        </Alert>
      )}
      {saveError && (
        <Alert tone="danger" title="Chưa lưu được điểm.">
          {saveError} Dữ liệu em vừa nhập vẫn còn trên màn hình.{' '}
          <Button size="sm" onClick={() => void auto.flush()}>
            Thử lại
          </Button>
        </Alert>
      )}

      {exam && phone && sheet.students.length > 0 && (
        <section aria-label="Chấm từng em" className="flex flex-col gap-2">
          {(() => {
            const index = Math.min(selected, sheet.students.length - 1);
            const s = sheet.students[index] as ExamStudent;
            const last = index >= sheet.students.length - 1;
            return (
              <>
                <div className="flex items-center justify-between gap-2">
                  <p className="text-body font-medium">
                    Em {index + 1}/{sheet.students.length} · {s.full_name}
                  </p>
                  <div className="flex gap-1.5">
                    <Button
                      size="sm"
                      onClick={() => select(Math.max(index - 1, 0))}
                      disabled={index === 0}
                    >
                      ‹ Em trước
                    </Button>
                    <Button
                      size="sm"
                      onClick={() => select(Math.min(index + 1, sheet.students.length - 1))}
                      disabled={last}
                    >
                      Em kế ›
                    </Button>
                  </div>
                </div>
                <ul className="flex flex-col gap-2" aria-label="Học sinh">
                  <StudentRow
                    key={s.student_id}
                    no={index + 1}
                    student={s}
                    exam={exam}
                    draft={draftOf(s)}
                    editable={editable}
                    showErrors={invalid}
                    onChange={(next) => setDraft(s, next)}
                  />
                </ul>
              </>
            );
          })()}
        </section>
      )}

      {exam && !phone && !empty && (
        <div className="flex flex-col gap-2 lg:gap-0">
          <div
            aria-hidden="true"
            className={cn(
              ROW,
              'hidden rounded-t-panel border border-b-0 border-[var(--gv-cool-100)] bg-surface-subtle px-3 py-2 text-caption font-bold text-fg-muted',
            )}
          >
            <span>#</span>
            <span>Học sinh</span>
            <span>Điểm danh</span>
            <span>Điểm (thang {exam.max_score})</span>
            <span>Trạng thái</span>
            <span>Nhận xét</span>
          </div>
          {/* Danh sách cuộn trong thẻ, trang không cuộn (canvas S08). */}
          <ul
            className="flex flex-col gap-2 lg:max-h-[calc(100dvh-26rem)] lg:min-h-64 lg:gap-0 lg:overflow-y-auto"
            aria-label="Học sinh"
          >
            {sheet.students.map((s, i) => (
              <StudentRow
                key={s.student_id}
                no={i + 1}
                student={s}
                exam={exam}
                draft={draftOf(s)}
                editable={editable}
                showErrors={invalid}
                onChange={(next) => setDraft(s, next)}
              />
            ))}
          </ul>
          <p className="text-caption text-fg-muted lg:pt-2">
            Ô trống là chưa chấm, khác điểm 0. Em vắng lấy từ điểm danh, không tự nhận 0. Tự lưu khi
            rời ô hoặc ngừng gõ.
          </p>
        </div>
      )}
      {editable && (
        <GvStepFooter
          prevPath="noi-dung"
          sessionId={sessionId}
          status={auto.status}
          flush={auto.flush}
          unsaved={dirty}
          showStatus={auto.status.state !== 'error'}
          hint={empty?.title ?? 'Cần chấm đủ cả lớp mới đi tiếp'}
          blocked={empty?.title}
          canComplete={sheet.session.status_code === 'DA_CHOT'}
          menu={exportMenu}
        />
      )}
      {editable && exam && (
        <ExportPanel
          sessionId={sessionId}
          classCode={sheet.session.class_code}
          sessionDate={sheet.session.session_date}
          currentStudentId={null}
          dirty={dirty}
          items={exportItems}
          allOpen={exportOpen === 'scores'}
          onAllOpenChange={(open) => setExportOpen(open ? 'scores' : null)}
        />
      )}
      {editable && (
        <ClassReportExport
          sessionId={sessionId}
          disabled={dirty}
          open={exportOpen === 'report'}
          onOpenChange={(open) => setExportOpen(open ? 'report' : null)}
        />
      )}
    </div>
  );
}

function Fact({ label, children }: { label: string; children: ReactNode }) {
  return (
    <div className="min-w-0">
      <p className="text-caption text-fg-muted">{label}</p>
      <p className="font-semibold">{children}</p>
    </div>
  );
}

// Canvas S08: laptop là một bảng (#, Học sinh, Điểm danh, Điểm, Trạng thái, Nhận xét); điện thoại là thẻ từng em.
const ROW =
  'lg:grid lg:grid-cols-[2rem_11rem_8rem_17rem_7rem_minmax(10rem,1fr)] lg:items-start lg:gap-3';

function StudentRow({
  no,
  student,
  exam,
  draft,
  editable,
  showErrors,
  onChange,
}: {
  no: number;
  student: ExamStudent;
  exam: ExamConfig;
  draft: ExamDraft;
  editable: boolean;
  showErrors: boolean;
  onChange: (next: ExamDraft) => void;
}) {
  const present = isPresent(student);
  const entry = entryOf(draft, exam);
  const score = (
    key: 'total' | 'memory' | 'understand' | 'apply',
    label: string,
    caption: string,
  ) => (
    <label key={key} className="flex min-w-0 flex-1 flex-col gap-1 text-caption">
      {/* Điểm tổng: tiêu đề cột đã ghi thang nên laptop ẩn nhãn từng ô. */}
      <span className={key === 'total' ? 'lg:sr-only' : undefined}>{caption}</span>
      <input
        className={cn(INPUT_CLASS, 'w-full min-w-0 text-center font-semibold lg:max-w-20')}
        inputMode="decimal"
        aria-label={`${label} của ${student.full_name}`}
        value={draft[key]}
        disabled={!editable}
        aria-invalid={showErrors && entry.error !== null ? true : undefined}
        onChange={(event) => onChange({ ...draft, [key]: event.target.value })}
      />
    </label>
  );
  return (
    <li
      className={cn(
        ROW,
        'flex flex-col gap-2 rounded-lg border border-border bg-surface p-3 lg:rounded-none lg:border-t-0 lg:first:border-t',
      )}
    >
      <span aria-hidden="true" className="hidden text-fg-muted tabular lg:block">
        {no}
      </span>
      <p className="text-body font-medium">{student.full_name}</p>
      <p
        className={cn(
          'flex items-center gap-1 text-caption',
          present ? 'text-on-success-subtle' : 'text-fg-muted',
        )}
      >
        {present && <Icon name="check" size={16} />}
        {student.attendance_name ?? 'Chưa điểm danh'}
      </p>
      {!present ? (
        <p className="text-caption text-fg-muted">
          {student.attendance_code === null
            ? 'Chưa điểm danh nên chưa nhập điểm.'
            : 'Vắng: không nhập điểm, không tự tính 0.'}
        </p>
      ) : (
        <div className="flex min-w-0 flex-col gap-1">
          <div className="flex items-end gap-2">
            {exam.entry_mode === 'TONG'
              ? score('total', 'Điểm tổng', `Điểm tổng (tối đa ${exam.max_score})`)
              : GROUPS.filter((g) => (exam[g.maxKey] as number) > 0).map((g) =>
                  score(g.key, g.label, `${g.label} (tối đa ${exam[g.maxKey] as number})`),
                )}
          </div>
          <p className={cn('text-caption', exam.entry_mode === 'TONG' && 'lg:hidden')}>
            Tổng {entry.total === null ? '—' : entry.total.toLocaleString('vi-VN')}/{exam.max_score}
          </p>
          {entry.error && (
            <p role="alert" className="text-caption text-danger">
              {entry.error}
            </p>
          )}
        </div>
      )}
      <span className="w-fit">
        <StatusTag text={statusOf(student, draft, exam)} />
      </span>
      {present && (
        <label className="flex min-w-0 flex-col gap-1 text-caption">
          <span className="lg:sr-only">Nhận xét (không bắt buộc)</span>
          <textarea
            className="focus-ring w-full resize-none rounded-control border border-transparent bg-transparent px-0 py-1 text-body hover:border-border focus:border-border-strong focus:px-2"
            rows={1}
            placeholder="Thêm nhận xét…"
            aria-label={`Nhận xét của ${student.full_name}`}
            value={draft.comment}
            disabled={!editable}
            onChange={(event) => onChange({ ...draft, comment: event.target.value })}
          />
        </label>
      )}
    </li>
  );
}

const STATUS_LOOK: Record<string, { tone: 'success' | 'warning' | 'danger'; icon: IconName }> = {
  'Đã chấm': { tone: 'success', icon: 'check' },
  'Chưa chấm': { tone: 'warning', icon: 'clock' },
  'Điểm chưa hợp lệ': { tone: 'danger', icon: 'alert' },
};

function StatusTag({ text }: { text: string }) {
  const look = STATUS_LOOK[text];
  return look ? (
    <Tag tone={look.tone} icon={look.icon}>
      {text}
    </Tag>
  ) : (
    <Tag>{text}</Tag>
  );
}
