import { useQuery, useQueryClient } from '@tanstack/react-query';
import { PANEL, STEP_FOOTER, TINTED_PANEL } from './panelClass';
import { attendanceSheetQuery } from './sessionSheets';
import type { AttendanceSheet } from './attendanceLogic';
import { formatTime } from '../../lib/format';
import { useEffect, useState } from 'react';
import { useParams, useNavigate } from 'react-router';
import { StickyActionBar } from '../../ui/StickyActionBar';
import { Button, ButtonLink } from '../../ui/Button';
import { useToast } from '../../ui/toastContext';
import { useCompleteSession } from './useCompleteSession';
import { Icon } from '../../ui/icons';
import { Tag } from '../../ui/Data';
import { SessionHeader } from './SessionHeader';
import { ConfirmDialog, UnsavedGuard } from '../../ui/Dialogs';
import { cn } from '../../ui/cn';
import { INPUT_CLASS, TextAreaField } from '../../ui/Field';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { errorOf, FORBIDDEN_CODE, HmtError, useDb } from '../../lib/db';
import { EXAM_FORM, type SessionOverview } from './sessionContent';
import { useBtvnLmsState, useSessionOverview } from './useSessionContent';
import { btvnLmsNote } from './btvnLms';
import { ExamFlagCard } from './ExamFlagCard';
import { SessionBlock } from './SessionBlock';
import { useContentDraft } from './useContentDraft';
import { ContentConflictDialog } from './ContentConflictDialog';
import { SessionStepBar } from './SessionStepBar';
import { stepGate, type MissingItem } from './sessionCompletion';
import { STEP_NO } from './sessionSteps';
import { StepGateDialog } from './StepGateDialog';
import { AutoSaveStatusView } from './AutoSaveStatusView';
import { SHOWN_ON_SCREEN_CODE, TEXT_SAVE_DELAY_MS, useAutoSave } from './useAutoSave';

/**
 * GV-06 · Nội dung buổi và BTVN. Tự lưu (Chat 09/12 00:45): lưu khi rời ô hoặc ngừng gõ; bỏ nút Lưu. Cần ít nhất một dòng nội dung; giáo viên chọn Giao hoặc Không giao BTVN (R-V2-35, sửa 14/12), buổi thường
 * bắt buộc chọn. Hai người cùng sửa: máy chủ từ chối lưu và báo tải lại (Q-243, trước 17/11).
 */
export function SessionContentPage() {
  const { sessionId } = useParams();
  const query = useSessionOverview(sessionId);

  if (query.isPending) {
    return (
      <div className="flex min-h-40 items-center justify-center p-4">
        <Spinner />
      </div>
    );
  }
  if (query.isError) {
    const error = errorOf(query.error);
    return (
      <StateView
        kind={error.code === FORBIDDEN_CODE ? 'forbidden' : 'error'}
        title={error.code === FORBIDDEN_CODE ? 'Bạn không xem được buổi này' : 'Không mở được buổi'}
        actions={
          error.code === FORBIDDEN_CODE ? (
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
        {error.message}
      </StateView>
    );
  }
  // key chỉ theo buổi: khi máy chủ có bản mới (người khác sửa) thì giữ bản nháp của bạn để hộp xung đột cho chọn bên nào được ghi.
  return (
    <ContentForm
      key={query.data.session_id}
      overview={query.data}
      reload={() => void query.refetch()}
    />
  );
}

function ContentForm({ overview, reload }: { overview: SessionOverview; reload: () => void }) {
  const content = useContentDraft(overview, reload);
  const { editable, lines, homework, blocker, saveError, conflict } = content;
  // Tự lưu: nội dung đang bị chặn (chưa có dòng nào ở buổi thường) thì chưa gửi, ghi rõ lý do ngay dưới danh sách dòng.
  const signature =
    content.dirty && blocker === null
      ? JSON.stringify({ l: lines, h: homework, c: content.comment, m: content.mode })
      : '';
  const auto = useAutoSave({
    enabled: editable,
    signature,
    run: async () => {
      if (!(await content.submit(undefined, true)))
        throw new HmtError(SHOWN_ON_SCREEN_CODE, 'xem báo lỗi trên màn.');
    },
  });
  const { schedule } = auto;
  useEffect(() => {
    if (signature) schedule(TEXT_SAVE_DELAY_MS);
  }, [signature, schedule]);
  const dirty = content.dirty;
  // Canvas S06: nhãn giờ điểm danh trên đầu thẻ, chỉ khi đã điểm danh đủ (giờ của lần ghi cuối).
  const supabase = useDb();
  const attendance = useQuery(attendanceSheetQuery(supabase, overview.session_id));
  const allMarked =
    overview.attendance_total > 0 && overview.attendance_marked === overview.attendance_total;
  const markedAt = allMarked
    ? markedText(lastMarkedAt(attendance.data), overview.session_date)
    : '';
  const complete = useCompleteSession(overview.session_id);
  const [resetOpen, setResetOpen] = useState(false);
  const navigate = useNavigate();
  const toast = useToast();
  /** «Lưu nháp»: lưu ngay bằng cơ chế tự lưu đang có (không hàm DB mới). Nội dung còn bị chặn thì nói rõ là chưa lưu. */
  async function saveDraft() {
    if (content.dirty && blocker !== null) {
      toast({ tone: 'warning', title: `Chưa lưu được. ${blocker}` });
      return;
    }
    if (await auto.settle()) toast({ tone: 'success', title: 'Đã lưu nháp nội dung buổi.' });
  }
  const client = useQueryClient();
  const [gate, setGate] = useState<MissingItem[] | null>(null);
  /** Lưu nốt, chốt buổi nếu đủ bước (tự lưu không chốt, mig 822), rồi sang bước chấm. */
  async function goNext() {
    // Chưa chọn Giao hoặc Không giao BTVN: ra hộp báo như các bước khác (Chat 20:21 17/12, Ra soát mục 1), không chỉ thông báo nhỏ.
    if (content.modeBlocker) {
      setGate([
        {
          key: 'content',
          title: 'Nội dung buổi',
          summary: content.modeBlocker,
          names: [],
          more: 0,
          path: null,
        },
      ]);
      return;
    }
    // Chờ lưu XONG (kể cả lần đang lưu do vừa rời ô) rồi mới chốt buổi: chốt đọc dữ liệu đã lưu.
    if (!(await auto.settle())) {
      toast({
        tone: 'warning',
        title: 'Còn thay đổi chưa lưu được. Thử lại rồi mới sang bước tiếp.',
      });
      return;
    }
    if (overview.status_code === 'DA_CHOT') {
      try {
        await complete.mutateAsync();
      } catch (error) {
        toast({ tone: 'warning', title: errorOf(error).message });
      }
    }
    // Luồng buổi dạy (anh Trường 00:17 16/12): bước trước hoặc bước này còn thiếu thì không sang Nhận xét, hộp báo nêu thiếu gì.
    const key = ['gv-session-overview', overview.session_id];
    await client.invalidateQueries({ queryKey: key });
    const fresh = client.getQueryData<SessionOverview>(key) ?? overview;
    const items = stepGate(fresh, STEP_NO.grading);
    if (items.length > 0) {
      setGate(items);
      return;
    }
    void navigate(`/gv/buoi/${overview.session_id}/cham-nhan-xet`);
  }
  const isExam = overview.review_form === EXAM_FORM;
  const lmsState = useBtvnLmsState(overview.session_id).data?.state;
  const lmsNote = btvnLmsNote(lmsState, homework.trim() !== '');
  return (
    <div
      className="flex w-full flex-1 flex-col gap-3 p-4 lg:p-0 short:gap-2"
      onBlurCapture={() => void auto.flush()}
    >
      <UnsavedGuard
        when={dirty && !auto.onlySaving}
        title="Rời trang khi còn phần chưa lưu?"
        description="Có thay đổi chưa lưu được. Rời trang thì các thay đổi này sẽ mất."
      />
      <SessionHeader
        sessionId={overview.session_id}
        heading={`${overview.session_no ? `Buổi ${overview.session_no} · ` : ''}${
          isExam ? 'Phạm vi kiểm tra và BTVN' : 'Nội dung buổi và BTVN'
        }`}
        session={overview}
        badge={
          <>
            {markedAt && (
              <Tag tone="success" icon="done">
                Điểm danh {markedAt}
              </Tag>
            )}
            {/* Artifact S06: thẻ đầu buổi chỉ có chip «Điểm danh hh:mm»; buổi chính không gắn chip loại buổi (Chat 10:10 18/12). */}
            {overview.type_name && overview.type_code !== 'CHINH' && (
              <Tag>{overview.type_name}</Tag>
            )}
          </>
        }
      />
      <SessionStepBar
        sessionId={overview.session_id}
        current={2}
        done={allMarked ? [1] : []}
        exam={isExam}
      />

      {editable && overview.review_scored > 0 && (
        <Alert tone="info" title="Sửa nội dung sau khi đã chấm.">
          Trước khi Hoàn thành vẫn thêm, sửa, xoá dòng nội dung được. Điểm 9 tiêu chí của các em
          không đổi.
        </Alert>
      )}
      {!editable && (
        <Alert tone="info">
          Buổi này đã Hoàn thành hoặc đã đóng nên chỉ xem. Cần sửa thì tạo ticket cho vận hành.
        </Alert>
      )}
      {saveError && (
        <Alert tone={conflict ? 'warning' : 'danger'}>
          {saveError.message}{' '}
          {conflict ? (
            <Button size="sm" variant="primary" onClick={() => content.setConflictOpen(true)}>
              Chọn bản
            </Button>
          ) : (
            <Button size="sm" onClick={() => void content.submit()}>
              Thử lại
            </Button>
          )}
        </Alert>
      )}

      {isExam && overview.exam && (
        <section aria-labelledby="gv06-exam" className="flex flex-col gap-1">
          <h2 id="gv06-exam" className="text-h4">
            Phạm vi kiến thức
          </h2>
          <p>{overview.exam.scope_text ?? 'Chưa nhập phạm vi kiến thức.'}</p>
          <p className="text-caption text-fg-muted">
            Điểm tối đa {overview.exam.max_score}
            {overview.exam.entry_mode === 'NHOM'
              ? ` · Theo 3 nhóm: Nhớ ${overview.exam.max_memory} · Hiểu ${overview.exam.max_understand} · Vận dụng ${overview.exam.max_apply}`
              : ' · Nhập tổng điểm'}
            . Do người xếp lịch đặt, giáo viên chỉ xem.
          </p>
        </section>
      )}

      <SessionBlock
        id="gv06-lines"
        icon="lessonContent"
        tone="brand"
        title="Nội dung đã dạy"
        hint={
          <span className="text-caption text-fg-muted">
            {isExam
              ? 'Buổi kiểm tra: dòng nội dung tuỳ giáo viên.'
              : 'Ghi lại ngắn gọn những nội dung chính của buổi học.'}
          </span>
        }
        className={cn(PANEL, 'bg-surface')}
      >
        <ul className="flex flex-col gap-2">
          {lines.map((line, index) => (
            <li key={index} className="flex items-center gap-2">
              <input
                aria-label={`Dòng nội dung ${index + 1}`}
                aria-invalid={
                  dirty && blocker !== null && !content.justReset && index === 0 ? true : undefined
                }
                className={INPUT_CLASS}
                value={line}
                disabled={!editable}
                onChange={(event) => content.setLine(index, event.target.value)}
              />
              {editable && lines.length > 1 && (
                <Button
                  size="sm"
                  aria-label={`Xoá dòng ${index + 1}`}
                  onClick={() => content.removeLine(index)}
                >
                  Xoá
                </Button>
              )}
            </li>
          ))}
        </ul>
        {dirty && blocker && !content.justReset && (
          <p role="alert" className="text-caption text-danger">
            {blocker}
          </p>
        )}
        {editable && (
          <div>
            <Button icon="plus" onClick={() => content.addLine()}>
              Thêm dòng
            </Button>
          </div>
        )}
      </SessionBlock>

      <SessionBlock
        id="gv06-homework"
        icon="home"
        tone="onBrand"
        title="BTVN mới"
        hint={
          <span className="rounded-full border border-border px-2 py-0.5 text-caption">
            {isExam ? 'Không bắt buộc' : 'Bắt buộc chọn'}
          </span>
        }
        className={cn(TINTED_PANEL, 'border-brand-100 bg-brand-50 short:[&_textarea]:min-h-10')}
      >
        {/* R-V2-35 (14/12, anh chốt theo artifact): giáo viên chọn Giao hoặc Không giao; buổi thường bắt buộc chọn, buổi Kiểm tra không. */}
        <div role="radiogroup" aria-label="BTVN của buổi" className="flex flex-wrap gap-6">
          {(['GIAO', 'KHONG_GIAO'] as const).map((value) => (
            <label key={value} className="flex min-h-11 items-center gap-2">
              <input
                type="radio"
                name="gv06-btvn-mode"
                className="size-4 accent-brand-600"
                checked={content.mode === value}
                disabled={!editable}
                onChange={() => content.setMode(value)}
              />
              {value === 'GIAO' ? 'Giao BTVN' : 'Không giao BTVN'}
            </label>
          ))}
        </div>
        {content.mode === 'GIAO' && (
          <TextAreaField
            label="Bài tập về nhà giao mới"
            help="Nhập nội dung bài tập giao về nhà."
            value={homework}
            disabled={!editable}
            onChange={(event) => content.setHomework(event.target.value)}
          />
        )}
        {content.modeBlocker && <p className="text-caption text-fg-muted">{content.modeBlocker}</p>}
        {lmsNote && <Alert tone={lmsNote.tone}>{lmsNote.text}</Alert>}
      </SessionBlock>

      <ExamFlagCard overview={overview} editable={editable} />

      {/* R-GV-21: buổi thường nhập nhận xét chung ở bước Nhận xét HS (Chat 02:42 20/12). Buổi Kiểm tra không có bước đó nên vẫn nhập ở đây. */}
      {isExam && (
        <div className="short:[&_textarea]:min-h-10">
          <TextAreaField
            label="Nhận xét chung cả lớp"
            value={content.comment}
            disabled={!editable}
            onChange={(event) => content.setComment(event.target.value)}
          />
        </div>
      )}

      <p className="text-caption text-fg-muted">
        {isExam
          ? 'Dòng nội dung và BTVN đều tuỳ giáo viên. Tự lưu khi rời ô hoặc ngừng gõ.'
          : 'Cần ít nhất một dòng nội dung và chọn Giao hoặc Không giao BTVN. Tự lưu khi rời ô hoặc ngừng gõ.'}
      </p>
      {/* Chân S06 (Chat 02:42 20/12): «↺ Làm lại», «‹ Quay lại» bên trái; «Lưu nháp», «Tiếp theo» bên phải. */}
      <StickyActionBar className={STEP_FOOTER}>
        <div className="mr-auto flex flex-wrap items-center gap-2 lg:gap-3">
          {editable && (
            <Button
              variant="secondary"
              icon="undo"
              disabled={!content.hasInput}
              onClick={() => setResetOpen(true)}
            >
              Làm lại
            </Button>
          )}
          <ButtonLink to={`/gv/buoi/${overview.session_id}/diem-danh`} variant="secondary">
            ‹ Quay lại
          </ButtonLink>
        </div>
        <AutoSaveStatusView status={auto.status} onRetry={() => void auto.flush()} />
        {editable && (
          <div className="flex items-center justify-end gap-3 max-lg:w-full">
            <Button variant="secondary" icon="save" onClick={() => void saveDraft()}>
              Lưu nháp
            </Button>
            <Button variant="primary" disabled={complete.isPending} onClick={() => void goNext()}>
              Tiếp theo: {isExam ? 'Chấm điểm' : 'Nhận xét HS'}
              <Icon name="arrowRight" size={16} />
            </Button>
          </div>
        )}
      </StickyActionBar>

      <ContentConflictDialog content={content} />
      {gate && (
        <StepGateDialog
          sessionId={overview.session_id}
          target={isExam ? 'Chấm điểm' : 'Nhận xét HS'}
          items={gate}
          open
          onOpenChange={(open) => !open && setGate(null)}
        />
      )}
      <ConfirmDialog
        open={resetOpen}
        onOpenChange={setResetOpen}
        title="Làm lại nội dung buổi?"
        description="Nội dung đã dạy và BTVN trên màn sẽ được xoá để bạn nhập lại. Bản đã lưu chỉ được thay khi bạn nhập nội dung mới."
        confirmLabel="Xoá và làm lại"
        onConfirm={() => {
          content.reset();
          setResetOpen(false);
        }}
      />
    </div>
  );
}

function lastMarkedAt(sheet: AttendanceSheet | undefined): string | null {
  const times = (sheet?.students ?? []).flatMap((st) => st.teacher_marked_at ?? []);
  return times.sort().at(-1) ?? null;
}

/** «18:09»; điểm danh khác ngày buổi thì kèm ngày («18:09 26/11»). */
function markedText(iso: Parameters<typeof formatTime>[0], sessionDate: string): string {
  const time = formatTime(iso);
  if (!time || !iso) return time;
  const day = new Date(iso).toLocaleDateString('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' });
  return day === sessionDate ? time : `${time} ${day.slice(8, 10)}/${day.slice(5, 7)}`; // allow-number: cắt chuỗi yyyy-mm-dd
}
