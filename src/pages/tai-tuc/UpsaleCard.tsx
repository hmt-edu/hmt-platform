// Thẻ phiếu tái tục của Kanban TT-01 (khuôn K04): mã, học sinh, lớp, giờ còn, hết giờ dự kiến, nhóm con, phụ trách.
import { FromLink } from '../../layout/FromLink';
import { Tag } from '../../ui/Data';
import { formatDate, formatNumber } from '../../lib/format';
import { codeAndName } from '../lead/leadFormat';
import { upsaleEndText, type UpsaleRow } from './upsaleTypes';

/** Soi UX CSKH dòng 21: thẻ ghi tên sub-stage («L5C …»), không chỉ mã; chưa có tên trong danh mục thì giữ mã. */
export function UpsaleCard({
  row,
  substageName,
}: {
  row: UpsaleRow;
  substageName?: ((code: string) => string | null | undefined) | undefined;
}) {
  return (
    <div className="flex flex-col gap-1">
      {/* Soi UX CSKH 22/12 dòng 21: thẻ Kanban mở phiếu tái tục. */}
      <FromLink
        to={`/crm/tai-tuc/${row.id}`}
        className="font-medium whitespace-nowrap text-link hover:underline"
      >
        {row.code}
      </FromLink>
      <span>{row.student_name}</span>
      <span className="text-caption text-fg-muted">
        {[row.class_code, row.enrollment_count > 1 ? `${row.enrollment_count} ghi danh` : null]
          .filter(Boolean)
          .join(' · ')}
      </span>
      <span className="text-caption text-fg-muted">
        {[
          row.hours_left === null ? null : `Giờ còn ${formatNumber(row.hours_left)}`,
          row.campaign_label,
          row.expected_end_date
            ? `hết giờ ${formatDate(row.expected_end_date)}`
            : upsaleEndText(row.hours_left, null, formatDate),
          row.substage_code
            ? codeAndName(row.substage_code, substageName?.(row.substage_code) ?? undefined)
            : null,
        ]
          .filter(Boolean)
          .join(' · ')}
      </span>
      <span className="flex flex-wrap items-center gap-1 text-caption">
        {row.risk_flag ? <Tag tone="danger">Rủi ro vắng</Tag> : null}
        <span className="text-fg-muted">{row.owner_name ?? 'chưa giao'}</span>
      </span>
    </div>
  );
}
