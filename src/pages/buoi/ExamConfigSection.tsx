// BUOI-02 khối «Bài kiểm tra» (thẻ 10.5, anh chốt qua Chat 20/12): vận hành nhập Phạm vi kiến thức và Điểm tối đa cho buổi Kiểm tra, kể cả buổi
// giáo viên tự đánh dấu. Ghi bằng app.set_exam_config (quyền Buổi học · Sửa; buổi Nháp hoặc Đã chốt; đã có điểm thì máy chủ chỉ khoá Điểm tối đa, Phạm vi vẫn sửa được). Giáo viên chỉ xem ở S08.
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { errorOf, rpc, useDb } from '../../lib/db';
import { formatNumber } from '../../lib/format';
import { DetailField, DetailSection } from '../../record/Detail';
import { Button } from '../../ui/Button';
import { Alert } from '../../ui/Feedback';
import { TextAreaField, TextField } from '../../ui/Field';
import { useToast } from '../../ui/toastContext';
import { EMPTY_EXAM, examRpcArgs, validateExam } from '../yeu-cau-buoi/examFields';

/** has_scores: buổi đã có em được chấm điểm → khoá ô Điểm tối đa (10.14; máy chủ cũng chặn, mig 908). */
type ExamConfig = { scope_text: string | null; max_score: number | null; has_scores: boolean };

const LOCKED_MAX_HINT = 'Đã có điểm chấm, không đổi được điểm tối đa.';

/** null = buổi không phải Kiểm tra (không hiện khối). */
function useExamConfig(sessionId: string) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['session-exam-config', sessionId],
    retry: false,
    queryFn: async (): Promise<ExamConfig | null> => {
      const app = supabase.schema('app');
      const session = await app
        .from('class_session')
        .select('review_form')
        .eq('id', sessionId)
        .single();
      if (session.error) throw session.error;
      if (session.data.review_form !== 'DIEM') return null;
      const [exam, scored] = await Promise.all([
        app
          .from('session_exam')
          .select('scope_text, max_score')
          .eq('session_id', sessionId)
          .maybeSingle(),
        app
          .from('exam_score')
          .select('session_id', { count: 'exact', head: true })
          .eq('session_id', sessionId)
          .eq('graded', true),
      ]);
      if (exam.error) throw exam.error;
      if (scored.error) throw scored.error;
      return {
        ...(exam.data ?? { scope_text: null, max_score: null }),
        has_scores: (scored.count ?? 0) > 0,
      };
    },
  });
}

export function ExamConfigSection({ sessionId, canEdit }: { sessionId: string; canEdit: boolean }) {
  const supabase = useDb();
  const client = useQueryClient();
  const toast = useToast();
  const query = useExamConfig(sessionId);
  const [draft, setDraft] = useState<{ scope: string; maxScore: string } | null>(null);
  const save = useMutation({
    mutationFn: (v: { scope: string; maxScore: string }) => {
      const a = examRpcArgs({ ...EMPTY_EXAM, ...v });
      return rpc(supabase, 'set_exam_config', {
        p_session_id: sessionId,
        p_scope: a.p_scope,
        p_max_score: a.p_max_score,
        p_mode: a.p_mode,
      });
    },
    onSuccess: async () => {
      await client.invalidateQueries({ queryKey: ['session-exam-config', sessionId] });
      setDraft(null);
      toast({ tone: 'success', title: 'Đã lưu bài kiểm tra' });
    },
  });

  if (query.isError)
    return (
      <div className="mt-6">
        <Alert tone="danger">
          Không tải được thông tin bài kiểm tra. {errorOf(query.error).message}
        </Alert>
      </div>
    );
  const exam = query.data;
  if (!exam) return null;
  const errors = draft && !exam.has_scores ? validateExam({ ...EMPTY_EXAM, ...draft }) : {};
  const max = exam.max_score === null ? '' : formatNumber(Number(exam.max_score));

  return (
    <div className="mt-6 flex flex-col gap-2 md:max-w-xl">
      {draft === null ? (
        <>
          <DetailSection title="Bài kiểm tra">
            <DetailField
              label="Phạm vi kiến thức"
              mode="view"
              value={exam.scope_text ?? 'Chưa nhập'}
            />
            <DetailField label="Điểm tối đa" mode="view" value={max || 'Chưa đặt'} />
          </DetailSection>
          {canEdit && (
            <span>
              <Button
                onClick={() => {
                  save.reset();
                  setDraft({ scope: exam.scope_text ?? '', maxScore: max });
                }}
              >
                Sửa bài kiểm tra
              </Button>
            </span>
          )}
        </>
      ) : (
        <form
          aria-label="Bài kiểm tra"
          className="flex flex-col gap-2"
          onSubmit={(e) => {
            e.preventDefault();
            if (!errors.maxScore) save.mutate(draft);
          }}
        >
          <TextAreaField
            label="Phạm vi kiến thức"
            value={draft.scope}
            onChange={(e) => setDraft({ ...draft, scope: e.target.value })}
          />
          <TextField
            label="Điểm tối đa"
            inputMode="decimal"
            help={exam.has_scores ? LOCKED_MAX_HINT : 'Mặc định 10'}
            disabled={exam.has_scores}
            value={draft.maxScore}
            error={errors.maxScore ?? null}
            onChange={(e) => setDraft({ ...draft, maxScore: e.target.value })}
          />
          {save.isError && <Alert tone="danger">{errorOf(save.error).message}</Alert>}
          <span className="flex gap-2">
            <Button type="submit" variant="primary" loading={save.isPending}>
              Lưu
            </Button>
            <Button variant="ghost" disabled={save.isPending} onClick={() => setDraft(null)}>
              Huỷ
            </Button>
          </span>
        </form>
      )}
    </div>
  );
}
