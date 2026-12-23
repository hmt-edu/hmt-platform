// LOP-05 Sửa lớp đã duyệt, «Xem trước số buổi đổi» (Soi UX Đào tạo dòng 118, mig 1041): buổi bị thay và buổi sẽ sinh theo Time Table mới.
// Số liệu do app.preview_class_timetable_change tính (chỉ đọc); giao diện chỉ hiện.
import { LineTable } from '../../ui/LineTable';
import { timeText } from './classLabels';
import {
  dayText,
  previewSummary,
  type TimetablePreview,
  type TimetablePreviewSession,
} from './timetablePreview';

function SessionTable({ caption, rows }: { caption: string; rows: TimetablePreviewSession[] }) {
  return (
    <section className="flex flex-col gap-1">
      <h3 className="text-body font-semibold">{caption}</h3>
      <LineTable
        wrap
        caption={caption}
        rows={rows}
        rowKey={(r) => `${r.session_date} ${r.start_time}`}
        columns={[
          { key: 'date', header: 'Ngày', cell: (r) => dayText(r.session_date) },
          {
            key: 'time',
            header: 'Giờ',
            cell: (r) => `${timeText(r.start_time)}–${timeText(r.end_time)}`,
          },
          { key: 'teacher', header: 'Giáo viên', cell: (r) => r.teacher_name ?? 'Chưa phân công' },
        ]}
      />
    </section>
  );
}

export function TimetableChangePreview({ preview }: { preview: TimetablePreview }) {
  return (
    <div role="status" className="flex w-full flex-col gap-2 text-body">
      <p>{previewSummary(preview)}</p>
      {preview.before.length > 0 && (
        <SessionTable caption={`Buổi bị thay (${preview.replaced})`} rows={preview.before} />
      )}
      {preview.after.length > 0 && (
        <SessionTable caption={`Buổi sẽ sinh (${preview.created})`} rows={preview.after} />
      )}
    </div>
  );
}
