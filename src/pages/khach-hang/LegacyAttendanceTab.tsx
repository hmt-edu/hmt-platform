// Tab «Điểm danh cũ» của hồ sơ học sinh (khung SOI2_KH05_diem_danh_cu, Chat duyệt 12:16 25/12 kèm 4 chỗ sửa; Q-196).
// Lịch sử điểm danh từ tệp của hệ thống cũ, chỉ để xem: không trừ giờ, không vào tiền. Hai bảng: Lớp riêng (từng buổi) và Lớp chung (theo tháng).
// Lọc Tháng áp cả hai bảng, lọc Môn chỉ áp Lớp riêng. Tổng, lọc, phân trang do máy chủ tính (app.student_legacy_attendance_tab, mig 1104).
import { useState, type ReactNode } from 'react';
import { errorOf, useIntSetting } from '../../lib/db';
import { formatDate, formatMonth } from '../../lib/format';
import { Button } from '../../ui/Button';
import { Code, Pagination, Tag, type Column } from '../../ui/Data';
import { Alert, Spinner } from '../../ui/Feedback';
import { Field } from '../../ui/Field';
import { OptionalSelect } from '../../ui/OptionalSelect';
import { CustTable } from './CustTable';
import {
  legacyFilterLabel,
  legacyMonthOptions,
  legacySinceLabel,
  legacyStateLabel,
  legacyStateTone,
  legacyTime,
  useLegacyAttendanceTab,
  type LegacyPrivateRow,
  type LegacyQuery,
  type LegacySharedRow,
  type LegacyTotals,
} from './legacyAttendance';

export const LEGACY_TAB_TITLE = 'Điểm danh trước khi chuyển hệ thống';

// Chat 12:16 mục 1: Điểm danh đứng thứ hai để đọc ngay ngày nghỉ; bảng cuộn ngang, không gộp cột.
const PRIVATE_COLUMNS: Column<LegacyPrivateRow>[] = [
  { key: 'date', header: 'Ngày', primary: true, cell: (r) => formatDate(r.session_date) },
  {
    key: 'state',
    header: 'Điểm danh',
    cell: (r) => <Tag tone={legacyStateTone(r)}>{legacyStateLabel(r)}</Tag>,
  },
  { key: 'subject', header: 'Môn', cell: (r) => r.subject_name ?? r.subject_code ?? '' },
  { key: 'time', header: 'Giờ bắt đầu', cell: (r) => legacyTime(r.start_time) },
  // Mục 4: loại buổi (HR, HR 1-2…) hiện nguyên như tệp.
  {
    key: 'kind',
    header: 'Loại buổi',
    cell: (r) => (r.session_kind ? <Tag>{r.session_kind}</Tag> : ''),
  },
  { key: 'teacher', header: 'Giáo viên', cell: (r) => r.teacher_text ?? '' },
  // Khung: lớp cũ hiện kiểu mã (hmt-code); ghi chú trống là «–» nhạt (Code E đối khung 13:10 25/12, điểm 4, 5).
  {
    key: 'class',
    header: 'Lớp cũ',
    cell: (r) => (r.class_name_legacy ? <Code>{r.class_name_legacy}</Code> : ''),
  },
  { key: 'note', header: 'Ghi chú', cell: (r) => r.note?.trim() || NO_NOTE },
];

const NO_NOTE = <span className="text-fg-muted">–</span>;

const SHARED_COLUMNS: Column<LegacySharedRow>[] = [
  { key: 'month', header: 'Tháng', primary: true, cell: (r) => formatMonth(r.year_month) },
  { key: 'class', header: 'Lớp cũ', cell: (r) => <Code>{r.class_name_legacy}</Code> },
  { key: 'present', header: 'Số buổi đi', numeric: true, cell: (r) => r.present_count },
  { key: 'absent', header: 'Số buổi nghỉ', numeric: true, cell: (r) => r.absent_count },
];

/**
 * Dòng tổng một nhóm (Chat 12:16 mục 3): tách Lớp riêng và Lớp chung, không cộng lẫn. Số kèm «buổi» như khung.
 * Đang lọc Môn thì tên môn đứng cạnh nhóm Lớp riêng (lọc Môn không áp Lớp chung), nhãn nhóm chỉ ghi tháng (Chat 13:19 25/12).
 */
function TotalsGroup({
  label,
  totals,
  hasPrivate,
  hasShared,
  subjectName = null,
}: {
  label: string;
  totals: LegacyTotals;
  hasPrivate: boolean;
  hasShared: boolean;
  subjectName?: string | null;
}) {
  return (
    <span className="flex flex-wrap items-center gap-2">
      <span className="text-fg-muted">{label}:</span>
      {hasPrivate && (
        <>
          <span>{subjectName ? `Lớp riêng · ${subjectName}` : 'Lớp riêng'}</span>
          <Tag tone="success">Có mặt {totals.private.present} buổi</Tag>
          <Tag tone="danger">Nghỉ {totals.private.absent} buổi</Tag>
        </>
      )}
      {hasPrivate && hasShared && <span className="text-fg-muted">·</span>}
      {hasShared && (
        <>
          <span>Lớp chung</span>
          <Tag tone="success">Đi {totals.shared.present} buổi</Tag>
          <Tag tone="danger">Nghỉ {totals.shared.absent} buổi</Tag>
        </>
      )}
    </span>
  );
}

export function LegacyAttendanceTab({ studentId }: { studentId: string }) {
  const pageSize = useIntSetting('list_page_size_default');
  const [q, setQ] = useState<LegacyQuery>({
    month: '',
    subject: '',
    privatePage: 1,
    sharedPage: 1,
  });
  const query = useLegacyAttendanceTab(studentId, q, pageSize);
  const data = query.data;

  let body;
  if (query.isError) {
    const err = errorOf(query.error);
    // Khung _loi_tai: dòng báo lỗi kèm Thử lại. Không có quyền thì báo câu của máy chủ, không có Thử lại.
    body =
      err.code === 'HMT_KHONG_CO_QUYEN' ? (
        <Alert tone="danger">{err.message}</Alert>
      ) : (
        <Alert tone="danger">
          {/* Khung _loi_tai: câu bên trái, nút Thử lại sát mép phải. */}
          <span className="flex flex-wrap items-center justify-between gap-3">
            Không tải được dữ liệu điểm danh cũ. Kiểm tra mạng rồi thử lại.
            <Button size="sm" onClick={() => void query.refetch()}>
              Thử lại
            </Button>
          </span>
        </Alert>
      );
  } else if (!data) {
    body = <Spinner label="Đang tải dữ liệu điểm danh cũ…" />;
  } else if (data.kinds.private + data.kinds.shared === 0) {
    // Khung _rong: vẫn hiện tab, câu trống ở giữa.
    body = (
      <div className="flex flex-col items-center gap-1 py-12 text-center">
        <p className="font-semibold">Không có dữ liệu điểm danh từ file cũ</p>
        <p className="text-fg-muted">
          Học sinh này vào học sau khi chuyển hệ thống, hoặc file cũ không có tên học sinh.
        </p>
      </div>
    );
  } else {
    const hasPrivate = data.kinds.private > 0;
    const hasShared = data.kinds.shared > 0;
    const subjectName = data.subjects.find((s) => s.code === q.subject)?.name ?? null;
    const filterSubject = q.subject ? subjectName : null;
    const filterLabel = legacyFilterLabel(q.month, filterSubject);
    body = (
      <>
        <div className="flex flex-wrap items-center gap-x-4 gap-y-2">
          <TotalsGroup
            label={legacySinceLabel(data.first_month)}
            totals={data.totals_all}
            hasPrivate={hasPrivate}
            hasShared={hasShared}
          />
          {filterLabel && (
            <TotalsGroup
              label={filterLabel}
              totals={data.totals_filtered}
              hasPrivate={hasPrivate}
              hasShared={hasShared}
              subjectName={filterSubject}
            />
          )}
        </div>
        {/* Khung: hai ô lọc rộng 180px và câu ghi chú cùng một hàng, căn đáy; hẹp thì xuống dòng. */}
        <div className="flex flex-wrap items-end gap-3">
          <div className="w-45">
            <Field label="Tháng">
              {(f) => (
                <OptionalSelect
                  label="Tháng"
                  value={q.month}
                  onChange={(v) => setQ({ ...q, month: v, privatePage: 1, sharedPage: 1 })}
                  options={legacyMonthOptions(data.months)}
                  placeholder="Tất cả tháng"
                  {...f}
                />
              )}
            </Field>
          </div>
          <div className="w-45">
            <Field label="Môn">
              {(f) => (
                <OptionalSelect
                  label="Môn"
                  value={q.subject}
                  onChange={(v) => setQ({ ...q, subject: v, privatePage: 1 })}
                  options={data.subjects.map((s) => ({ value: s.code, label: s.name }))}
                  placeholder="Tất cả môn"
                  disabled={!hasPrivate}
                  {...f}
                />
              )}
            </Field>
          </div>
          <p className="pb-2 text-caption text-fg-muted">
            {hasPrivate
              ? 'Bộ lọc Môn chỉ áp dụng cho bảng Lớp riêng. Bảng Lớp chung không có cột Môn.'
              : 'Học sinh này chỉ có dữ liệu lớp chung, bộ lọc Môn không áp dụng.'}
          </p>
        </div>
        {hasPrivate && (
          <LegacySection title="Lớp riêng · từng buổi">
            <CustTable
              caption="Lớp riêng · từng buổi"
              columns={PRIVATE_COLUMNS}
              rows={data.private.rows}
              rowKey={(r) => r.id}
              loading={query.isFetching}
              empty="Không có buổi nào theo bộ lọc này."
            />
            {data.private.total > 0 && pageSize !== null && (
              <Pagination
                page={q.privatePage}
                pageSize={pageSize}
                total={data.private.total}
                onPageChange={(p) => setQ({ ...q, privatePage: p })}
              />
            )}
          </LegacySection>
        )}
        {hasShared && (
          <LegacySection title="Lớp chung · theo tháng">
            <CustTable
              caption="Lớp chung · theo tháng"
              columns={SHARED_COLUMNS}
              rows={data.shared.rows}
              rowKey={(r) => r.id}
              loading={query.isFetching}
              empty="Không có tháng nào theo bộ lọc này."
            />
            {data.shared.total > 0 && pageSize !== null && (
              <Pagination
                page={q.sharedPage}
                pageSize={pageSize}
                total={data.shared.total}
                onPageChange={(p) => setQ({ ...q, sharedPage: p })}
              />
            )}
          </LegacySection>
        )}
      </>
    );
  }

  return (
    <div className="flex flex-col gap-4">
      {/* Chat 12:16 mục 2: tên tab ngắn «Điểm danh cũ», tên đủ đặt ở đầu nội dung tab. */}
      <h2 className="text-h4">{LEGACY_TAB_TITLE}</h2>
      <Alert tone="info">Dữ liệu từ file cũ, chỉ để xem, không trừ giờ</Alert>
      {body}
    </div>
  );
}

/** Khối có viền và tiêu đề bọc một bảng như khung (Lớp riêng, Lớp chung). */
function LegacySection({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section className="flex min-w-0 flex-col rounded-card border border-border">
      {/* Khung: dải tiêu đề có vạch ngăn (hmt-panel-h), bảng và phân trang ở dưới. */}
      <h3 className="border-b border-border px-4 py-3 font-semibold">{title}</h3>
      <div className="flex min-w-0 flex-col gap-2 p-3">{children}</div>
    </section>
  );
}
