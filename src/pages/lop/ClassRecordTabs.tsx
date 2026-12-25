// LOP-02 Bản ghi lớp, khung SOI2_LOP02_hoc_sinh và SOI2_LOP02_buoi_hoc (Soi UX 2, Chat 14:59): hai tab ngay trong bản ghi.
// Học sinh: em đang học của lớp, giờ còn ít nhất lên đầu (app.list_class_students; cờ below_threshold theo ngưỡng upsale của cơ sở, mig 980).
// Buổi học: buổi gần nhất lên đầu, «Có mặt» = số em có mặt / sĩ số của buổi đã Done (app.session_list, số đếm app.session_progress).
// Mỗi tab một lần gọi, tối đa list_page_size_max dòng của máy chủ; lớp đông hơn thì có liên kết sang danh sách đầy đủ.
import { FromLink } from '../../layout/FromLink';
import { PLACEMENT_STUDYING } from './placementLabel';
import { studentStateLabel } from './classStudentsConfig';
import { useLeadCatalogs } from '../lead/useCatalogs';
import { formatDate, formatDateWeekday, formatNumber } from '../../lib/format';
import { Tag } from '../../ui/Data';
import { Spinner } from '../../ui/Feedback';
import { LineTable } from '../../ui/LineTable';
import { sessionTone } from '../buoi/sessionConfig';
import { sessionNoLabel } from '../buoi/sessionLogic';
import type { SessionRow } from '../buoi/sessionTypes';
import { useSessionPage } from '../buoi/useSessionData';
import type { ClassStudentRow } from './classStudents';
import { TAB_LIMIT, isExpiring, presentText, useClassStudentsTab } from './classRecordTabsLogic';

function MoreLink({ total, shown, to }: { total: number; shown: number; to: string }) {
  if (total <= shown) return null;
  return (
    <p className="text-caption text-fg-muted">
      Đang hiện {formatNumber(shown)}/{formatNumber(total)}.{' '}
      <FromLink to={to} className="text-link hover:underline">
        Mở danh sách đầy đủ
      </FromLink>
    </p>
  );
}

export function ClassStudentsTab({ classId }: { classId: string }) {
  const q = useClassStudentsTab(classId);
  const catalogs = useLeadCatalogs();
  if (q.isPending) return <Spinner />;
  const rows = q.data?.rows ?? [];
  return (
    <div className="flex flex-col gap-2">
      <LineTable<ClassStudentRow>
        caption="Học sinh của lớp"
        rowKey={(r) => r.id}
        rows={rows}
        empty={<p className="p-3 text-body text-fg-muted">Lớp chưa có học sinh.</p>}
        columns={[
          {
            key: 'student',
            header: 'Học sinh',
            cell: (r) => (
              <span className="flex flex-col leading-4">
                <FromLink
                  to={`/crm/hoc-sinh/${r.student_id}`}
                  className="text-link hover:underline"
                >
                  {r.full_name}
                </FromLink>
                <span className="font-mono text-caption text-fg-muted">{r.student_code}</span>
              </span>
            ),
          },
          {
            key: 'enrollment',
            header: 'Ghi danh',
            cell: (r) => (
              <FromLink
                to={`/crm/ghi-danh/${r.enrollment_id}`}
                className="font-mono text-link hover:underline"
              >
                {r.enrollment_code}
              </FromLink>
            ),
          },
          {
            key: 'start',
            header: 'Ngày vào lớp',
            cell: (r) => <span className="tabular">{formatDate(r.start_date)}</span>,
          },
          {
            key: 'hours',
            header: 'Giờ còn',
            align: 'right',
            // Mig 1098 (Q-192): ghi danh nạp chưa kiểm giờ có nhãn cạnh số giờ còn.
            cell: (r) => (
              <span className="inline-flex items-center gap-2 whitespace-nowrap">
                {r.hours_unknown && <Tag tone="warning">Cần kiểm giờ</Tag>}
                <span className="tabular">{formatNumber(r.hours_left)} giờ</span>
              </span>
            ),
          },
          {
            key: 'end',
            header: 'Hết giờ dự kiến',
            cell: (r) => (
              <span className="tabular">
                {r.expected_end
                  ? formatDate(r.expected_end)
                  : r.hours_left > 0
                    ? 'Chưa có lịch'
                    : ''}
              </span>
            ),
          },
          {
            key: 'state',
            header: 'Tình trạng',
            cell: (r) =>
              isExpiring(r) ? (
                <Tag tone="warning">Sắp hết giờ</Tag>
              ) : (
                // Đọc chéo Code A 14:38: cùng nhãn với LOP-09 (studentStateLabel), ghi danh Bảo lưu… hiện đúng tên tình trạng.
                (() => {
                  const label = studentStateLabel(r, (code) =>
                    catalogs.name('ENROLLMENT_STATUS', code),
                  );
                  return (
                    <Tag tone={label === PLACEMENT_STUDYING ? 'success' : 'neutral'}>{label}</Tag>
                  );
                })()
              ),
          },
        ]}
      />
      <MoreLink
        total={q.data?.total ?? 0}
        shown={rows.length}
        to={`/crm/lop/${classId}/hoc-sinh`}
      />
    </div>
  );
}

export function ClassSessionsTab({ classId }: { classId: string }) {
  const q = useSessionPage({ class_id: classId }, 'time_desc', 0, TAB_LIMIT);
  if (q.isPending) return <Spinner />;
  const rows = q.data?.rows ?? [];
  return (
    <div className="flex flex-col gap-2">
      <LineTable<SessionRow>
        caption="Buổi học của lớp"
        rowKey={(r) => r.id}
        rows={rows}
        empty={<p className="p-3 text-body text-fg-muted">Lớp chưa có buổi học.</p>}
        columns={[
          {
            key: 'no',
            header: 'Buổi',
            cell: (r) => (
              <FromLink to={`/crm/buoi-hoc/${r.id}`} className="text-link hover:underline">
                {sessionNoLabel(r.session_no, r.type_name)}
              </FromLink>
            ),
          },
          {
            key: 'date',
            header: 'Ngày',
            cell: (r) => <span className="tabular">{formatDateWeekday(r.session_date)}</span>,
          },
          {
            key: 'time',
            header: 'Giờ',
            cell: (r) => <span className="tabular">{`${r.start_time}–${r.end_time}`}</span>,
          },
          {
            key: 'teacher',
            header: 'Giáo viên',
            cell: (r) => r.teacher_name ?? <span className="text-fg-muted">Chưa phân công</span>,
          },
          { key: 'room', header: 'Phòng', cell: (r) => r.room_name ?? '' },
          {
            key: 'status',
            header: 'Tình trạng',
            cell: (r) => <Tag tone={sessionTone(r.status_code)}>{r.status_name}</Tag>,
          },
          {
            key: 'present',
            header: 'Có mặt',
            align: 'right',
            cell: (r) => <span className="tabular">{presentText(r)}</span>,
          },
        ]}
      />
      <MoreLink
        total={q.data?.total ?? 0}
        shown={rows.length}
        to={`/crm/buoi-hoc?lop=${classId}`}
      />
    </div>
  );
}
