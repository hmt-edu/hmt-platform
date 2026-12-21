// Nội dung bốn phần của Chi tiết cơ sở (14.3). Kết quả và Tuyển sinh: hai lần gọi app.report_business; Tái tục & quy mô, Lớp dựng ở PR sau.
import { useEffect } from 'react';
import { ReportSection } from '../ReportPages';
import { useReport } from '../reportContext';
import { KetQuaCards } from './KetQuaSection';
import { TuyenSinhCards } from './TuyenSinhSection';
import { useT2Section, type KetQua, type TuyenSinh } from './useT2Data';

function ErrorCard({ onRetry }: { onRetry: () => void }) {
  return (
    <div className="card s12 hauto">
      <div className="ch-top">
        <span className="eb">Chưa tải được số liệu</span>
      </div>
      <div className="ch-f">
        Mạng chậm hoặc mất kết nối.{' '}
        <button type="button" className="lnk" onClick={onRetry}>
          Thử lại
        </button>
      </div>
    </div>
  );
}

export function BranchSections() {
  const { setBusy } = useReport();
  const kq = useT2Section<KetQua>('KET_QUA');
  const ts = useT2Section<TuyenSinh>('TUYEN_SINH');
  const busy = kq.isFetching || ts.isFetching;
  useEffect(() => setBusy(busy), [busy, setBusy]);
  return (
    <>
      <ReportSection tier="t2" k="ketqua">
        {kq.isError ? (
          <ErrorCard onRetry={() => void kq.refetch()} />
        ) : kq.data ? (
          <KetQuaCards kq={kq.data} ts={ts.data} />
        ) : undefined}
      </ReportSection>
      <ReportSection tier="t2" k="tuyensinh">
        {ts.isError ? (
          <ErrorCard onRetry={() => void ts.refetch()} />
        ) : ts.data ? (
          <TuyenSinhCards ts={ts.data} />
        ) : undefined}
      </ReportSection>
      <ReportSection tier="t2" k="taituc" />
      <ReportSection tier="t2" k="lop" />
    </>
  );
}
