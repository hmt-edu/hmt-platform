// Cột của bảng «Ghi danh và lớp» ở tab Học tập hồ sơ học sinh (khung KH05_hoc_tap, canvas 9933). Tách khỏi StudentTabs để bài kiểm
// đọc được từng ô. Cột chưa có trong app.enrollment_list để gạch, không điền chữ thay thế.
import { formatDate, formatNumber } from '../../lib/format';
import { FromLink } from '../../layout/FromLink';
import { Code, Tag, type Column } from '../../ui/Data';
import { statusTone } from '../ghi-danh/enrollConfig';
import { pastClassLabel } from '../ghi-danh/enrollLogic';
import type { EnrollmentRow } from '../ghi-danh/enrollTypes';
import { scheduleSlots } from '../lop/classConfig';
import { classDisplayName } from '../lop/classLabels';
import { blankColumns } from './custColumns';

export const STUDY_COLUMNS: Column<EnrollmentRow>[] = [
  {
    key: 'class',
    header: 'Lớp',
    primary: true,
    // Thư Chat 17:56 25/12: cột Lớp có độ rộng tối thiểu, mã lớp không gãy; bảng nhiều cột thì cuộn ngang (không gộp cột, luật 3.6).
    className: 'min-w-52',
    cell: (e) => (
      <span className="flex flex-col">
        {e.class_id && e.class_code ? (
          // Soi UX LOP-01 dòng 16 (khung SOI2_LOP01_trang_hoc_sinh, mig 1057): tên hiển thị chung của lớp, mã lớp ngay dưới.
          <>
            <FromLink
              className="font-semibold text-link hover:underline"
              to={`/crm/lop/${e.class_id}`}
            >
              {e.class_info ? classDisplayName(e.class_info) : e.class_code}
            </FromLink>
            {e.class_info && (
              <span className="whitespace-nowrap">
                <Code>{e.class_code}</Code>
              </span>
            )}
          </>
        ) : e.past_class ? (
          // Mig 1029: Hoàn thành, Dừng không còn ở lớp nào thì hiện lớp đã học (chỉ để tra).
          <span className="text-fg-muted">{pastClassLabel(e.past_class.class_code)}</span>
        ) : (
          'Chưa xếp lớp'
        )}
        <span className="text-caption text-fg-muted">
          <FromLink className="text-link hover:underline" to={`/crm/ghi-danh/${e.id}`}>
            {e.code}
          </FromLink>
          {e.package_name ? ` · ${e.package_name}` : ''}
        </span>
      </span>
    ),
  },
  // Tester 15:39 25/12: lớp đang chạy vẫn «—». Mig 1111: giáo viên, lịch học của lớp đang xếp; em chưa xếp hay đã rời lớp thì trống.
  { key: 'teacher', header: 'Giáo viên', cell: (e) => e.class_teacher_names ?? '' },
  {
    key: 'schedule',
    header: 'Lịch học',
    cell: (e) => (
      <span className="flex flex-col whitespace-nowrap">
        {scheduleSlots(e.class_schedule ?? []).map((s, i) => (
          <span key={i} className="tabular">
            {s.day} {s.time}
          </span>
        ))}
      </span>
    ),
  },
  {
    // Tester 15:39 25/12: lớp đang chạy vẫn «—». Ngày vào lớp đang xếp (mig 1087: đã nghỉ thì ngày vào của dòng xếp lớp gần nhất).
    key: 'start',
    header: 'Ngày bắt đầu',
    cell: (e) => <span className="tabular">{formatDate(e.class_start_date ?? null)}</span>,
  },
  ...blankColumns<EnrollmentRow>(['Ngày kết thúc', 'Ngày hết phí']),
  {
    key: 'status',
    header: 'Tình trạng',
    // Q-192 (Chat 16:18): ghi danh nạp còn dấu «Cần kiểm giờ» có nhãn như danh sách Ghi danh.
    cell: (e) => (
      <span className="inline-flex flex-wrap items-center gap-2">
        <Tag tone={statusTone(e.status_code)} dot>
          {e.status_name}
        </Tag>
        {e.hours_unknown && <Tag tone="warning">Cần kiểm giờ</Tag>}
      </span>
    ),
  },
  {
    key: 'granted',
    header: 'Giờ đăng ký',
    numeric: true,
    cell: (e) => formatNumber(e.granted_hours),
  },
  ...blankColumns<EnrollmentRow>(['Đã phân bổ cho lớp'], ['Đã phân bổ cho lớp']),
  { key: 'used', header: 'Đã học', numeric: true, cell: (e) => formatNumber(e.used_hours) },
  { key: 'left', header: 'Còn lại', numeric: true, cell: (e) => formatNumber(e.remaining_hours) },
];
