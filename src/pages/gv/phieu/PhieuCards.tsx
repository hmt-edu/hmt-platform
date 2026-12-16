// Ba mẫu phiếu gửi phụ huynh dựng đúng artifact anh Trường duyệt 15/12 (PhieuNhanXet, KetQuaKiemTra, BaoCaoLop).
// Nội dung do parentReport.ts dựng sẵn; ở đây chỉ vẽ. Số trong artifact là minh hoạ, không chép.
import type { CSSProperties } from 'react';
import { ART } from './phieuArt';
import {
  BaiTapMoi,
  LoiNhan,
  Medal,
  PhieuBanner,
  PhieuFooter,
  PhieuInfoRow,
  PhieuNoiDung,
  PhieuSheet,
  PhieuThe,
  PhieuTop,
  TitleSparkles,
} from './PhieuParts';
import type {
  BaoCaoLopData,
  KetQuaKiemTraData,
  PhieuEm,
  PhieuGroup,
  PhieuNhanXetData,
  PhieuRow,
} from './parentReport';

type ExportKey = string | undefined;

const GROUP_LOOK: Record<string, { col: string; icon: keyof typeof ART }> = {
  THAI_DO: { col: 'c1', icon: 'icoThaiDo' },
  TIEP_THU: { col: 'c2', icon: 'icoKienThuc' },
  VAN_DUNG: { col: 'c3', icon: 'icoKyNang' },
};
const LOW_LEVEL = 3; // allow-number: artifact tô vàng ô mức 3 trở xuống (lớp .m3), mức 4–5 giữ màu nhóm

function Row({ row }: { row: PhieuRow }) {
  return (
    <div className="tc">
      <div className="tc-hang">
        <div>
          <div className="tc-ten">{row.name}</div>
          {row.desc && <div className="tc-muc">{row.desc}</div>}
          {row.score !== null && <div className="sao">{'★'.repeat(row.score)}</div>}
        </div>
        {row.score !== null ? (
          <span className={row.score <= LOW_LEVEL ? 'diem m3' : 'diem'}>{row.score}</span>
        ) : (
          <span className="chua">{row.chip}</span>
        )}
      </div>
    </div>
  );
}

function Column({ group, rows }: { group: PhieuGroup; rows: number }) {
  const look = GROUP_LOOK[group.code] ?? { col: 'c1', icon: 'icoThaiDo' };
  return (
    <div className={`cot ${look.col}`} style={{ gridRow: `span ${rows + 1}` }}>
      <div className="cot-dau">
        <svg width="24" height="24" viewBox="0 0 24 24" aria-hidden="true">
          {ART[look.icon]}
        </svg>
        {group.label}
        <span className="sp">
          <svg width="13" height="13" viewBox="0 0 24 24" aria-hidden="true">
            {ART.sao4}
          </svg>
          <svg
            style={{ marginTop: '9px' }}
            width="9"
            height="9"
            viewBox="0 0 24 24"
            aria-hidden="true"
          >
            {ART.sao4Nho}
          </svg>
        </span>
      </div>
      {group.rows.map((row) => (
        <Row key={row.criterionId} row={row} />
      ))}
    </div>
  );
}

export function PhieuNhanXet({
  data,
  exportKey,
}: {
  data: PhieuNhanXetData;
  exportKey?: ExportKey;
}) {
  const rows = Math.max(0, ...data.groups.map((g) => g.rows.length));
  const hasHomework = data.prevHomework !== null || data.nextHomework !== null;
  return (
    <PhieuSheet label={`Phiếu nhận xét học tập · ${data.studentName}`} exportKey={exportKey}>
      <PhieuTopAndBanner data={data} title="Phiếu nhận xét học tập" />
      <PhieuInfoRow head={data.head} attendance={data.attendance} star={26} />
      <PhieuNoiDung head={data.head} />
      {data.groups.length > 0 && (
        <>
          <h2 className="muc hoa">
            Nhận xét theo từng tiêu chí
            <TitleSparkles />
          </h2>
          <div className="muc-phu">Thang điểm 1 – 5 · mỗi mức có mô tả riêng theo tiêu chí</div>
          <div className="cot3" style={{ gridTemplateRows: `auto repeat(${rows}, auto)` }}>
            {data.groups.map((g) => (
              <Column key={g.code} group={g} rows={rows} />
            ))}
          </div>
        </>
      )}
      {hasHomework && (
        <>
          <h2 className="muc">Hoạt động &amp; Bài tập</h2>
          <div
            className="cot2"
            style={
              data.prevHomework && data.nextHomework ? undefined : { gridTemplateColumns: '1fr' }
            }
          >
            {data.prevHomework && (
              <div className="bt xong">
                <span>
                  <svg width="40" height="40" viewBox="0 0 34 34" aria-hidden="true">
                    {ART.icoBtXong}
                  </svg>
                </span>
                <div>
                  <div className="bt-tieude">Bài tập về nhà buổi trước</div>
                  <ul>
                    <li>
                      Trạng thái: <strong>{data.prevHomework.status}</strong>
                    </li>
                    {data.prevHomework.score && (
                      <li>
                        Điểm số:{' '}
                        <strong>
                          {data.prevHomework.score}
                          {data.prevHomework.label && ` (${data.prevHomework.label})`}
                        </strong>
                      </li>
                    )}
                  </ul>
                </div>
                {data.prevHomework.done && (
                  <span className="huy">
                    <Medal size={52} />
                  </span>
                )}
              </div>
            )}
            {data.nextHomework && <BaiTapMoi text={data.nextHomework} />}
          </div>
        </>
      )}
      {data.message && <LoiNhan title="Lời nhắn gửi phụ huynh" text={data.message} />}
      <PhieuFooter name="Phiếu nhận xét học tập" />
    </PhieuSheet>
  );
}

function PhieuTopAndBanner({ data, title }: { data: PhieuEm; title: string }) {
  return (
    <>
      <PhieuTop chip={data.head.chip} />
      <PhieuBanner
        title={title}
        label="Học sinh"
        value={data.studentName.toLocaleUpperCase('vi-VN')}
        avatar="hocSinh"
      />
    </>
  );
}

export function KetQuaKiemTra({
  data,
  exportKey,
}: {
  data: KetQuaKiemTraData;
  exportKey?: ExportKey;
}) {
  const sparkle = (style: CSSProperties, size: number) => (
    <svg width={size} height={size} viewBox="0 0 24 24" aria-hidden="true" style={style}>
      {ART.sao4}
    </svg>
  );
  return (
    <PhieuSheet label={`Kết quả kiểm tra · ${data.studentName}`} exportKey={exportKey}>
      <PhieuTopAndBanner data={data} title="Kết quả kiểm tra" />
      <PhieuInfoRow head={data.head} attendance={data.attendance} />
      <PhieuThe icon={ART.icoKiemTra} title={data.scopeTitle}>
        {data.scopeText && <p>Phạm vi: {data.scopeText}</p>}
      </PhieuThe>
      <h2 className="muc hoa">
        Kết quả bài kiểm tra
        <TitleSparkles />
      </h2>
      <div className="tong">
        <div className="tong-hop">
          <span className="cup">
            <svg width="92" height="92" viewBox="0 0 92 92" aria-hidden="true">
              {ART.cup}
            </svg>
          </span>
          <span className="s1">{sparkle({}, 14)}</span>
          <span className="s2">{sparkle({}, 20)}</span>
          <span className="s3">{sparkle({}, 10)}</span>
          <div className="tong-nhan">TỔNG ĐIỂM</div>
          <div className="tong-so">
            {data.total === null
              ? 'Chưa chấm'
              : data.max
                ? `${data.total} / ${data.max}`
                : data.total}
          </div>
        </div>
        <div className="kq3">
          {/* Xếp loại do máy chủ tính theo ngưỡng tham số (mig 886); chưa chấm, chưa đặt thang thì «—». */}
          <div className="kq luc">
            <span className="kq-ico">
              <svg width="22" height="22" viewBox="0 0 24 24" aria-hidden="true">
                {ART.icoXepLoai}
              </svg>
            </span>
            <div className="kq-k">Xếp loại</div>
            <div className="kq-v">{data.rank ?? '—'}</div>
          </div>
          <div className="kq navy">
            <span className="kq-ico">
              <svg width="22" height="22" viewBox="0 0 24 24" aria-hidden="true">
                {ART.icoTbLop}
              </svg>
            </span>
            <div className="kq-k">Điểm trung bình lớp</div>
            <div className="kq-v">
              {data.classAvg ?? '—'}
              {data.max && <small> / {data.max}</small>}
            </div>
          </div>
          <div className="kq cam">
            <span className="kq-ico">
              <svg width="22" height="22" viewBox="0 0 24 24" aria-hidden="true">
                {ART.icoCaoNhat}
              </svg>
            </span>
            <div className="kq-k">Điểm cao nhất lớp</div>
            <div className="kq-v">
              {data.classMax ?? '—'}
              {data.max && <small> / {data.max}</small>}
            </div>
          </div>
        </div>
      </div>
      {data.message && <LoiNhan title="Lời nhắn gửi phụ huynh" text={data.message} />}
      <PhieuFooter name="Kết quả kiểm tra" />
    </PhieuSheet>
  );
}

const TB_TICKS = [1, 2, 3, 4, 5]; // allow-number: mốc trục thang nhận xét 1–5 (R-V2-19)
const PERCENT = 100; // allow-number: đổi tỉ lệ ra phần trăm vị trí mốc
const TB_ROW: Record<string, string> = { THAI_DO: 'r1', TIEP_THU: 'r2', VAN_DUNG: 'r3' };
const TB_ICON: Record<string, keyof typeof ART> = {
  THAI_DO: 'icoTbThaiDo',
  TIEP_THU: 'icoTbKienThuc',
  VAN_DUNG: 'icoTbKyNang',
};

export function BaoCaoLop({ data, exportKey }: { data: BaoCaoLopData; exportKey?: ExportKey }) {
  const top = TB_TICKS[TB_TICKS.length - 1] ?? 1;
  return (
    <PhieuSheet label={`Báo cáo buổi học của lớp ${data.head.classCode}`} exportKey={exportKey}>
      <PhieuTop chip={data.head.chip} />
      <PhieuBanner
        title="Báo cáo buổi học của lớp"
        label="Lớp"
        value={data.head.classCode}
        avatar="lop"
      />
      <PhieuInfoRow head={data.head} attendance={data.attendance} />
      <PhieuNoiDung head={data.head} />
      {data.groups.length > 0 && (
        <>
          <h2 className="muc hoa">
            Điểm trung bình nhận xét của lớp
            <TitleSparkles />
          </h2>
          <div className="muc-phu">Trung bình cả lớp theo 3 nhóm tiêu chí · Thang điểm 1 – 5</div>
          <div className="tb-khung">
            <div className="tb-thang">
              <span />
              <span />
              <div className="tb-moc2">
                {TB_TICKS.map((t) => (
                  <span key={t} style={{ left: `${(t / top) * PERCENT}%` }}>
                    {t}
                  </span>
                ))}
              </div>
              <span />
            </div>
            <div className="tb-wrap">
              <div className="tb-luoi" style={{ left: '172px', right: '62px' }}>
                {TB_TICKS.map((t) => (
                  <i key={t} style={{ left: `${(t / top) * PERCENT}%` }} />
                ))}
              </div>
              {data.groups.map((g) => (
                <div key={g.code} className={`tb-hang ${TB_ROW[g.code] ?? 'r1'}`}>
                  <div className="tb-ten">
                    <svg width="20" height="20" viewBox="0 0 24 24" aria-hidden="true">
                      {ART[TB_ICON[g.code] ?? 'icoTbThaiDo']}
                    </svg>
                    {g.label}
                  </div>
                  <div className="tb-so">{g.avg} / 5</div>
                  <div className="tb-rail">
                    <div className="tb-fill" style={{ width: `${g.percent}%` }}>
                      {g.percent}%
                    </div>
                  </div>
                  {/* Xếp loại TB nhóm do máy chủ tính theo ngưỡng tham số (mig 886). */}
                  {g.rank ? <div className="tb-xl">{g.rank}</div> : <span />}
                </div>
              ))}
            </div>
          </div>
        </>
      )}
      {data.nextHomework && (
        <>
          <h2 className="muc">Bài tập về nhà</h2>
          <BaiTapMoi
            text={data.nextHomework}
            style={{ marginBottom: '18px', minHeight: 0, alignItems: 'center' }}
          />
        </>
      )}
      {data.classComment && (
        <LoiNhan
          title="Nhận xét chung cả lớp"
          text={data.classComment}
          note="Nhận xét mang tính đồng hành và khích lệ."
        />
      )}
      <PhieuFooter name="Báo cáo lớp" />
    </PhieuSheet>
  );
}

/** Phiếu một em theo loại buổi. */
export function PhieuEmView({ data, exportKey }: { data: PhieuEm; exportKey?: ExportKey }) {
  return data.kind === 'KIEM_TRA' ? (
    <KetQuaKiemTra data={data} exportKey={exportKey} />
  ) : (
    <PhieuNhanXet data={data} exportKey={exportKey} />
  );
}
