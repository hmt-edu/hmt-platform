// Nội dung bốn phần của Chi tiết cơ sở (14.3): mỗi phần một lần gọi app.report_business (Kết quả, Tuyển sinh: mig 917;
// Tái tục, Lớp: mig 918), cộng một lần report_cohort và một lần report_class_table.
import { useEffect } from 'react';
import { ReportSection } from '../ReportPages';
import { ErrorCard, LoadingCard } from '../ReportState';
import { useReport } from '../reportContext';
import { KetQuaCards } from './KetQuaSection';
import { LopCards } from './LopSection';
import { TaiTucCards } from './TaiTucSection';
import { TuyenSinhCards } from './TuyenSinhSection';
import { useT2Section, type KetQua, type Lop, type TaiTuc, type TuyenSinh } from './useT2Data';

export function BranchSections() {
  const { setBusy, branch } = useReport();
  const kq = useT2Section<KetQua>('KET_QUA');
  const ts = useT2Section<TuyenSinh>('TUYEN_SINH');
  const tt = useT2Section<TaiTuc>('TAI_TUC');
  const lop = useT2Section<Lop>('LOP');
  const busy = kq.isFetching || ts.isFetching || tt.isFetching || lop.isFetching;
  // Tester 19:18: chưa có cơ sở thì các phần không tải (truy vấn tắt), để trống, không hiện khung xương mãi.
  const loading = branch == null ? null : <LoadingCard />;
  useEffect(() => setBusy(busy), [busy, setBusy]);
  return (
    <>
      <ReportSection tier="t2" k="ketqua">
        {kq.isError ? (
          <ErrorCard onRetry={() => void kq.refetch()} />
        ) : kq.data ? (
          <KetQuaCards kq={kq.data} />
        ) : (
          loading
        )}
      </ReportSection>
      <ReportSection tier="t2" k="tuyensinh">
        {ts.isError ? (
          <ErrorCard onRetry={() => void ts.refetch()} />
        ) : ts.data ? (
          <TuyenSinhCards ts={ts.data} />
        ) : (
          loading
        )}
      </ReportSection>
      <ReportSection tier="t2" k="taituc">
        {tt.isError ? (
          <ErrorCard onRetry={() => void tt.refetch()} />
        ) : tt.data ? (
          <TaiTucCards
            tt={tt.data}
            lop={lop.data}
            renewRevenue={
              kq.data
                ? kq.data.metrics.M01_DOANH_SO.parts.renew +
                  kq.data.metrics.M01_DOANH_SO.parts.renew_out
                : undefined
            }
          />
        ) : (
          loading
        )}
      </ReportSection>
      <ReportSection tier="t2" k="lop">
        {lop.isError ? (
          <ErrorCard onRetry={() => void lop.refetch()} />
        ) : lop.data ? (
          <LopCards lop={lop.data} />
        ) : (
          loading
        )}
      </ReportSection>
    </>
  );
}
