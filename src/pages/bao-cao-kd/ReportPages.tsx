// Hai màn của Báo cáo Kinh doanh trong khung 14.1: Tổng quan công ty (Tầng 1) và Chi tiết cơ sở (Tầng 2).
// 14.1 chỉ dựng đầu trang và bốn phần có neo cuộn; nội dung từng phần dựng ở 14.2 (Tầng 1) và 14.3 (Tầng 2)
// bằng bộ biểu đồ trong charts/, số lấy từ app.report_business (mig 917–919).
import type { ReactNode } from 'react';
import { useReport } from './reportContext';
import { BranchSections } from './t2/BranchSections';
import { SECTIONS, monthLabel, sectionId, type SectionKey, type Tier } from './reportNav';

/** Công thức dưới tiêu đề mỗi phần, chép từ bản mẫu. */
const SECTION_NOTE: Record<SectionKey, string> = {
  ketqua: 'Doanh số = DS mới + DS tái tục',
  tuyensinh: 'HS mới = HS đã test × Tỉ lệ chốt sau test',
  taituc: 'DS tái tục = Phiếu đến lượt × Tỉ lệ tái tục × DS trên mỗi phiếu chốt',
  lop: 'Quy mô lớp và chất lượng lớp',
};

/** «Số liệu đến hết 21/12» khi tháng đang chạy. */
function dataUntil(to: string): string {
  return `số liệu đến hết ${to.slice(8, 10)}/${to.slice(5, 7)}`;
}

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
        <p>{SECTION_NOTE[k]}</p>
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

export function CompanyOverviewPage() {
  const { period, month, branches } = useReport();
  return (
    <>
      <div className="ph">
        <div>
          <h1>Tổng quan công ty</h1>
          <div className="meta">
            {monthLabel(month)}
            {period.partial ? ` · ${dataUntil(period.to)}` : ''} · {branches.length} cơ sở
          </div>
        </div>
      </div>
      {SECTIONS.map((s) => (
        <ReportSection
          key={s.key}
          tier="t1"
          k={s.key}
          {...(s.key === 'ketqua'
            ? { hint: 'Rê chuột vào một cơ sở để làm nổi trên mọi biểu đồ · bấm để mở chi tiết' }
            : {})}
        />
      ))}
    </>
  );
}

export function BranchDetailPage() {
  const { period, month, branch } = useReport();
  return (
    <>
      <div className="ph">
        <div>
          <h1>{branch?.name ?? 'Chi tiết cơ sở'}</h1>
          <div className="meta">
            {monthLabel(month)}
            {period.partial ? ` · ${dataUntil(period.to)}` : ''}
          </div>
        </div>
      </div>
      <BranchSections />
    </>
  );
}
