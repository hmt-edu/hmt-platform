// GV2-05 Lớp học (cổng giáo viên, ưu tiên laptop; dưới 640px bảng tự thành thẻ): lớp của mình với buổi, sĩ số, chuyên cần, vai, trạng thái.
// Máy chủ quyết lớp nào hiện và tính mọi số (app.teacher_my_classes, R-GV-08, R-GV-26); phân trang ở máy chủ. Mặc định ẩn lớp đã kết thúc. Bấm lớp → Chi tiết lớp.
import { useState } from 'react';
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { Link, useNavigate } from 'react-router';
import { errorOf, rpc, useDb, useIntSetting } from '../../lib/db';
import { Button } from '../../ui/Button';
import { Code, Pagination, Table, Tag, type Column } from '../../ui/Data';
import { Alert, StateView } from '../../ui/Feedback';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';
import { ClassCards } from './ClassCards';
import {
  attendanceText,
  className,
  progressText,
  roleText,
  slotLines,
  stateTag,
  type MyClass,
  type MyClassesResult,
} from './classesLogic';
import { GvForbidden } from './GvForbidden';
import { isForbidden } from './forbidden';

const classPath = (c: MyClass) => `/gv/lop/${c.class_id}`;

const COLUMNS: Column<MyClass>[] = [
  {
    key: 'class',
    header: 'Lớp',
    primary: true,
    cell: (c) => (
      <div className="py-1">
        <Link to={classPath(c)} className="font-semibold text-link underline">
          {className(c)}
        </Link>
        <div>
          <Code>{c.class_code}</Code>
        </div>
      </div>
    ),
  },
  { key: 'subject', header: 'Môn', cell: (c) => c.subject_name ?? '—' },
  { key: 'grade', header: 'Khối', cell: (c) => c.grade_name ?? '—' },
  { key: 'branch', header: 'Cơ sở', cell: (c) => c.branch_name ?? '—' },
  {
    key: 'slots',
    header: 'Lịch cố định',
    cell: (c) =>
      c.slots.length === 0
        ? '—'
        : slotLines(c).map((line) => (
            <div key={line} className="tabular whitespace-nowrap">
              {line}
            </div>
          )),
  },
  { key: 'progress', header: 'Buổi', numeric: true, cell: progressText },
  { key: 'students', header: 'Sĩ số', numeric: true, cell: (c) => `${c.student_count} em` },
  { key: 'attendance', header: 'Chuyên cần', numeric: true, cell: attendanceText },
  { key: 'role', header: 'Vai của tôi', cell: (c) => roleText(c.my_role) },
  {
    key: 'state',
    header: 'Trạng thái lớp',
    cell: (c) => {
      const t = stateTag(c.state);
      return (
        <Tag tone={t.tone} icon={t.icon}>
          {t.label}
        </Tag>
      );
    },
  },
];

export function TeacherClassesPage() {
  const supabase = useDb();
  const navigate = useNavigate();
  const narrow = useMedia(NARROW_TABLE);
  const pageSize = useIntSetting('list_page_size_default');
  const [includeEnded, setIncludeEnded] = useState(false);
  const [page, setPage] = useState(1);
  const classes = useQuery({
    queryKey: ['gv-classes', includeEnded, page, pageSize],
    queryFn: () =>
      rpc<MyClassesResult>(supabase, 'teacher_my_classes', {
        p_include_ended: includeEnded,
        p_limit: pageSize,
        p_offset: (page - 1) * (pageSize ?? 0),
      }),
    enabled: Boolean(pageSize),
    placeholderData: keepPreviousData,
    refetchOnWindowFocus: true,
  });

  const rows = classes.data?.rows ?? [];
  const total = classes.data?.total ?? 0;
  return (
    <div className="flex flex-col gap-4">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h1 className="text-h2">Lớp học</h1>
        <Link className="text-body text-link underline" to="/gv/ho-tro">
          Ticket của lớp tôi
        </Link>
      </div>
      {classes.isError ? (
        <>
          {isForbidden(classes.error) ? (
            <GvForbidden kind="generic" />
          ) : (
            <Alert tone="danger">{errorOf(classes.error).message}</Alert>
          )}
          <div>
            <Button onClick={() => void classes.refetch()}>Thử lại</Button>
          </div>
        </>
      ) : (
        <>
          <label className="flex min-h-11 items-center gap-2 text-body">
            <input
              type="checkbox"
              className="size-4 accent-[var(--action-primary-bg)]"
              checked={includeEnded}
              onChange={(e) => {
                setIncludeEnded(e.target.checked);
                setPage(1);
              }}
            />
            Hiện cả lớp đã kết thúc
          </label>
          {classes.data && (
            <p className="text-body">
              <span className="font-semibold">{total} lớp</span>
              <span className="ml-3 text-caption text-fg-muted">
                Chuyên cần là tỷ lệ có mặt (kể cả đi muộn) của cả lớp. Bấm tên lớp để mở chi tiết.
              </span>
            </p>
          )}
          {narrow && rows.length > 0 && !classes.isPlaceholderData ? (
            <ClassCards rows={rows} />
          ) : (
            <Table<MyClass>
              caption="Lớp học của tôi"
              columns={COLUMNS}
              rows={rows}
              rowKey={(c) => c.class_id}
              rowLabel={(c) => c.class_code}
              loading={classes.isPending || classes.isPlaceholderData}
              onRowClick={(c) => void navigate(classPath(c))}
              empty={
                <StateView
                  kind="empty"
                  title={includeEnded ? 'Bạn chưa được phân công lớp nào' : 'Không có lớp đang dạy'}
                  headingLevel={2}
                >
                  {includeEnded
                    ? 'Khi có lớp được phân công, lớp sẽ hiện ở đây.'
                    : 'Lớp đã kết thúc đang được ẩn. Chọn «Hiện cả lớp đã kết thúc» để xem.'}
                </StateView>
              }
            />
          )}
          {pageSize && total > pageSize ? (
            <Pagination page={page} pageSize={pageSize} total={total} onPageChange={setPage} />
          ) : null}
        </>
      )}
    </div>
  );
}
