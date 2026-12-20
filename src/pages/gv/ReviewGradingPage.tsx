import { useEffect, useRef, useState, type ReactNode } from 'react';
import { Navigate, useParams, useSearchParams } from 'react-router';
import { Button, ButtonLink } from '../../ui/Button';
import { UnsavedGuard } from '../../ui/Dialogs';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { useSessionOverview } from './useSessionContent';
import { Tag, type TagTone } from '../../ui/Data';
import { useCrumbTail } from '../../layout/CrumbTail';
import { errorOf, FORBIDDEN_CODE, useBoolSetting } from '../../lib/db';
import {
  deadlineText,
  buildSave,
  cellOf,
  classProgress,
  EMPTY_DRAFT,
  GROUP_LABEL,
  GROUP_ORDER,
  isEnabled,
  isAbsentMarked,
  isPresent,
  isReviewDirty,
  isReviewEditable,
  isStudentComplete,
  noteOf,
  savedCell,
  setCell,
  type ReviewDraft,
  type ReviewSheet,
  type ReviewStudent,
} from './review';
import { buildReviewCard } from './exportCard';
import { ExportPanel } from './ExportPanel';
import { CriterionRow, CRITERION_COLUMNS } from './CriterionRow';
import { HomeworkCard } from './ReviewHomeworkCard';
import { homeworkProgress, isHomeworkDone, readyHomeworkItems } from './reviewHomework';
import { ReviewStats } from './ReviewStats';
import { CriteriaDialog } from './CriteriaDialog';
import { GvStepFooter } from './GvStepFooter';
import { AutoSaveStatusView } from './AutoSaveStatusView';
import { ClassCommentCard, type CommentSave } from './ClassCommentCard';
import { ClassReportExport } from './ClassReportExport';
import type { MenuItem } from '../../ui/Overlays';
import { EmptySessionNotice } from './EmptySessionNotice';
import { useEmptySessionNotice } from './useEmptySessionNotice';
import { ReviewGrid } from './ReviewGrid';
import { NO_STUDENTS_REPORT } from './ClassReportExport';
import { ReviewSessionActions } from './ReviewSessionActions';
import { StudentPicker } from './StudentPicker';
import { SessionHeader } from './SessionHeader';
import { SessionStepBar } from './SessionStepBar';
import { sessionCrumb } from './scheduleLogic';
import { type Draft as HomeworkDraft } from './homework';
import { TEXT_SAVE_DELAY_MS, useAutoSave } from './useAutoSave';
import { useExportedStudents } from './useExported';
import { useGradingSheet, useSaveGrading } from './useHomework';
import { useOpenReview, useReviewSheet, useSaveReview } from './useReview';
import { cn } from '../../ui/cn';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';
import { TextAreaField } from '../../ui/Field';

/**
 * GV-07 · Nhận xét và BTVN từng em (anh Trường 08/12 23:44, Chat chốt bố trí 23:50). Đầu màn: tiêu đề và nút xuất; hai ô thống kê
 * (Nhận xét, BTVN buổi trước; y = số em đi học buổi này); thanh chọn em dính khi cuộn. Thân hai cột: trái bảng nhận xét
 * Tiêu chí · Thang điểm 1–5 · Biểu hiện; phải «Nhận xét thêm gửi phụ huynh» và «Bài tập về nhà buổi trước».
 * Bắt buộc chọn mức cho mọi tiêu chí (bỏ «Chưa đủ căn cứ», mig 819). Em vắng không chấm. Tự lưu (Chat 08/12 23:51): bấm lưu ngay,
 * ô chữ lưu khi rời ô hoặc ngừng gõ; rời trang khi còn phần chưa lưu được thì hỏi lại (R-V2-19, R-GV-02,
 * R-GV-04, R-GV-10, R-GV-11). Buổi Kiểm tra chấm bằng điểm ở GV-07K.
 */
export function ReviewGradingPage() {
  const { sessionId } = useParams();
  // Đường dẫn trên thanh trên ghi tên buổi thật thay «Buổi dạy» (G3). Chỉ ở cổng GV: bản xem CRM dùng ReviewScreen riêng.
  const sheet = useReviewSheet(sessionId).data;
  useCrumbTail(sheet ? sessionCrumb(sheet.session) : null);
  return <ReviewScreen sessionId={sessionId} />;
}

/** `readOnly`: bản xem của cổng CRM (mở từ nút «Nhận xét buổi» ở BUOI-02): không sửa, không có phần BTVN; vẫn xuất được phiếu. */
export function ReviewScreen({
  sessionId,
  readOnly = false,
}: {
  sessionId: string | undefined;
  readOnly?: boolean;
}) {
  const query = useReviewSheet(sessionId);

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
        title={forbidden ? 'Bạn không xem được buổi này' : 'Không mở được màn chấm nhận xét'}
        actions={
          forbidden ? (
            <ButtonLink to={readOnly ? '/crm/buoi-hoc' : '/gv'} variant="primary">
              {readOnly ? 'Về danh sách buổi học' : 'Về Trang chủ'}
            </ButtonLink>
          ) : (
            <Button variant="primary" onClick={() => void query.refetch()}>
              Thử lại
            </Button>
          )
        }
      >
        {forbidden && !readOnly
          ? 'Giáo viên và trợ giảng chỉ thấy buổi của lớp mình được phân công.'
          : error.message}
      </StateView>
    );
  }
  // Buổi Kiểm tra chấm bằng điểm ở màn GV-07K.
  if (query.data.session.review_form === 'DIEM') {
    if (readOnly) {
      return (
        <StateView kind="empty" title="Buổi kiểm tra chấm bằng điểm">
          Chưa có màn xem điểm kiểm tra ở cổng CRM.
        </StateView>
      );
    }
    return <Navigate to={`/gv/buoi/${query.data.session.session_id}/cham-kiem-tra`} replace />;
  }
  return <ReviewForm key={query.data.session.session_id} sheet={query.data} readOnly={readOnly} />;
}

/** Artifact S07: chưa nhận xét đủ cả lớp thì «Đánh dấu đã xong» mờ, rê chuột đọc câu này. */
const NOT_ALL_REVIEWED = 'Phải nhận xét đủ mọi học sinh mới đánh dấu đã xong';

function ReviewForm({ sheet, readOnly }: { sheet: ReviewSheet; readOnly: boolean }) {
  const sessionId = sheet.session.session_id;
  const save = useSaveReview(sessionId);
  const open = useOpenReview(sessionId);
  // BTVN buổi trước chấm ngay trên màn này (anh Trường 08/12 23:44); bản xem CRM không có phần BTVN.
  const homework = useGradingSheet(readOnly ? undefined : sessionId);
  const saveHomework = useSaveGrading(sessionId);
  // Canvas S07: laptop chấm bằng bảng cả lớp; điện thoại chấm từng em.
  // Bản xem của cổng CRM giữ cách xem từng em (đợt làm lại giao diện chỉ cho cổng Giáo viên).
  const narrow = useMedia(NARROW_TABLE);
  const phone = narrow || readOnly;
  const [draft, setDraft] = useState<ReviewDraft>(EMPTY_DRAFT);
  const [criteriaOpen, setCriteriaOpen] = useState(false);
  const [hwDrafts, setHwDrafts] = useState<Record<string, HomeworkDraft>>({});
  // Nút «Nhận xét» ở bảng học sinh màn Buổi dạy mở đúng em (?em=mã học sinh; anh chốt 08/12 23:45, bỏ ngăn kéo).
  const [params] = useSearchParams();
  const [selected, setSelected] = useState(() =>
    Math.max(
      0,
      sheet.students.findIndex((s) => s.student_id === params.get('em')),
    ),
  );
  const editable =
    !readOnly && isReviewEditable(sheet.session.status_code, sheet.session.review_form);
  const hwSheet = homework.data ?? null;
  const hwRows = hwSheet?.state === 'CAN_CHAM' ? hwSheet.students : [];
  const progress = classProgress(draft, sheet.students, sheet.criteria);
  const index = Math.min(selected, sheet.students.length - 1);
  const student = sheet.students[index];
  const isLast = index >= sheet.students.length - 1;
  const exported = useExportedStudents(sessionId);
  const exportedSet = new Set(exported.data ?? []);
  // Buổi không còn em nào (Chat 10:26 15/12): nói rõ vì sao, không vẽ lưới «0/0 em», khoá đánh dấu xong và nút chuyển em.
  const empty = useEmptySessionNotice(sessionId, !readOnly && sheet.students.length === 0);

  /** Em «xong»: chấm đủ mọi tiêu chí đang bật và (nếu buổi trước có giao) đã chấm BTVN. Em vắng không tính. */
  const isDone = (s: ReviewStudent) =>
    isStudentComplete(draft, s, sheet.criteria) && isHomeworkDone(hwSheet, s.student_id, hwDrafts);

  // Tự lưu (Chat 08/12 23:51): phần nhận xét đã đổi và các em BTVN đã chọn đủ (trạng thái, điểm nếu cần). Hai hàm sẵn có, mỗi hàm
  // một giao dịch, lưu tuần tự; lần lưu có thể làm buổi Hoàn thành ngay, màn tự khoá khi dữ liệu tải lại.
  const reviewPart = isReviewDirty(sheet, draft) ? buildSave(sheet, draft) : null;
  const homeworkPart = readyHomeworkItems(hwRows, hwDrafts);
  const auto = useAutoSave({
    enabled: editable,
    signature:
      reviewPart || homeworkPart.length > 0
        ? JSON.stringify({ r: reviewPart, h: homeworkPart })
        : '',
    run: async () => {
      if (reviewPart) await save.mutateAsync(reviewPart);
      if (homeworkPart.length > 0) await saveHomework.mutateAsync(homeworkPart);
    },
  });
  // Nhận xét chung cả lớp (R-GV-21) lưu riêng cùng nội dung buổi; chân màn, xuất phiếu và câu hỏi rời trang tính cả ô này.
  const overview = useSessionOverview(readOnly ? undefined : sessionId);
  const [comment, setComment] = useState<CommentSave | null>(null);
  const dirty = auto.pending || (comment?.unsaved ?? false);
  const flushAll = async () => {
    const saved = await Promise.all([auto.flush(), comment?.flush() ?? true]);
    return saved.every(Boolean);
  };
  /** Đổi bản nháp nhận xét: bấm mức thì lưu ngay, gõ chữ thì chờ ngừng gõ. */
  const changeDraft = (next: ReviewDraft, typing = false) => {
    setDraft(next);
    auto.schedule(typing ? TEXT_SAVE_DELAY_MS : 0);
  };
  const changeHomework = (next: Record<string, HomeworkDraft>, typing = false) => {
    setHwDrafts(next);
    auto.schedule(typing ? TEXT_SAVE_DELAY_MS : 0);
  };
  /** Đổi em: lưu ngay phần đang gõ dở. */
  const select = (i: number) => {
    void auto.flush();
    setSelected(i);
  };

  const goNext = () => select(Math.min(index + 1, sheet.students.length - 1));
  const marking = sheet.session.status_code === 'DA_CHOT';
  const notAllReviewed = progress.total > 0 && progress.done < progress.total;
  // Artifact S07 khoá «Đánh dấu đã xong» khi chưa nhận xét đủ; luật thắng artifact: chỉ khoá khi Cài đặt bắt buộc nhận xét đủ mới
  // Hoàn thành (session_done_requires_review, R-V2-39). Tham số tắt thì nút mở hộp «Kiểm và hoàn tất» liệt kê việc còn thiếu (GV-09).
  const requiresReview = useBoolSetting('session_done_requires_review');
  const shownCount = sheet.students.filter((s) => !isAbsentMarked(s)).length;
  const absentNames = sheet.students.filter(isAbsentMarked).map((s) => s.full_name);
  const exportItems = sheet.students.map((s) => ({
    studentId: s.student_id,
    name: s.full_name,
    // Chỉ xuất em đã chấm đủ và đã lưu.
    card: isStudentComplete(EMPTY_DRAFT, s, sheet.criteria) ? buildReviewCard(sheet, s) : null,
    exported: exportedSet.has(s.student_id),
  }));
  // Hai lối xuất ở menu ⌄ cạnh «Đánh dấu đã xong» (như S08, Chat 03:24 15/12).
  const [exportOpen, setExportOpen] = useState<'cards' | 'report' | null>(null);
  const exportMenu: MenuItem[] = [
    {
      kind: 'action',
      label: 'Xuất nhận xét cả lớp',
      icon: 'download',
      onSelect: () => setExportOpen('cards'),
      ...(dirty
        ? { unavailable: 'Lưu xong mới xuất' }
        : exportItems.every((i) => i.card === null)
          ? { unavailable: 'Chưa có em nhận xét xong' }
          : {}),
    },
    {
      kind: 'action',
      label: 'Xuất báo cáo lớp',
      icon: 'download',
      onSelect: () => setExportOpen('report'),
      // Buổi không còn em nào: khoá như «Đánh dấu đã xong», ghi đúng câu báo của máy chủ (Chat 18:12 15/12, #1440).
      ...(empty
        ? { unavailable: NO_STUDENTS_REPORT }
        : dirty
          ? { unavailable: 'Lưu xong mới xuất' }
          : {}),
    },
  ];

  return (
    <div className="flex w-full flex-1 flex-col gap-3 p-4 lg:p-0">
      {/* Đang lưu thì không hỏi (lần lưu sắp xong); còn phần chưa lưu được (đang chờ hẹn, lỗi mạng) thì hỏi lại. */}
      <UnsavedGuard
        when={
          (auto.pending && !auto.onlySaving) ||
          (comment !== null && comment.unsaved && !comment.onlySaving)
        }
        title="Rời trang khi còn phần chưa lưu?"
        description="Có thay đổi chưa lưu được. Rời trang thì các thay đổi này sẽ mất."
      />
      <SessionHeader
        sessionId={sessionId}
        heading={`${sheet.session.session_no ? `Buổi ${sheet.session.session_no} · ` : ''}${
          readOnly ? 'Nhận xét buổi' : 'Nhận xét'
        }`}
        session={sheet.session}
        badge={
          <>
            {!readOnly && sheet.session.status_code === 'DA_CHOT' ? (
              <DeadlineTag sessionId={sessionId} />
            ) : (
              STATUS_LABEL[sheet.session.status_code] && (
                <Tag tone={STATUS_LABEL[sheet.session.status_code]?.tone}>
                  {STATUS_LABEL[sheet.session.status_code]?.text}
                </Tag>
              )
            )}
            {/* Artifact S07 (Ra soát 11:58, Chat 12:18 15/12): đang nhận xét thì đầu buổi chỉ có chip hạn; hai lối xuất nằm ở menu ⌄
                cạnh «Đánh dấu đã xong» như S08 (Chat 03:24). Buổi đã Hoàn thành (không còn chân) và bản xem CRM giữ nút xuất ở đây. */}
            {sheet.criteria.length > 0 && student && (readOnly || !marking) && (
              <ExportPanel
                compact
                showOne={phone}
                sessionId={sessionId}
                classCode={sheet.session.class_code}
                sessionDate={sheet.session.session_date}
                currentStudentId={student.student_id}
                dirty={dirty}
                items={exportItems}
              />
            )}
            {!readOnly && (
              <ReviewSessionActions
                sessionId={sessionId}
                unsaved={dirty}
                ticketOnly
                blocked={empty ? NO_STUDENTS_REPORT : undefined}
              />
            )}
          </>
        }
      />
      {/* Bản xem CRM không có thanh bước của cổng Giáo viên. */}
      {!readOnly && <SessionStepBar sessionId={sessionId} current={3} />}

      {/* Artifact S07 không có hàng thẻ tiến độ; bản xem CRM giữ. */}
      {readOnly && sheet.criteria.length > 0 && !empty && (
        <ReviewStats
          review={progress}
          homework={hwSheet ? homeworkProgress(hwSheet, hwDrafts) : undefined}
        />
      )}

      {!editable && (
        <Alert tone="info">
          {readOnly
            ? 'Chỉ xem. Giáo viên là người chấm và sửa nhận xét.'
            : 'Buổi này đã Hoàn thành hoặc chưa chốt lịch nên chỉ xem. Cần sửa thì tạo ticket cho vận hành.'}
        </Alert>
      )}
      {empty ? (
        <>
          <EmptySessionNotice notice={empty} />
          <GvStepFooter
            sessionId={sessionId}
            prevPath="noi-dung"
            status={auto.status}
            flush={auto.flush}
            unsaved={dirty}
            canComplete={sheet.session.status_code === 'DA_CHOT'}
            hint={empty.title}
            blocked={empty.title}
            // Menu ⌄ vẫn hiện, «Xuất báo cáo lớp» khoá kèm câu báo (Chat 18:12 15/12), giống «Đánh dấu đã xong».
            menu={exportMenu}
          />
        </>
      ) : sheet.criteria.length === 0 ? (
        <StateView kind="empty" title="Chưa mở nhận xét của buổi">
          {readOnly
            ? 'Giáo viên chưa mở nhận xét của buổi này.'
            : 'Mở nhận xét để dùng 9 tiêu chí của môn này (3 tiêu chí thái độ chung mọi môn, 3 tiêu chí tiếp thu, 3 tiêu chí vận dụng).'}
          {/* RS-1409 nhóm 1(c): artifact vào thẳng bảng; không có luật bắt giáo viên bấm mở (phiếu chụp bộ tiêu chí lúc mở, như trước), nên tự mở một lần. */}
          {editable && (
            <AutoOpenReview
              pending={open.isPending}
              failed={open.isError}
              onOpen={() => open.mutate()}
            />
          )}
        </StateView>
      ) : (
        <>
          {phone ? (
            <>
              <StudentPicker
                students={sheet.students}
                index={index}
                onSelect={select}
                statusOf={(s) => (!isPresent(s) ? 'absent' : isDone(s) ? 'done' : 'missing')}
              />

              {student && (
                <StudentCard
                  key={student.student_id}
                  sheet={sheet}
                  student={student}
                  draft={draft}
                  setDraft={changeDraft}
                  onTextBlur={() => void auto.flush()}
                  editable={editable}
                  readOnly={readOnly}
                  homework={
                    readOnly ? null : (
                      <HomeworkCard
                        query={homework}
                        studentId={student.student_id}
                        drafts={hwDrafts}
                        setDrafts={changeHomework}
                        onTextBlur={() => void auto.flush()}
                      />
                    )
                  }
                />
              )}
            </>
          ) : (
            <ReviewGrid
              sheet={sheet}
              draft={draft}
              editable={editable}
              onChange={changeDraft}
              onTextBlur={() => void auto.flush()}
              saved={auto.status.state === 'saved'}
            />
          )}
          {/* Artifact S07: dưới bảng «Hiển thị 1 – n / n học sinh · Vắng không chấm: …» bên trái, «Đã lưu tự động ✓» bên phải. */}
          {!phone && (
            <div className="flex flex-wrap items-center justify-between gap-2 text-caption text-fg-muted">
              <p>
                Hiển thị 1 – {shownCount} / {shownCount} học sinh
                {absentNames.length > 0 && ` · Vắng không chấm: ${absentNames.join(', ')}`}
              </p>
              {!readOnly && (
                <AutoSaveStatusView status={auto.status} onRetry={() => void auto.flush()} />
              )}
            </div>
          )}

          {!readOnly && overview.data && (
            <ClassCommentCard
              key={sessionId}
              overview={overview.data}
              reload={() => void overview.refetch()}
              onSaveState={setComment}
            />
          )}

          {!readOnly && (
            // Artifact S07 (Ra soát 11:58, Chat 12:18 15/12): chân có chữ nhắc, «Xem mô tả tiêu chí», «Quay lại» (không dấu ‹), «✓ Đánh dấu đã xong ⌄»
            // (⌄ là hai lối xuất). Không «Làm lại», «Về buổi dạy», «Lưu nháp» (đã tự lưu). Chưa nhận xét đủ thì nút mờ, khoá.
            <GvStepFooter
              sessionId={sessionId}
              prevPath="noi-dung"
              status={auto.status}
              flush={flushAll}
              unsaved={dirty}
              canComplete={sheet.session.status_code === 'DA_CHOT'}
              showBack={false}
              showDraft={false}
              showStatus={phone}
              prevAtEnd
              menu={exportMenu}
              hint={notAllReviewed ? 'Cần nhận xét đủ cả lớp mới đi tiếp' : undefined}
              blocked={requiresReview && notAllReviewed ? NOT_ALL_REVIEWED : undefined}
              middle={
                phone ? (
                  <Button disabled={isLast} onClick={goNext}>
                    Em sau ›
                  </Button>
                ) : undefined
              }
              extra={
                <Button variant="secondary" icon="classes" onClick={() => setCriteriaOpen(true)}>
                  Xem mô tả tiêu chí
                </Button>
              }
            />
          )}
          {!readOnly && (
            <CriteriaDialog
              criteria={sheet.criteria}
              open={criteriaOpen}
              onOpenChange={setCriteriaOpen}
            />
          )}
          {editable && marking && (
            <>
              <ExportPanel
                sessionId={sessionId}
                classCode={sheet.session.class_code}
                sessionDate={sheet.session.session_date}
                currentStudentId={null}
                dirty={dirty}
                items={exportItems}
                allOpen={exportOpen === 'cards'}
                onAllOpenChange={(open) => setExportOpen(open ? 'cards' : null)}
              />
              <ClassReportExport
                sessionId={sessionId}
                disabled={dirty}
                open={exportOpen === 'report'}
                onOpenChange={(open) => setExportOpen(open ? 'report' : null)}
              />
            </>
          )}
        </>
      )}
    </div>
  );
}

function StudentCard({
  sheet,
  student,
  draft,
  setDraft,
  onTextBlur,
  editable,
  readOnly,
  homework,
}: {
  sheet: ReviewSheet;
  student: ReviewStudent;
  draft: ReviewDraft;
  setDraft: (next: ReviewDraft, typing?: boolean) => void;
  onTextBlur: () => void;
  editable: boolean;
  readOnly: boolean;
  homework: ReactNode;
}) {
  const present = isPresent(student);
  const note = noteOf(draft, student);

  if (!present)
    return (
      <section aria-label={`Thẻ chấm ${student.full_name}`} className="flex flex-col gap-3">
        <Alert tone="info">
          {student.attendance_code === null
            ? readOnly
              ? 'Em chưa được điểm danh.'
              : 'Em chưa được điểm danh. Điểm danh em này trước khi chấm. Chưa biết em có mặt hay vắng nên chưa chấm được.'
            : student.attendance_code === 'VANG_CO_PHEP'
              ? 'Em vắng có phép: không chấm. Không nhập điểm, không cần nhận xét.'
              : 'Em vắng: không chấm nhận xét.'}
        </Alert>
        {student.attendance_code === null && !readOnly ? (
          <div>
            <ButtonLink to={`/gv/buoi/${sheet.session.session_id}/diem-danh`} variant="primary">
              Điểm danh em này
            </ButtonLink>
          </div>
        ) : student.attendance_code === null ? null : (
          <ul className="flex flex-col gap-1.5">
            {sheet.criteria.map((criterion) => {
              const saved = savedCell(student, criterion.criterion_id);
              const kept = saved.state === 'DA_DANH_GIA' && saved.score !== null;
              return (
                <li
                  key={criterion.criterion_id}
                  className="flex items-center justify-between gap-2 rounded-panel border border-dashed border-border p-2 text-body"
                >
                  <span>{criterion.name}</span>
                  <span className="text-caption text-fg-muted">
                    {kept ? `Giữ, không tính · Mức ${saved.score}` : 'Không chấm'}
                  </span>
                </li>
              );
            })}
          </ul>
        )}
      </section>
    );

  return (
    <section
      aria-label={`Thẻ chấm ${student.full_name}`}
      className="grid gap-4 lg:grid-cols-[minmax(0,7fr)_minmax(0,5fr)]"
    >
      <div className="flex min-w-0 flex-col gap-3 self-start rounded-panel border border-border bg-surface p-3">
        <h2 className="text-h4">Nhận xét</h2>
        <div
          aria-hidden="true"
          className={cn(
            'hidden border-b border-border pb-1 text-caption font-semibold text-fg-muted lg:gap-x-4',
            CRITERION_COLUMNS,
          )}
        >
          <span>Tiêu chí</span>
          <span>Thang điểm</span>
          <span>Biểu hiện</span>
        </div>
        {GROUP_ORDER.map((group) => {
          const items = sheet.criteria.filter((c) => c.group_code === group);
          if (items.length === 0) return null;
          return (
            <fieldset key={group} className="flex flex-col">
              <legend className="mb-1 text-body font-semibold uppercase">
                {GROUP_LABEL[group] ?? group}
              </legend>
              <div className="divide-y divide-border">
                {items.map((criterion) => (
                  <CriterionRow
                    key={criterion.criterion_id}
                    table
                    criterion={criterion}
                    enabled={isEnabled(draft, criterion)}
                    cell={cellOf(draft, student, criterion.criterion_id)}
                    editable={editable}
                    onChange={(cell) =>
                      setDraft(setCell(draft, student.student_id, criterion.criterion_id, cell))
                    }
                    studentName={student.full_name}
                  />
                ))}
              </div>
            </fieldset>
          );
        })}
      </div>
      <div className="flex min-w-0 flex-col gap-3 self-start">
        <section className="flex flex-col gap-2 rounded-panel border border-border bg-surface p-3">
          {/* Một ô chữ gửi phụ huynh; «Định hướng cải thiện» không còn trên màn, dữ liệu cũ giữ nguyên (không gửi đổi). */}
          <TextAreaField
            label="Nhận xét thêm gửi phụ huynh"
            value={note.comment}
            disabled={!editable}
            onBlur={onTextBlur}
            onChange={(event) =>
              setDraft(
                {
                  ...draft,
                  notes: {
                    ...draft.notes,
                    [student.student_id]: { ...note, comment: event.target.value },
                  },
                },
                true,
              )
            }
          />
        </section>
        {homework}
      </div>
    </section>
  );
}

/** Nhãn trạng thái buổi cạnh tiêu đề (như đầu trang Buổi dạy, canvas GV2-01). */
const STATUS_LABEL: Record<string, { text: string; tone: TagTone }> = {
  NHAP: { text: 'Nháp', tone: 'neutral' },
  DA_CHOT: { text: 'Chốt lịch', tone: 'info' },
  DONE: { text: 'Hoàn thành', tone: 'success' },
  HUY: { text: 'Huỷ', tone: 'neutral' },
};

/** «Hạn 03:30 10/12 · Quá hạn» (canvas S07); chưa tải được hạn thì không hiện. */
function DeadlineTag({ sessionId }: { sessionId: string }) {
  const deadline = useSessionOverview(sessionId).data?.deadline_at;
  const [openedAt] = useState(() => Date.now());
  if (!deadline) return null;
  const at = new Date(deadline);
  const late = at.getTime() < openedAt;
  return (
    <Tag tone={late ? 'danger' : 'warning'} icon="clock">
      Hạn {deadlineText(at)}
      {late && ' · Quá hạn'}
    </Tag>
  );
}

/** Tự mở phiếu nhận xét một lần khi vào màn mà phiếu còn trống; lỗi thì hiện nút thử lại (không lặp vô hạn). */
function AutoOpenReview({
  pending,
  failed,
  onOpen,
}: {
  pending: boolean;
  failed: boolean;
  onOpen: () => void;
}) {
  const fired = useRef(false);
  useEffect(() => {
    if (fired.current) return;
    fired.current = true;
    onOpen();
  }, [onOpen]);
  if (failed)
    return (
      <span className="mt-2 block">
        <Button variant="primary" loading={pending} onClick={onOpen}>
          Thử mở lại nhận xét
        </Button>
      </span>
    );
  return pending ? <Spinner /> : null;
}
