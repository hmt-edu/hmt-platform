// Hai khối đầu trang Phiếu Test: «Học sinh» và «Phụ huynh», đọc từ cơ hội của phiếu (app.get_opportunity) nên đổi ở cơ hội
// là đổi ở đây; chỉ xem, sửa ở trang Cơ hội. Không có quyền Cơ hội · Xem thì chỉ còn tên đã có sẵn trên phiếu.
import { Link } from 'react-router';
import { useFromState } from '../../layout/crumbTrail';
import { errorOf } from '../../lib/db';
import { formatDate } from '../../lib/format';
import { DetailField, DetailSection } from '../../record/Detail';
import { useOpportunity } from '../co-hoi/useOppData';
import { codeAndName, formatPhone } from '../lead/leadFormat';
import type { LeadCatalogs } from '../lead/useCatalogs';
import { studentOfTest } from './testPeople';
import type { TestRecord } from './testTypes';

const LINK = 'font-medium text-link hover:underline';

export function TestPeopleSections({
  record,
  opp,
  canViewOpp,
  catalogs,
}: {
  record: TestRecord;
  opp: ReturnType<typeof useOpportunity>;
  canViewOpp: boolean;
  catalogs: LeadCatalogs;
}) {
  const fromState = useFromState();
  const data = opp.data;
  const student = data ? studentOfTest(data, record.student_id) : null;
  const oppPath = `/crm/co-hoi/${record.opportunity_id}`;
  const oppLink = (text: string) =>
    canViewOpp ? (
      <Link to={oppPath} state={fromState} className={LINK}>
        {text}
      </Link>
    ) : (
      text
    );
  const note = !canViewOpp
    ? 'Bạn không có quyền xem cơ hội nên một số ô để trống.'
    : opp.isError
      ? errorOf(opp.error).message
      : opp.isPending
        ? 'Đang tải thông tin từ cơ hội…'
        : null;
  const stage = data
    ? codeAndName(data.stage_code, catalogs.name('OPP_STAGE', data.stage_code))
    : '';
  const substage = data?.substage_code
    ? codeAndName(data.substage_code, catalogs.name('OPP_SUBSTAGE', data.substage_code))
    : '';

  return (
    <>
      <div className="flex min-w-0 flex-col gap-2">
        <DetailSection title="Học sinh">
          <DetailField label="Họ tên" mode="view" value={record.student_name} />
          {student?.birth_date ? (
            <DetailField
              label="Ngày sinh"
              mode="view"
              value={formatDate(`${student.birth_date}T00:00:00+07:00`)}
            />
          ) : (
            <DetailField
              label="Năm sinh"
              mode="view"
              value={String(student?.birth_year ?? record.student_birth_year ?? '')}
            />
          )}
          {/* Cơ hội chưa có ô khối đang học: để trống, không lấy «Khối test» vì hai số có thể khác nhau. */}
          <DetailField label="Khối đang học" mode="view" value="" />
          <DetailField label="Trường học" mode="view" value={student?.school ?? ''} />
          <DetailField label="Tự đánh giá" mode="view" value={student?.self_rating ?? ''} />
          <DetailField label="Mục tiêu" mode="view" value={student?.goal ?? ''} />
        </DetailSection>
        {canViewOpp && (
          <p>
            <Link to={oppPath} state={fromState} className={LINK}>
              Mở cơ hội
            </Link>{' '}
            <span className="text-caption text-fg-muted">
              để sửa thông tin học sinh, phụ huynh.
            </span>
          </p>
        )}
        {note && <p className="text-caption text-fg-muted">{note}</p>}
      </div>
      <div className="min-w-0">
        <DetailSection title="Phụ huynh">
          <DetailField label="Tên phụ huynh" mode="view" value={oppLink(record.parent_name)} />
          <DetailField
            label="Số điện thoại"
            mode="view"
            value={data ? formatPhone(data.parent_phone) : ''}
          />
          {/* Dữ liệu cơ hội chưa trả email phụ huynh. */}
          <DetailField label="Email" mode="view" value="" />
          <DetailField label="Cơ hội" mode="view" value={oppLink(record.opportunity_code)} />
          <DetailField label="Stage" mode="view" value={stage} />
          <DetailField label="Sub-stage" mode="view" value={substage} />
        </DetailSection>
      </div>
    </>
  );
}
