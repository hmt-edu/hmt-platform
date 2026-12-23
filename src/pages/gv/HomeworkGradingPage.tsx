import { useState, type KeyboardEvent } from 'react';
import { useParams } from 'react-router';
import { Button, ButtonLink } from '../../ui/Button';
import { SessionHeader } from './SessionHeader';
import { SessionStepBar } from './SessionStepBar';
import { Tag } from '../../ui/Data';
import { UnsavedGuard } from '../../ui/Dialogs';
import { INPUT_CLASS } from '../../ui/Field';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { useToast } from '../../ui/toastContext';
import { errorOf, FORBIDDEN_CODE } from '../../lib/db';
import { cn } from '../../ui/cn';
import { Icon } from '../../ui/icons';
import { formatDate } from '../../lib/format';
import {
  anyDirty,
  CONFLICT_CODE,
  countByStatus,
  countGraded,
  draftError,
  HOMEWORK_STATUSES,
  initialDraft,
  isGradingEditable,
  LATE_STATUSES,
  needsScore,
  withStatus,
  type Draft,
  type GradingRow,
  type GradingSheet,
  type HomeworkStatus,
  type LateItem,
} from './homework';
import { useGradingSheet, useSaveGrading, useUpdateLate } from './useHomework';
import { useSessionOverview } from './useSessionContent';
import { BackToSessionButton } from './BackToSessionButton';
import { ChoiceButton } from './ChoiceButton';
import { ScoreBoxLocked, ScorePicker } from './ScorePicker';
import { readyHomeworkItems } from './reviewHomework';
import { GvStepFooter } from './GvStepFooter';
import { useHomeworkScale } from './useHomeworkScale';
import { EmptySessionNotice } from './EmptySessionNotice';
import { useEmptySessionNotice } from './useEmptySessionNotice';
import { formatDayComma } from './todayLogic';
import { TEXT_SAVE_DELAY_MS, useAutoSave } from './useAutoSave';

/**
 * GV-08 · Chấm BTVN buổi trước. Mỗi em có mặt một trong 5 trạng thái; điểm (thang theo Cài đặt) chỉ cho Đã chấm và Làm chưa xong. Tự lưu (Chat 09/12 00:45):
 * chọn trạng thái, điểm thì lưu ngay em đã chọn đủ; ghi chú lưu khi rời ô hoặc ngừng gõ. Bài Nộp sau chọn đủ thì cập nhật ngay.
 * Em vắng buổi giao bài: đặt sẵn Không áp dụng. Em vắng buổi này: không bắt buộc, bài vào Nộp sau, cập nhật ngay trên màn này (R-GV-11).
 * Hai người cùng sửa một ô: máy chủ từ chối lưu và báo «người khác» (không nêu tên, Chat duyệt 10/11).
 */
export function HomeworkGradingPage() {
  const { sessionId } = useParams();
  const query = useGradingSheet(sessionId);
  // Bản nháp giữ lại qua lần tải lại sau xung đột («Giữ của tôi»).
  const [carry, setCarry] = useState<Record<string, Draft>>({});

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
        title={forbidden ? 'Bạn không xem được buổi này' : 'Không mở được màn chấm BTVN'}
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
  // Mig 888 (anh Trường 00:17 16/12): màn chấm liệt kê CẢ LỚP theo buổi giao bài, em vắng hôm nay nằm trong danh sách kèm nhãn
  // «Vắng hôm nay» (đặt sẵn Nộp sau), nên không còn khối «Em vắng buổi này» riêng. Máy chủ cũ chưa có class_students thì giữ như trước.
  const roster = query.data.class_students;
  const prevId = query.data.prev?.session_id;
  const sheet = roster
    ? {
        ...query.data,
        students: roster,
        absent_now: [],
        // Em vắng hôm nay của chính bài này đã chấm ngay trong danh sách cả lớp: không lặp ở mục Bài Nộp sau.
        late: query.data.late.filter(
          (l) =>
            l.assigned_session_id !== prevId || !roster.some((r) => r.student_id === l.student_id),
        ),
      }
    : query.data;
  // Tự lưu: KHÔNG dựng lại form sau mỗi lần lưu (mất «Đã lưu», mất ô đang chọn dở của em khác). Bản nháp khớp bản máy chủ thì tự
  // hết «đã đổi»; phiên bản mới của từng dòng lấy từ dữ liệu tải lại khi gửi lần sau.
  return (
    <GradingForm
      key={sheet.session.session_id}
      sheet={sheet}
      carried={carry}
      reload={(keep) => {
        setCarry(keep);
        return query.refetch().then(() => undefined);
      }}
    />
  );
}

function GradingForm({
  sheet,
  carried,
  reload,
}: {
  sheet: GradingSheet;
  carried: Record<string, Draft>;
  reload: (keep: Record<string, Draft>) => Promise<void>;
}) {
  const sessionId = sheet.session.session_id;
  const save = useSaveGrading(sessionId);
  // Buổi Kiểm tra: bước 3 ghi «Chấm điểm» (đã có trong bộ nhớ đệm của đầu thẻ).
  const exam = useSessionOverview(sessionId).data?.review_form === 'DIEM';
  const [drafts, setDrafts] = useState<Record<string, Draft>>(carried);
  const [saveError, setSaveError] = useState<{ code: string; message: string } | null>(null);
  const editable = isGradingEditable(sheet.session.status_code);
  const canGrade = sheet.state === 'CAN_CHAM';
  // Chỉ gửi em đã chọn đủ (trạng thái, điểm nếu cần); em đang chọn dở chờ, không chặn em khác.
  const items = readyHomeworkItems(sheet.students, drafts);
  // Thang điểm BTVN lấy từ Cài đặt (mig 875) cho tiêu đề «Điểm (thang n)», không viết cứng.
  const scale = useHomeworkScale();
  // «Đã chấm n/N»: trạng thái chốt của cả lớp (mig 892), đếm trên bản nháp để đổi ngay khi chọn; sau khi lưu trùng số `graded` của máy chủ.
  const gradedCount = countGraded(sheet.students, drafts);
  const gradedTotal = sheet.students.length;
  const gradedDone = gradedTotal > 0 && gradedCount === gradedTotal;
  const conflict = saveError?.code === CONFLICT_CODE;
  // Buổi không còn em nào (Chat 10:26 15/12): nói rõ vì sao, không hiện chip «Đã chấm 0/0» xanh như đã xong, khoá đánh dấu xong.
  const empty = useEmptySessionNotice(sessionId, sheet.students.length === 0);
  const auto = useAutoSave({
    enabled: editable && canGrade && !conflict,
    signature: items.length > 0 ? JSON.stringify(items) : '',
    run: async () => {
      setSaveError(null);
      try {
        await save.mutateAsync(items);
      } catch (error) {
        setSaveError(errorOf(error));
        throw error;
      }
    },
  });
  // Còn em đổi mà chưa lưu được (chọn dở, đang chờ, lỗi).
  const dirty = anyDirty(sheet.students, drafts) && (items.length > 0 ? auto.pending : true);

  function draftOf(row: GradingRow): Draft {
    return drafts[row.student_id] ?? initialDraft(row);
  }
  /** Bấm trạng thái, điểm: lưu ngay; gõ ghi chú: chờ ngừng gõ. */
  function setDraft(row: GradingRow, next: Draft, typing = false) {
    setDrafts((current) => ({ ...current, [row.student_id]: next }));
    auto.schedule(typing ? TEXT_SAVE_DELAY_MS : 0);
  }

  // «Giữ của tôi»: tải bản mới của máy chủ (phiên bản mới), giữ nguyên bản nháp đang có rồi tự lưu lại lên bản mới.
  async function keepMine() {
    setSaveError(null);
    await reload(drafts);
    auto.schedule(0);
  }

  function onKey(row: GradingRow, event: KeyboardEvent<HTMLLIElement>) {
    if (!editable || (event.target as HTMLElement).tagName === 'INPUT') return;
    const index = Number(event.key) - 1;
    const choice = HOMEWORK_STATUSES[index];
    if (choice) setDraft(row, withStatus(draftOf(row), choice.code));
  }

  // Bài Nộp sau chờ cập nhật nằm CÙNG khung cuộn với bảng chấm (Chat 20:21 17/12, lệch A): không ép bảng còn 128px.
  const lateSection =
    sheet.late.length > 0 ? (
      <section aria-labelledby="gv08-late" className="flex flex-col gap-2">
        <h2 id="gv08-late" className="text-h4">
          Bài Nộp sau chờ cập nhật · {sheet.late.length}
        </h2>
        <p className="text-caption text-fg-muted">Cập nhật ở đây, không mở lại buổi cũ.</p>
        <ul className="flex flex-col gap-2">
          {sheet.late.map((item) => (
            <LateRow
              key={`${item.assigned_session_id}:${item.student_id}`}
              item={item}
              sessionId={sessionId}
            />
          ))}
        </ul>
      </section>
    ) : null;

  // L16: laptop cao đúng bằng phần còn lại của cửa sổ (trừ thanh trên và đệm của khung); vùng danh sách em lấp chỗ trống và cuộn trong khung.
  return (
    <div className="flex w-full flex-1 flex-col gap-3 p-4 lg:p-0 lg:h-[calc(100dvh-var(--topbar-height)-2.5rem)] lg:flex-none short:gap-2">
      <UnsavedGuard
        when={dirty && !auto.onlySaving}
        title="Rời trang khi còn phần chưa lưu?"
        description="Có em chọn dở hoặc chưa lưu được. Rời trang thì các thay đổi này sẽ mất."
      />
      <SessionHeader
        sessionId={sessionId}
        heading={`${sheet.session.session_no ? `Buổi ${sheet.session.session_no} · ` : ''}Chấm BTVN buổi trước`}
        session={sheet.session}
        badge={
          canGrade &&
          !empty && (
            // Xanh «xong» chỉ khi có em và đã chấm đủ; mẫu số 0 không phải là xong (Chat 10:26 15/12).
            <Tag
              pill
              tone={gradedDone ? 'success' : 'warning'}
              icon={gradedDone ? 'check' : undefined}
            >
              Đã chấm {gradedCount}/{gradedTotal}
            </Tag>
          )
        }
      />
      <SessionStepBar sessionId={sessionId} current={4} exam={exam} />

      {empty && (
        <>
          <EmptySessionNotice notice={empty} />
          <GvStepFooter
            prevPath="cham-nhan-xet"
            sessionId={sessionId}
            status={auto.status}
            flush={auto.flush}
            unsaved={dirty}
            canComplete={sheet.session.status_code === 'DA_CHOT'}
            hint={empty.title}
            blocked={empty.title}
          />
        </>
      )}
      {!empty && sheet.state === 'DAU_LOP' && (
        <StateView kind="empty" title="Buổi đầu của lớp">
          Lớp chưa có buổi trước nên không có BTVN để chấm. Bước này tự bỏ qua, không chặn Hoàn
          thành và không chặn dấu thời hạn.
          <span className="mt-2 block">
            <BackToSessionButton
              sessionId={sessionId}
              canComplete={sheet.session.status_code === 'DA_CHOT'}
            />
          </span>
        </StateView>
      )}
      {!empty && sheet.state === 'KHONG_GIAO' && (
        <StateView kind="empty" title="Buổi trước không giao BTVN">
          Không có bài để chấm. Bước này tự bỏ qua, không chặn Hoàn thành.
          <span className="mt-2 block">
            <BackToSessionButton
              sessionId={sessionId}
              canComplete={sheet.session.status_code === 'DA_CHOT'}
            />
          </span>
        </StateView>
      )}

      {!empty && canGrade && sheet.prev && (
        <>
          <section
            aria-label="BTVN buổi trước"
            className="flex flex-wrap items-center gap-x-4 gap-y-2 rounded-panel border border-brand-100 bg-brand-50 shadow-panel px-4 py-3"
          >
            <span
              aria-hidden="true"
              className="flex size-10 shrink-0 items-center justify-center rounded-box bg-surface text-brand-700"
            >
              <Icon name="home" />
            </span>
            <div className="min-w-0 flex-1">
              {/* Artifact S09: ngày có thứ, «(Thứ Bảy, 05/12)». */}
              <p className="text-caption text-fg-muted">
                BTVN giao ở buổi {sheet.prev.session_no ?? ''} (
                {formatDayComma(sheet.prev.session_date)})
              </p>
              <p className="text-body-lg font-semibold">{sheet.prev.homework_text}</p>
            </div>
            <ul aria-label="Số em theo tình trạng" className="flex flex-wrap gap-2">
              {HOMEWORK_STATUSES.map((st) => (
                <li key={st.code}>
                  <Tag pill tone={STATUS_TONE[st.code]} icon={STATUS_ICON[st.code]}>
                    {st.label} {countByStatus(sheet.students, drafts, st.code)}
                  </Tag>
                </li>
              ))}
            </ul>
          </section>
          {!editable && (
            <Alert tone="info">
              Buổi này đã Hoàn thành hoặc chưa chốt lịch nên chỉ xem. Bài Nộp sau vẫn cập nhật được
              ở dưới.
            </Alert>
          )}
          {saveError && (
            <Alert
              tone={conflict ? 'warning' : 'danger'}
              title={conflict ? 'Có ô vừa được người khác sửa' : undefined}
            >
              {saveError.message}{' '}
              {conflict ? (
                <span className="inline-flex flex-wrap gap-2">
                  <Button size="sm" variant="primary" onClick={() => void keepMine()}>
                    Giữ của tôi
                  </Button>
                  <Button
                    size="sm"
                    onClick={() => {
                      setSaveError(null);
                      setDrafts({});
                      void reload({});
                    }}
                  >
                    Lấy của người khác
                  </Button>
                </span>
              ) : (
                <Button size="sm" onClick={() => void auto.flush()}>
                  Thử lại
                </Button>
              )}
            </Alert>
          )}

          {/* L16: danh sách em, em vắng và ghi chú cuộn trong khung ở laptop thấp (1366x768) để thanh «Về buổi dạy» luôn thấy. */}
          <div
            role="region"
            aria-label="Danh sách chấm BTVN"
            tabIndex={0}
            // Artifact S09: laptop là MỘT thẻ bảng kéo tới chân màn kể cả khi lớp ít em; điện thoại mỗi em một thẻ.
            className="focus-ring relative flex flex-col gap-3 lg:min-h-32 lg:flex-1 lg:overflow-y-auto lg:rounded-panel lg:border lg:border-[var(--gv-cool-100)] lg:bg-surface lg:shadow-panel"
          >
            {/* Artifact S09 (Chat 12:18 15/12): không có dòng «Học sinh có mặt · n» / «Có trạng thái n/N» trên bảng. */}
            <section aria-label="Học sinh có mặt" className="flex flex-col gap-2">
              {sheet.students.length === 0 && (
                <p className="text-caption text-fg-muted">Chưa có danh sách lớp để chấm.</p>
              )}
              {/* Canvas S09: laptop là bảng (cùng ROW cho đầu bảng và từng dòng), điện thoại mỗi em một thẻ. */}
              <div
                aria-hidden="true"
                className={cn(
                  'sticky top-0 z-[2] hidden bg-info-subtle px-4 py-2.5 text-caption font-semibold',
                  ROW,
                )}
              >
                <span>#</span>
                <span>Học sinh</span>
                <span>Tình trạng BTVN</span>
                <span className="text-center">{scale ? `Điểm (thang ${scale.max})` : 'Điểm'}</span>
                <span className="pl-2.5">Ghi chú</span>
              </div>
              <ul className="flex flex-col gap-2 lg:-mt-2 lg:gap-0">
                {sheet.students.map((row, no) => {
                  const draft = draftOf(row);
                  const error = drafts[row.student_id] ? draftError(draft) : null;
                  return (
                    <li
                      key={row.student_id}
                      onKeyDown={(event) => onKey(row, event)}
                      className={cn(
                        'flex flex-col gap-2 rounded-panel border border-border bg-surface p-3',
                        'lg:rounded-none lg:border-x-0 lg:border-t-0 lg:border-b-[var(--gv-cool-100)] lg:px-4 lg:py-2',
                        ROW,
                      )}
                    >
                      <span aria-hidden="true" className="hidden text-fg-muted tabular lg:block">
                        {no + 1}
                      </span>
                      <div className="flex flex-wrap items-center gap-2">
                        <span className="text-body font-medium">{row.full_name}</span>
                        {row.absent_at_assignment && (
                          <span className="rounded-full border border-border px-2 py-0.5 text-caption">
                            Vắng buổi giao bài
                          </span>
                        )}
                        {row.absent_today && !row.absent_at_assignment && (
                          <span className="rounded-full border border-border px-2 py-0.5 text-caption">
                            Vắng hôm nay
                          </span>
                        )}
                      </div>
                      {row.absent_at_assignment && (
                        <p className="text-caption text-fg-muted lg:order-last lg:col-span-full">
                          Em vắng buổi giao bài (Buổi {sheet.prev?.session_no ?? ''},{' '}
                          {sheet.prev ? formatDate(sheet.prev.session_date) : ''}): đặt sẵn Không áp
                          dụng, không tính vào tỉ lệ làm bài. Bạn đổi được nếu em vẫn làm bài.
                        </p>
                      )}
                      <StatusButtons
                        name={row.full_name}
                        value={draft.status}
                        options={HOMEWORK_STATUSES}
                        disabled={!editable}
                        onPick={(code) => setDraft(row, withStatus(draft, code))}
                      />
                      {needsScore(draft.status) ? (
                        <ScoreButtons
                          inTable
                          name={row.full_name}
                          value={draft.score}
                          status={draft.status}
                          disabled={!editable}
                          onPick={(score) => setDraft(row, { ...draft, score })}
                        />
                      ) : (
                        <span className="hidden justify-center lg:flex">
                          <ScoreBoxLocked reason={NO_SCORE_REASON} />
                        </span>
                      )}
                      <input
                        aria-label={`Ghi chú cho ${row.full_name}`}
                        className={cn(INPUT_CLASS, NOTE_CLASS)}
                        placeholder={editable ? 'Thêm ghi chú…' : undefined}
                        value={draft.note}
                        disabled={!editable}
                        onBlur={() => void auto.flush()}
                        onChange={(event) =>
                          setDraft(row, { ...draft, note: event.target.value }, true)
                        }
                      />
                      {error && (
                        <p
                          role="alert"
                          className="text-caption text-danger lg:order-last lg:col-span-full"
                        >
                          {error}
                        </p>
                      )}
                    </li>
                  );
                })}
              </ul>
            </section>

            {sheet.absent_now.length > 0 && (
              <section
                aria-labelledby="gv08-absent"
                className="flex flex-col gap-2 lg:px-4 lg:pb-4"
              >
                <h2 id="gv08-absent" className="text-h4">
                  Em vắng buổi này · {sheet.absent_now.length}
                </h2>
                <p className="text-caption text-fg-muted">
                  Không phải chấm ở buổi này. Bài của em vào mục Bài Nộp sau chờ cập nhật; khi em
                  nộp bài, chấm ở đó.
                </p>
                <ul className="flex flex-col gap-1">
                  {sheet.absent_now.map((a) => (
                    <li
                      key={a.student_id}
                      className="rounded-panel border border-border p-3 text-body"
                    >
                      {a.full_name}{' '}
                      <span className="text-caption text-fg-muted">
                        · {a.attendance_name ?? 'Vắng'}
                      </span>
                    </li>
                  ))}
                </ul>
              </section>
            )}
            {lateSection && <div className="lg:px-4 lg:pb-4">{lateSection}</div>}
          </div>
        </>
      )}

      {/* Màn không có bảng chấm (trống, đầu lớp, không giao): bài Nộp sau vẫn hiện riêng. */}
      {!(!empty && canGrade && sheet.prev) && lateSection}

      {/* Artifact S09 (Ra soát 01:13 16/12, Chat chốt lại): chân bên phải chỉ «Đã lưu tự động ✓» · «Về Buổi dạy» · «Đánh dấu đã xong»;
          không «Quay lại», không «Lưu nháp». */}
      {!empty && canGrade && (
        <GvStepFooter
          sessionId={sessionId}
          status={auto.status}
          flush={auto.flush}
          unsaved={dirty}
          canComplete={sheet.session.status_code === 'DA_CHOT'}
          showDraft={false}
          backAtEnd
          autoLabel
        />
      )}
    </div>
  );
}

function StatusButtons({
  name,
  value,
  options,
  disabled,
  onPick,
}: {
  name: string;
  value: HomeworkStatus | null;
  options: { code: HomeworkStatus; label: string }[];
  disabled: boolean;
  onPick: (code: HomeworkStatus) => void;
}) {
  return (
    <div
      role="group"
      aria-label={`Trạng thái BTVN của ${name}`}
      className="grid grid-cols-2 gap-1.5 sm:flex sm:flex-wrap lg:flex-nowrap"
    >
      {options.map((option, index) => (
        <ChoiceButton
          key={option.code}
          // Canvas S09: laptop là năm nút biểu tượng một hàng; tên đầy đủ ở aria-label và khi rê chuột.
          // Nút đang chọn tô theo trạng thái (RS-511 L8).
          tone="none"
          className={cn(
            'h-11 gap-1 sm:h-control-sm lg:h-9 lg:w-9 lg:px-0',
            // Artifact S09: nút vuông viền nhạt, nền trắng kể cả khi buổi chỉ xem.
            value !== option.code && 'lg:border-border lg:bg-surface',
            PICKED[option.code],
          )}
          aria-label={option.label}
          title={`${option.label} (phím ${index + 1})`}
          selected={value === option.code}
          disabled={disabled}
          onClick={() => onPick(option.code)}
        >
          <Icon
            name={STATUS_ICON[option.code]}
            size={16}
            className={value === option.code ? undefined : ICON_TINT[option.code]}
          />
          <span className="lg:hidden">{option.label}</span>
        </ChoiceButton>
      ))}
    </div>
  );
}

/** Artifact S09: số điểm tô theo tình trạng (màu của chính nút tình trạng đó). */
const SCORE_TONE: Record<string, 'success' | 'warning'> = {
  DA_CHAM: 'success',
  LAM_CHUA_XONG: 'warning',
};
/** Chữ rê chuột ở ô điểm khoá (artifact S09). */
const NO_SCORE_REASON = 'Chỉ nhập điểm khi Đã chấm hoặc Làm chưa xong';

function ScoreButtons({
  inTable = false,
  name,
  value,
  status,
  disabled,
  onPick,
}: {
  /** Trong bảng laptop: cột đã ghi «Điểm» nên ẩn nhãn (canvas S09). */
  inTable?: boolean;
  name: string;
  value: number | null;
  /** Tình trạng bài: tô màu số (artifact S09: Đã chấm xanh lá, Làm chưa xong cam). */
  status: HomeworkStatus | null;
  disabled: boolean;
  onPick: (score: number) => void;
}) {
  return (
    <div
      className={cn(
        'flex flex-wrap items-center gap-1.5',
        inTable && 'lg:flex-nowrap lg:justify-center',
      )}
    >
      <span className={cn('text-caption text-fg-muted', inTable && 'lg:sr-only')}>Điểm</span>
      {/* R-GV-11 (14/12/2026, mig 875): điểm thang và bước lấy từ Cài đặt, chọn trong danh sách. */}
      <ScorePicker
        label={`Điểm của ${name}`}
        value={value}
        disabled={disabled}
        box={inTable}
        tone={inTable ? SCORE_TONE[status ?? ''] : undefined}
        onChange={(score) => score !== null && onPick(score)}
      />
    </div>
  );
}

function LateRow({ item, sessionId }: { item: LateItem; sessionId: string }) {
  const toast = useToast();
  const update = useUpdateLate(sessionId);
  const [status, setStatus] = useState<HomeworkStatus | null>(null);
  const [score, setScore] = useState<number | null>(null);
  const [error, setError] = useState<string | null>(null);
  const invalid = status === null || (needsScore(status) && score === null);

  /** Chọn đủ (trạng thái, điểm nếu cần) thì cập nhật ngay (tự lưu, Chat 09/12 00:45). */
  function submit(nextStatus: HomeworkStatus | null, nextScore: number | null) {
    if (nextStatus === null || (needsScore(nextStatus) && nextScore === null)) return;
    setError(null);
    update.mutate(
      {
        assignedSessionId: item.assigned_session_id,
        studentId: item.student_id,
        status: nextStatus,
        score: needsScore(nextStatus) ? nextScore : null,
        version: item.version,
      },
      {
        onSuccess: () => toast({ tone: 'success', title: 'Đã cập nhật bài Nộp sau' }),
        onError: (e) => setError(errorOf(e).message),
      },
    );
  }

  return (
    <li className="flex flex-col gap-2 rounded-panel border border-border p-3">
      <div className="flex flex-wrap items-center gap-2">
        <span className="text-body font-medium">{item.full_name}</span>
        <span className="text-caption text-fg-muted">
          BTVN Buổi {item.session_no ?? ''} ({formatDate(item.session_date)})
        </span>
        {item.inferred && (
          <span className="rounded-full border border-border px-2 py-0.5 text-caption">
            Vắng buổi chấm
          </span>
        )}
      </div>
      <StatusButtons
        name={item.full_name}
        value={status}
        options={LATE_STATUSES}
        disabled={update.isPending}
        onPick={(code) => {
          setStatus(code);
          const nextScore = needsScore(code) ? score : null;
          setScore(nextScore);
          submit(code, nextScore);
        }}
      />
      {needsScore(status) && (
        <ScoreButtons
          name={item.full_name}
          value={score}
          status={status}
          disabled={update.isPending}
          onPick={(value) => {
            setScore(value);
            submit(status, value);
          }}
        />
      )}
      {invalid && status !== null && (
        <p className="text-caption text-fg-muted">Chọn điểm để cập nhật.</p>
      )}

      {error && (
        <p role="alert" className="text-caption text-danger">
          {error}
        </p>
      )}
    </li>
  );
}

const STATUS_ICON = {
  DA_CHAM: 'check',
  LAM_CHUA_XONG: 'clock',
  // Artifact S09 (Chat 12:18 15/12): Không làm ⊗, Không áp dụng ⊖.
  KHONG_LAM: 'cancelled',
  NOP_SAU: 'file',
  KHONG_AP_DUNG: 'minusCircle',
} as const;

const STATUS_TONE = {
  DA_CHAM: 'success',
  LAM_CHUA_XONG: 'warning',
  KHONG_LAM: 'danger',
  NOP_SAU: 'info',
  KHONG_AP_DUNG: 'neutral',
} as const;

// Biểu tượng nút chưa chọn có màu riêng theo trạng thái (artifact S09: xanh, vàng, đỏ, xanh dương, xám).
const ICON_TINT = {
  DA_CHAM: 'text-success-solid',
  LAM_CHUA_XONG: 'text-on-warning-subtle',
  KHONG_LAM: 'text-danger-solid',
  NOP_SAU: 'text-info-solid',
  KHONG_AP_DUNG: 'text-neutral-500',
} as const;

const PICKED = {
  DA_CHAM:
    'aria-pressed:border-success-solid aria-pressed:bg-success-solid aria-pressed:text-neutral-0',
  LAM_CHUA_XONG:
    'aria-pressed:border-warning-solid aria-pressed:bg-warning-solid aria-pressed:text-fg',
  KHONG_LAM:
    'aria-pressed:border-danger-solid aria-pressed:bg-danger-solid aria-pressed:text-neutral-0',
  NOP_SAU: 'aria-pressed:border-info-solid aria-pressed:bg-info-solid aria-pressed:text-neutral-0',
  KHONG_AP_DUNG:
    'aria-pressed:border-neutral-600 aria-pressed:bg-neutral-600 aria-pressed:text-neutral-0',
} as const;

/** Artifact S09: ô ghi chú trong bảng laptop không viền, không nền; rê chuột hoặc bấm vào mới hiện khung. */
const NOTE_CLASS =
  'lg:border-transparent lg:bg-transparent lg:hover:border-border-strong lg:focus-visible:border-focus lg:disabled:border-transparent lg:disabled:bg-transparent lg:disabled:text-fg';

const ROW =
  'lg:grid lg:grid-cols-[2rem_minmax(9rem,14rem)_14rem_9rem_minmax(8rem,1fr)] lg:items-center lg:gap-3';
