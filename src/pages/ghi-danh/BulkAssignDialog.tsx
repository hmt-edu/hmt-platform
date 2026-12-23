// Hộp «Xếp n em vào lớp» (Soi UX LOP-03 dòng 129, khung SOI2_LOP03_hop_co_em_loi): mở từ thanh «Đã chọn n em» ở «Xếp thêm» của một lớp.
// Chọn một ngày vào lớp (buổi sắp tới của lớp, app.class_assign_dates), máy chủ xem trước từng em (app.class_assign_precheck, chỉ đọc),
// rồi chỉ xếp những em «Xếp được» bằng app.assign_enrollments_to_classes (một lần gọi, máy chủ kiểm lại). Em lỗi vẫn ở danh sách chờ.
// Trang gắn hộp chỉ khi mở nên ngày chọn và lỗi tự về trống mỗi lần mở.
import { useMemo, useState } from 'react';
import { errorOf, useDb } from '../../lib/db';
import { Tag } from '../../ui/Data';
import { FormDialog } from '../../ui/Dialogs';
import { Alert, Spinner } from '../../ui/Feedback';
import { LineTable } from '../../ui/LineTable';
import { Select } from '../../ui/Overlays';
import { assignableIds, precheckLabel, precheckReason } from './bulkAssignLogic';
import { upcomingLabel } from './enrollLogic';
import {
  assignEnrollments,
  useAssignPrecheck,
  useClassAssignDates,
  type AssignPrecheck,
} from './useEnrollmentData';

export type BulkAssignPick = { id: string; studentName: string };

export function BulkAssignDialog({
  classId,
  picks,
  open,
  onClose,
  onDone,
}: {
  classId: string;
  picks: BulkAssignPick[];
  open: boolean;
  onClose: () => void;
  /** Xếp xong: số em đã xếp và các em chưa xếp được (kèm lý do) để danh sách ghi lý do tại dòng. */
  onDone: (assigned: number, failed: AssignPrecheck[]) => void;
}) {
  const supabase = useDb();
  const dates = useClassAssignDates(open ? classId : null);
  const [date, setDate] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  // Ngày gợi ý: buổi sắp tới đầu tiên của lớp.
  const firstDate = dates.data?.[0]?.date ?? '';
  const startDate = date || firstDate;
  const ids = useMemo(() => picks.map((p) => p.id), [picks]);
  const check = useAssignPrecheck(open ? classId : null, ids, startDate);
  const results = check.data ?? [];
  const okIds = assignableIds(results);
  const nameOf = (id: string) => picks.find((p) => p.id === id)?.studentName ?? '';

  const submit = async () => {
    setBusy(true);
    setError(null);
    try {
      const n = await assignEnrollments(
        supabase,
        okIds.map((id) => ({ enrollment_id: id, class_id: classId, start_date: startDate })),
      );
      onDone(
        n,
        results.filter((r) => !r.ok),
      );
    } catch (e) {
      setError(errorOf(e).message);
    } finally {
      setBusy(false);
    }
  };

  const noSessions = dates.isSuccess && (dates.data ?? []).length === 0;
  return (
    <FormDialog
      open={open}
      onOpenChange={(next) => !next && onClose()}
      title={`Xếp ${picks.length} em vào lớp`}
      confirmLabel={`Xếp ${okIds.length} em`}
      canSubmit={okIds.length > 0 && !check.isFetching}
      busy={busy}
      error={error}
      onSubmit={() => void submit()}
      wide
    >
      <div className="flex flex-col gap-4">
        {dates.isPending ? (
          <Spinner label="Đang tải buổi của lớp…" />
        ) : dates.isError ? (
          <Alert tone="danger">{errorOf(dates.error).message}</Alert>
        ) : noSessions ? (
          <Alert tone="warning">Lớp chưa có buổi sắp tới nên chưa chọn được ngày vào lớp.</Alert>
        ) : (
          <label className="flex flex-col gap-1">
            <span className="text-label font-medium">Ngày vào lớp</span>
            <Select
              label="Ngày vào lớp"
              value={startDate}
              onChange={setDate}
              options={(dates.data ?? []).map((u) => ({
                value: u.date,
                label: upcomingLabel(u.date, u.session_no),
              }))}
            />
          </label>
        )}
        {check.isError && <Alert tone="danger">{errorOf(check.error).message}</Alert>}
        {startDate !== '' && (
          <LineTable<AssignPrecheck>
            caption="Kết quả xem trước"
            rows={results}
            rowKey={(r) => r.enrollment_id}
            rowAccent={(r) => (r.ok ? undefined : 'danger')}
            empty={check.isFetching ? <Spinner label="Đang kiểm từng em…" /> : undefined}
            columns={[
              { key: 'student', header: 'Học sinh', cell: (r) => nameOf(r.enrollment_id) },
              {
                key: 'result',
                header: 'Kết quả',
                cell: (r) => (
                  <div className="flex flex-col gap-0.5">
                    <span>
                      <Tag tone={r.ok ? 'success' : 'danger'}>{precheckLabel(r)}</Tag>
                    </span>
                    {!r.ok && (
                      <span className="text-caption text-fg-muted">{precheckReason(r)}</span>
                    )}
                  </div>
                ),
              },
            ]}
          />
        )}
        <p className="text-caption text-fg-muted">
          Chỉ xếp những em có kết quả «Xếp được». Em lỗi vẫn ở danh sách chờ.
        </p>
      </div>
    </FormDialog>
  );
}
