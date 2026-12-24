// Hai màn của Báo cáo Kinh doanh trong khung 14.1: Tổng quan công ty (Tầng 1) và Chi tiết cơ sở (Tầng 2).
// Tầng 1 dựng ở tong-quan/CompanyOverview.tsx (14.2); Tầng 2 dựng ở 14.3
// bằng bộ biểu đồ trong charts/, số lấy từ app.report_business (mig 917–919).
import type { ReactNode } from 'react';
import { useReport } from './reportContext';
import { CompanyOverview } from './tong-quan/CompanyOverview';
import { BranchSections } from './t2/BranchSections';
import { SECTIONS, monthLabel, sectionId, type SectionKey, type Tier } from './reportNav';

/** Công thức dưới tiêu đề mỗi phần, chép từ bản mẫu. */
const SECTION_NOTE: Record<SectionKey, string> = {
  ketqua: 'Doanh số = DS mới + DS tái tục',
  tuyensinh: 'HS mới = HS hoàn thành phiếu test × Tỉ lệ chốt sau test',
  taituc: 'DS tái tục = Phiếu đến lượt × Tỉ lệ tái tục × DS trên mỗi phiếu chốt',
  lop: 'Quy mô lớp · lớp yếu nhất lên đầu bảng',
};

/** Phần Lớp ở Tổng quan công ty: chữ riêng của bản mẫu (Tầng 2 có bảng lớp nên dùng chữ «lớp yếu nhất lên đầu bảng»). */
const T1_LOP_NOTE = 'Quy mô lớp và chất lượng lớp · danh sách lớp nằm ở Chi tiết cơ sở';

/** Một phần của báo cáo: tiêu đề, công thức, lưới 12 cột cho các thẻ. */
export function ReportSection({
  tier,
  k,
  hint,
  children,
}: {
  tier: Tier;
  k: SectionKey;
  hint?: string;
  children?: ReactNode;
}) {
  const label = SECTIONS.find((s) => s.key === k)?.label ?? k;
  return (
    <section className="sec" id={sectionId(tier, k)} data-sec={k}>
      <div className="sec-h">
        <h2>{label}</h2>
        <p>{tier === 't1' && k === 'lop' ? T1_LOP_NOTE : SECTION_NOTE[k]}</p>
        {hint && <span className="hint">{hint}</span>}
      </div>
      {/* children undefined: phần chưa dựng; null: đang tải lần đầu (chỉ thanh tải của bản mẫu, 14.5). */}
      <div className="gd">{children === undefined ? <PendingCard /> : children}</div>
    </section>
  );
}

/** Chỗ giữ thẻ khi phần chưa dựng (14.2, 14.3). */
function PendingCard() {
  return (
    <div className="card s12 hauto">
      <div className="ch-top">
        <span className="eb">Đang dựng</span>
      </div>
      <div className="ch-f">Phần này sẽ có số liệu ở bản cập nhật sau.</div>
    </div>
  );
}

/** Tầng 1 (14.2): màn Tổng quan công ty dựng ở tong-quan/CompanyOverview.tsx. */
export function CompanyOverviewPage() {
  return <CompanyOverview />;
}

export function BranchDetailPage() {
  const { month, branch } = useReport();
  return (
    <>
      <div className="ph">
        <div>
          <h1>{branch?.name ?? 'Chi tiết cơ sở'}</h1>
          <div className="meta">{monthLabel(month)}</div>
        </div>
      </div>
      <BranchSections />
    </>
  );
}

/**
 * Màn bổ sung chưa dựng (khung menu Khối Kinh doanh, thư Chat 11:40 24/12): tiêu đề, cơ sở, kỳ và thẻ «Đang dựng».
 * Người dựng màn thay cả tệp man/<Tên>Page.tsx của mình, không sửa ở đây.
 */
export function ScreenPending({ title }: { title: string }) {
  const { month, branch, tier } = useReport();
  return (
    <>
      <div className="ph">
        <div>
          <h1>{title}</h1>
          <div className="meta">
            {[tier === 't1' ? 'Toàn công ty' : branch?.name, monthLabel(month)]
              .filter(Boolean)
              .join(' · ')}
          </div>
        </div>
      </div>
      <div className="gd">
        <PendingCard />
      </div>
    </>
  );
}
