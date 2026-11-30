// Khối «Thiết lập chung» của màn Buổi dạy (khung GV2-01): nội dung buổi, BTVN giao mới, nhận xét chung cả lớp. Áp cho cả lớp.
import { Button } from '../../ui/Button';
import { INPUT_CLASS, TextAreaField } from '../../ui/Field';
import { Alert } from '../../ui/Feedback';
import { EXAM_FORM, type SessionOverview } from './sessionContent';
import type { ContentDraft } from './useContentDraft';

export function SessionSetupSection({
  overview,
  content,
}: {
  overview: SessionOverview;
  content: ContentDraft;
}) {
  const { editable, lines, tried, blocker, saveError, conflict } = content;
  const isExam = overview.review_form === EXAM_FORM;
  return (
    <section
      id="thiet-lap-chung"
      aria-labelledby="gv2-setup"
      className="rounded-lg border border-border bg-surface"
    >
      <div className="flex flex-wrap items-baseline gap-x-3 border-b border-border px-4 py-3">
        <h2 id="gv2-setup" className="text-h4">
          Thiết lập chung
        </h2>
        <span className="text-caption text-fg-muted">Áp dụng cho cả lớp</span>
      </div>
      <div className="flex flex-col gap-3 p-4">
        {saveError && (
          <Alert tone={conflict ? 'warning' : 'danger'}>
            {saveError.message}{' '}
            {conflict ? (
              <Button size="sm" onClick={() => content.setConflictOpen(true)}>
                Chọn bản
              </Button>
            ) : (
              <Button size="sm" onClick={() => void content.submit()}>
                Thử lại
              </Button>
            )}
          </Alert>
        )}
        <div className="grid gap-4 lg:grid-cols-3">
          <fieldset className="flex min-w-0 flex-col gap-2">
            <legend className="mb-1 text-caption font-semibold">
              Nội dung buổi{isExam ? ' (Tuỳ chọn)' : ' *'}
            </legend>
            <ul className="flex flex-col gap-2">
              {lines.map((line, index) => (
                <li key={index} className="flex items-center gap-2">
                  <span aria-hidden="true" className="w-4 text-right text-caption text-fg-muted">
                    {index + 1}
                  </span>
                  <input
                    aria-label={`Dòng nội dung ${index + 1}`}
                    aria-invalid={tried && blocker !== null && index === 0 ? true : undefined}
                    className={INPUT_CLASS}
                    value={line}
                    disabled={!editable}
                    onChange={(event) => content.setLine(index, event.target.value)}
                  />
                  {editable && lines.length > 1 && (
                    <Button
                      size="sm"
                      variant="text"
                      aria-label={`Xoá dòng ${index + 1}`}
                      onClick={() => content.removeLine(index)}
                    >
                      Xoá
                    </Button>
                  )}
                </li>
              ))}
            </ul>
            {tried && blocker && (
              <p role="alert" className="text-caption text-danger">
                {blocker}
              </p>
            )}
            {editable && (
              <div>
                <Button variant="text" icon="plus" onClick={() => content.addLine()}>
                  Thêm dòng
                </Button>
              </div>
            )}
            <p className="text-caption text-fg-muted">
              {isExam
                ? 'Buổi Kiểm tra không bắt buộc nội dung buổi, nhập hay không đều được.'
                : 'Mỗi dòng một nội dung đã dạy. Cần ít nhất 1 dòng.'}
            </p>
          </fieldset>
          <TextAreaField
            label="BTVN giao mới"
            help="Để trống nếu buổi này không giao BTVN."
            value={content.homework}
            disabled={!editable}
            onChange={(event) => content.setHomework(event.target.value)}
          />
          <TextAreaField
            label="Nhận xét chung cả lớp"
            help="Không bắt buộc. Dùng cho báo cáo lớp."
            value={content.comment}
            disabled={!editable}
            onChange={(event) => content.setComment(event.target.value)}
          />
        </div>
      </div>
    </section>
  );
}
