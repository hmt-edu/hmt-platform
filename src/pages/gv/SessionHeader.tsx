// Đầu trang các màn của một buổi (canvas «Cổng Giáo viên» S03, S05, S06, S08, S09): thẻ «Lớp – Buổi n» kèm thứ ngày, giờ,
// phòng (biểu tượng cửa; có phòng thì «Cơ sở · Phòng x», không có thì chỉ cơ sở), nhãn bên phải. `heading` là tiêu đề màn cho trình đọc màn hình; chữ to trên thẻ là tên buổi.
import type { ReactNode } from 'react';
import { formatDate } from '../../lib/format';
import { cn } from '../../ui/cn';
import { Icon } from '../../ui/icons';
import { PANEL } from './panelClass';
import { formatDayHeading } from './todayLogic';
import { useSessionOverview } from './useSessionContent';

export function SessionHeader({
  heading,
  session,
  sessionId,
  badge,
}: {
  heading: string;
  session: {
    class_code: string;
    subject_name: string | null;
    session_no: number | null;
    session_date: string;
    start_time: string;
    end_time: string;
  };
  /** Tên lớp, cơ sở, phòng lấy từ tổng quan buổi (cùng bộ nhớ đệm giữa các màn). */
  sessionId: string;
  badge?: ReactNode;
}) {
  const overview = useSessionOverview(sessionId).data;
  const name = overview?.class_name ?? session.subject_name ?? session.class_code;
  const place = [overview?.branch_name, overview?.room_name && `Phòng ${overview.room_name}`]
    .filter(Boolean)
    .join(' · ');
  return (
    <header
      className={cn(PANEL, 'flex flex-wrap items-center gap-x-4 gap-y-1 bg-surface px-4 py-3')}
    >
      <h1 className="sr-only">{heading}</h1>
      <p className="text-h3">
        {/* Artifact S03: «Đại số 8 nâng cao A – Buổi 16» (gạch ngang, không dùng chấm giữa). */}
        {name}
        {session.session_no ? ` – Buổi ${session.session_no}` : ''}
      </p>
      <p className="flex flex-wrap items-center gap-x-4 gap-y-1 text-body text-fg-muted">
        <span className="flex items-center gap-1">
          <Icon name="calendar" size={16} />
          {/* «Thứ Tư 09/12» → «Thứ Tư, 09/12/2026». */}
          {formatDayHeading(session.session_date).replace(/ \S+$/, '')},{' '}
          {formatDate(session.session_date)}
        </span>
        <span className="flex items-center gap-1">
          <Icon name="clock" size={16} />
          {session.start_time.slice(0, 5)} – {session.end_time.slice(0, 5)}
        </span>
        {place && (
          <span className="flex items-center gap-1">
            <Icon name="room" size={16} />
            {place}
          </span>
        )}
      </p>
      {badge && <div className="ml-auto flex flex-wrap items-center gap-2">{badge}</div>}
    </header>
  );
}
