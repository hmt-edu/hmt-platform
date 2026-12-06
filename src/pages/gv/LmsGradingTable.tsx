// GV-18 Chấm bài nộp, bản máy tính: bảng sửa nhiều em rồi «Lưu cả bảng» (B-1205-01, RS-1205-03 mục 2.8). Điện thoại giữ danh sách thẻ, chấm từng em.
// Máy chủ: app.lms_save_grades (một giao dịch, mỗi dòng đi qua app.lms_save_grade nên giữ nguyên luật R-GV-11, Q5, R-LMS-02, Q6, Q-243).
// Chỉ gửi em đã sửa; một dòng sai thì cả lô không lưu và báo tên em.
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { flushSync } from 'react-dom';
import { Link } from 'react-router';
import { errorOf, rpc, useDb } from '../../lib/db';
import { Button } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { UnsavedGuard } from '../../ui/Dialogs';
import { Alert } from '../../ui/Feedback';
import { INPUT_CLASS } from '../../ui/Field';
import { StickyActionBar } from '../../ui/StickyActionBar';
import { useToast } from '../../ui/toastContext';
import { HOMEWORK_STATUSES, SCORES, needsScore, withStatus, type Draft } from './homework';
import {
  allowedStatusesFor,
  buildBulkItems,
  isTableRowDirty,
  resubmitText,
  tableBase,
  type GradingListRow,
} from './lmsGrading';

export function LmsGradingTable({
  rows,
  classId,
  assignmentId,
}: {
  rows: GradingListRow[];
  classId: string;
  assignmentId: string;
}) {
  const supabase = useDb();
  const toast = useToast();
  const queryClient = useQueryClient();
  const [drafts, setDrafts] = useState<Record<string, Draft>>({});
  const [error, setError] = useState<string | null>(null);
  const draftOf = (r: GradingListRow) => drafts[r.student_id] ?? tableBase(r);
  const dirtyCount = rows.filter((r) => isTableRowDirty(r, draftOf(r))).length;
  const edit = (r: GradingListRow, next: Draft) => {
    setDrafts((d) => ({ ...d, [r.student_id]: next }));
    setError(null);
  };
  const save = useMutation({
    mutationFn: (items: ReturnType<typeof buildBulkItems>['items']) =>
      rpc<{ saved: number }>(supabase, 'lms_save_grades', {
        p_assignment_id: assignmentId,
        p_items: items,
      }),
  });
  async function onSaveAll() {
    const { items, error: problem } = buildBulkItems(rows, drafts);
    if (problem) return setError(problem);
    if (items.length === 0) return;
    try {
      const res = await save.mutateAsync(items);
      flushSync(() => setDrafts({}));
      await queryClient.invalidateQueries({ queryKey: ['gv-lms-grading', assignmentId] });
      await queryClient.invalidateQueries({ queryKey: ['gv-lms-list', classId] });
      await queryClient.invalidateQueries({ queryKey: ['gv-lms-sheet', assignmentId] });
      toast({ tone: 'success', title: `Đã lưu ${res.saved} em` });
    } catch (e) {
      setError(errorOf(e).message);
    }
  }
  return (
    <div className="flex flex-col gap-3">
      <UnsavedGuard
        when={dirtyCount > 0}
        title="Rời màn khi chưa lưu?"
        description="Một số em đã sửa nhưng chưa lưu. Rời màn thì các thay đổi này mất."
      />
      {error !== null && (
        <Alert tone="danger" title="Chưa lưu được.">
          {error}
        </Alert>
      )}
      <div className="overflow-x-auto rounded-control border border-border bg-surface">
        <table className="w-full text-body" aria-label="Bảng chấm bài">
          <thead className="bg-hover text-left text-caption text-fg-muted">
            <tr>
              <th scope="col" className="px-3 py-2 font-semibold">
                Học sinh
              </th>
              <th scope="col" className="px-3 py-2 font-semibold">
                Bài nộp
              </th>
              <th scope="col" className="px-3 py-2 font-semibold">
                Trạng thái BTVN
              </th>
              <th scope="col" className="px-3 py-2 font-semibold">
                Điểm
              </th>
              <th scope="col" className="px-3 py-2 font-semibold">
                Nhận xét
              </th>
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => {
              const d = draftOf(r);
              const dirty = isTableRowDirty(r, d);
              const allowed = allowedStatusesFor(r);
              // Trạng thái đã lưu nằm ngoài danh sách được chọn (đổi nộp bài sau khi chấm) vẫn hiện, để không làm mất chữ.
              const options = HOMEWORK_STATUSES.filter(
                (s) => allowed.includes(s.code) || s.code === d.status,
              );
              return (
                <tr key={r.student_id} className={dirty ? 'bg-selected' : undefined}>
                  <th scope="row" className="px-3 py-2 text-left font-semibold">
                    <Link
                      className="text-link underline"
                      to={`/gv/lop/${classId}/bai-giao/${assignmentId}/cham/${r.student_id}`}
                    >
                      {r.full_name}
                    </Link>
                    {dirty && <span className="ml-2 text-caption text-fg-muted">Chưa lưu</span>}
                  </th>
                  <td className="px-3 py-2">
                    <span className="flex flex-wrap items-center gap-1">
                      <Tag tone={r.submit_state === 'DA_NOP' ? 'info' : 'neutral'}>
                        {r.submit_state === 'DA_NOP' ? 'Đã nộp' : 'Chưa nộp'}
                      </Tag>
                      {r.is_late && <Tag tone="warning">Nộp muộn</Tag>}
                      {resubmitText(r.attempt_count) && <Tag>{resubmitText(r.attempt_count)}</Tag>}
                    </span>
                  </td>
                  <td className="px-3 py-2">
                    <select
                      aria-label={`Trạng thái BTVN của ${r.full_name}`}
                      className={INPUT_CLASS}
                      value={d.status ?? ''}
                      onChange={(e) => {
                        const code = options.find((s) => s.code === e.target.value)?.code;
                        edit(r, code ? withStatus(d, code) : { ...d, status: null, score: null });
                      }}
                    >
                      <option value="">Chưa chấm</option>
                      {options.map((s) => (
                        <option key={s.code} value={s.code}>
                          {s.label}
                        </option>
                      ))}
                    </select>
                  </td>
                  <td className="px-3 py-2">
                    <select
                      aria-label={`Điểm của ${r.full_name}`}
                      className={INPUT_CLASS}
                      disabled={!needsScore(d.status)}
                      value={d.score ?? ''}
                      onChange={(e) =>
                        edit(r, {
                          ...d,
                          score: e.target.value === '' ? null : Number(e.target.value),
                        })
                      }
                    >
                      <option value="">{needsScore(d.status) ? 'Chọn điểm' : '—'}</option>
                      {SCORES.map((n) => (
                        <option key={n} value={n}>
                          {n}
                        </option>
                      ))}
                    </select>
                  </td>
                  <td className="px-3 py-2">
                    <input
                      aria-label={`Nhận xét của ${r.full_name}`}
                      className={INPUT_CLASS}
                      value={d.note}
                      onChange={(e) => edit(r, { ...d, note: e.target.value })}
                    />
                  </td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>
      <StickyActionBar>
        <span className="text-caption text-fg-muted" aria-live="polite">
          {dirtyCount === 0 ? 'Chưa sửa em nào.' : `Đã sửa ${dirtyCount} em, chưa lưu.`}
        </span>
        <Button
          variant="secondary"
          disabled={dirtyCount === 0 || save.isPending}
          onClick={() => {
            setDrafts({});
            setError(null);
          }}
        >
          Bỏ thay đổi
        </Button>
        <Button
          variant="primary"
          loading={save.isPending}
          disabled={dirtyCount === 0}
          onClick={() => void onSaveAll()}
        >
          Lưu cả bảng
        </Button>
      </StickyActionBar>
    </div>
  );
}
