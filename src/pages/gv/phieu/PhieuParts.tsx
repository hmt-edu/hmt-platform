// Phần chung của ba mẫu phiếu gửi phụ huynh (artifact 15/12): nền, đầu trang (logo thật, khẩu hiệu, chip buổi), dải cam, bốn thẻ thông tin,
// khối nội dung buổi, khối lời nhắn và chân trang. Cấu trúc và lớp CSS giữ đúng artifact (phieu.css).
import { Fragment, type CSSProperties, type ReactNode } from 'react';
import logoUrl from '../../../../design/hmt-platform/assets/hmt-logo-cropped.svg';
import { ART } from './phieuArt';
import type { PhieuHead } from './parentReport';
import './phieu.css';

/** Gốc phiếu khổ 794px. `exportKey` (data-phieu) để hàm xuất tìm đúng phần tử cần chụp. */
export function PhieuSheet({
  children,
  label,
  exportKey,
}: {
  children: ReactNode;
  label: string;
  exportKey?: string | undefined;
}) {
  return (
    <section className="pnx" aria-label={label} data-phieu={exportKey}>
      <svg
        className="bg"
        viewBox="0 0 794 1300"
        preserveAspectRatio="xMidYMax slice"
        aria-hidden="true"
      >
        {ART.nenGoc}
      </svg>
      {children}
    </section>
  );
}

export function PhieuTop({ chip }: { chip: string }) {
  return (
    <div className="top">
      <div className="brand">
        <img className="brand-logo" src={logoUrl} alt="Hòa Ma Toán" />
        <div>
          <div className="brand-name">HÒA MA TOÁN</div>
          <div className="brand-sub">
            Học tập = niềm vui, tiến bộ = năng lực, chinh phục ∀ cuộc thi
          </div>
        </div>
      </div>
      <div className="chip-buoi">{chip}</div>
    </div>
  );
}

/** Dải cam: tiêu đề phiếu và ô trắng (Học sinh: TÊN / Lớp: MÃ). */
export function PhieuBanner({
  title,
  label,
  value,
  avatar,
}: {
  title: string;
  label: string;
  value: string;
  avatar: 'hocSinh' | 'lop';
}) {
  return (
    <div className="banner">
      <span className="bl bl-nv-tl" />
      <span className="bl bl-vg-tr" />
      <span className="bl bl-vg-bl" />
      <span className="bl bl-nv-br" />
      <svg
        style={{ position: 'absolute', left: '28px', top: '12px', transform: 'rotate(-14deg)' }}
        width="46"
        height="58"
        viewBox="0 0 46 58"
        aria-hidden="true"
      >
        {ART.compa}
      </svg>
      <svg
        style={{ position: 'absolute', right: '26px', top: '16px', opacity: '.9' }}
        width="58"
        height="46"
        viewBox="0 0 58 46"
        aria-hidden="true"
      >
        {ART.mayBay}
      </svg>
      <svg
        style={{ position: 'absolute', left: '22px', bottom: '14px', transform: 'rotate(-12deg)' }}
        width="44"
        height="52"
        viewBox="0 0 44 52"
        aria-hidden="true"
      >
        {ART.soTay}
      </svg>
      <svg
        style={{ position: 'absolute', right: '20px', bottom: '12px' }}
        width="56"
        height="50"
        viewBox="0 0 56 50"
        aria-hidden="true"
      >
        {ART.thuocKe}
      </svg>
      <svg
        style={{ position: 'absolute', left: '118px', top: '22px' }}
        width="16"
        height="16"
        viewBox="0 0 24 24"
        aria-hidden="true"
      >
        {ART.sao4}
      </svg>
      <svg
        style={{ position: 'absolute', right: '118px', top: '58px' }}
        width="12"
        height="12"
        viewBox="0 0 24 24"
        aria-hidden="true"
      >
        {ART.sao4Nho}
      </svg>
      <svg
        style={{ position: 'absolute', right: '88px', bottom: '36px' }}
        width="13"
        height="13"
        viewBox="0 0 24 24"
        aria-hidden="true"
      >
        {ART.sao4}
      </svg>
      <svg
        style={{ position: 'absolute', left: '96px', bottom: '44px' }}
        width="10"
        height="10"
        viewBox="0 0 24 24"
        aria-hidden="true"
      >
        {ART.sao4Nho}
      </svg>
      <svg
        style={{ position: 'absolute', right: '150px', bottom: '20px' }}
        width="14"
        height="14"
        viewBox="0 0 14 14"
        aria-hidden="true"
      >
        {ART.vongTron}
      </svg>
      <h1>
        <Medal size={40} />
        {title}
        <Medal size={40} />
      </h1>
      <div
        className="hs-box"
        style={{ justifyContent: 'center', width: 'max-content', maxWidth: '470px' }}
      >
        <span className="av">
          <svg width="26" height="26" viewBox="0 0 24 24" aria-hidden="true">
            {avatar === 'lop' ? ART.icoLop : ART.muTotNghiep}
          </svg>
        </span>
        <div>
          <span className="hs-label">{label}: </span>
          <span className="hs-name">{value}</span>
        </div>
      </div>
    </div>
  );
}

export function Medal({ size, className = 'medal' }: { size: number; className?: string }) {
  return (
    <svg className={className} width={size} height={size} viewBox="0 0 48 48" aria-hidden="true">
      {ART.huyChuong}
    </svg>
  );
}

function Info({
  icon,
  k,
  v,
  ok = false,
  star = 20,
}: {
  icon: ReactNode;
  k: string;
  v: ReactNode;
  ok?: boolean;
  star?: number | undefined;
}) {
  return (
    <div className={ok ? 'info ok' : 'info'}>
      <span className="ico">
        <svg width="34" height="34" viewBox="0 0 34 34" aria-hidden="true">
          {icon}
        </svg>
      </span>
      <div>
        <div className="info-k">{k}</div>
        <div className="info-v">{v}</div>
      </div>
      {ok && (
        <span className="ico-phai">
          <svg width={star} height={star} viewBox="0 0 32 32" aria-hidden="true">
            {ART.saoVang}
          </svg>
        </span>
      )}
    </div>
  );
}

/**
 * Mã lớp đầy đủ (CS5-2627-TOAN-K06-CB-S-018) dài hơn thẻ: cho xuống dòng ngay sau mỗi «-» (Ra soát 10:19 16/12: thẻ tràn 17px, ảnh xuất
 * gửi phụ huynh bị cắt thẻ Điểm danh). Không rút gọn mã để phụ huynh vẫn đối chiếu được.
 */
function DashBreak({ text }: { text: string }) {
  const parts = text.split('-');
  return parts.map((part, i) => (
    <Fragment key={i}>
      {part}
      {i < parts.length - 1 && (
        <>
          -<wbr />
        </>
      )}
    </Fragment>
  ));
}

/** Bốn thẻ: Mã lớp, Cơ sở, Giáo viên, Điểm danh (thẻ xanh); bốn cột bằng nhau, chữ dài xuống dòng trong thẻ, không tràn. */
export function PhieuInfoRow({
  head,
  attendance,
  star,
}: {
  head: PhieuHead;
  attendance: string;
  /** Phiếu nhận xét vẽ sao 26px, hai mẫu kia 20px (artifact). */
  star?: number | undefined;
}) {
  return (
    <div className="info-row">
      <Info icon={ART.icoMaLop} k="Mã lớp:" v={<DashBreak text={head.classCode} />} />
      <Info icon={ART.icoCoSo} k="Cơ sở" v={head.branchName} />
      <Info icon={ART.icoGiaoVien} k="Giáo viên" v={head.teacherName} />
      <Info icon={ART.icoDiemDanh} k="Điểm danh" v={attendance} ok star={star} />
    </div>
  );
}

/** Thẻ trắng có biểu tượng, tiêu đề cam viết hoa và các dòng chữ. */
export function PhieuThe({
  icon,
  title,
  children,
}: {
  icon: ReactNode;
  title: string;
  children: ReactNode;
}) {
  return (
    <div className="the">
      <div className="the-dau">
        <span>
          <svg width="40" height="40" viewBox="0 0 34 34" aria-hidden="true">
            {icon}
          </svg>
        </span>
        <div>
          <div className="the-tieude">{title}</div>
          {children}
        </div>
      </div>
    </div>
  );
}

/** «Nội dung buổi học»: ẩn khi giáo viên chưa nhập dòng nào (không bịa). */
export function PhieuNoiDung({ head }: { head: PhieuHead }) {
  if (head.contentLines.length === 0) return null;
  return (
    <>
      <h2 className="muc">Nội dung buổi học</h2>
      <PhieuThe icon={ART.icoNoiDung} title={head.contentTitle}>
        {head.contentLines.map((line, i) => (
          <p key={i}>{line}</p>
        ))}
      </PhieuThe>
    </>
  );
}

export function TitleSparkles() {
  return (
    <span className="muc-sao">
      <svg width="20" height="20" viewBox="0 0 24 24" aria-hidden="true">
        {ART.saoTieuDe}
      </svg>
      <svg width="13" height="13" viewBox="0 0 24 24" aria-hidden="true">
        {ART.saoTieuDe}
      </svg>
    </span>
  );
}

/** Bài tập về nhà buổi tới (thẻ cam nhạt). */
export function BaiTapMoi({ text, style }: { text: string; style?: CSSProperties }) {
  return (
    <div className="bt moi" style={style}>
      <span>
        <svg width="40" height="40" viewBox="0 0 34 34" aria-hidden="true">
          {ART.icoBtMoi}
        </svg>
      </span>
      <div>
        <div className="bt-tieude">Bài tập về nhà buổi tới</div>
        <p>
          <strong>{text}</strong> — Nộp trước buổi học sau.
        </p>
      </div>
    </div>
  );
}

/** Khối lời nhắn (viền cam, tim, bút chì). */
export function LoiNhan({ title, text, note }: { title: string; text: string; note?: string }) {
  return (
    <>
      <h2 className="muc">{title}</h2>
      <div className="nhan">
        <span className="bong">
          <svg width="40" height="40" viewBox="0 0 34 34" aria-hidden="true">
            {ART.icoLoiNhan}
          </svg>
        </span>
        <div>
          <div className="nhan-tieude">{title}</div>
          <p>{text}</p>
          {note && <div className="ghi">{note}</div>}
        </div>
        <span className="deco">
          <span className="h">
            <svg width="26" height="24" viewBox="0 0 26 24" aria-hidden="true">
              {ART.traiTim}
            </svg>
          </span>
          <span className="sp1">
            <svg width="12" height="12" viewBox="0 0 24 24" aria-hidden="true">
              {ART.saoNhan}
            </svg>
          </span>
          <span className="p">
            <svg width="44" height="44" viewBox="0 0 44 44" aria-hidden="true">
              {ART.butChi}
            </svg>
          </span>
        </span>
      </div>
    </>
  );
}

export function PhieuFooter({ name }: { name: string }) {
  return (
    <>
      <div className="orn">
        <span className="ol" />
        <i className="od" />
        <svg width="12" height="12" viewBox="0 0 12 12" aria-hidden="true">
          {ART.chamHoa}
        </svg>
        <svg width="18" height="18" viewBox="0 0 18 18" aria-hidden="true">
          {ART.matTroi}
        </svg>
        <svg width="12" height="12" viewBox="0 0 12 12" aria-hidden="true">
          {ART.chamHoa}
        </svg>
        <i className="od" />
        <span className="ol" />
      </div>
      <div className="chan">
        <span className="trai">Hòa Ma Toán • {name}</span>
        <span className="phai">
          Trân trọng đồng hành cùng gia đình.{' '}
          <svg width="13" height="12" viewBox="0 0 26 24" aria-hidden="true">
            {ART.traiTim}
          </svg>
        </span>
      </div>
    </>
  );
}
