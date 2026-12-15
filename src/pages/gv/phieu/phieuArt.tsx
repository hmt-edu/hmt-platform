// Hình trang trí của ba mẫu phiếu gửi phụ huynh: chép nguyên SVG trong artifact anh Trường duyệt 15/12 (HOP-THU/THIET-KE-PHIEU-NX),
// chỉ đổi thuộc tính sang cú pháp JSX. Mỗi mục là phần ruột của một thẻ <svg>; khung (cỡ, viewBox, vị trí) ở nơi dùng.
// Toạ độ là số vẽ hình, không phải số nghiệp vụ.
import type { ReactElement } from 'react';

export const ART = {
  nenGoc: (
    <>
      <g fill="none" stroke="#E2B58E" strokeOpacity=".55" strokeWidth="1.6">
        <path d="M610 8c40 30 110 34 176 10" />
        <circle cx="640" cy="40" r="22" />
        <path d="M-10 250c60-20 70 60 20 90" />
        <path d="M20 150l14 0M27 143l0 14" />
        <path d="M752 330l14 14M766 330l-14 14" />
        <path d="M776 64l0 18M767 73l18 0" />
        <path d="M-6 1210c40-50 120-40 150-6" />
        <path d="M700 1240c30 20 70 22 100 4" />
      </g>
      <g
        fill="#E2B58E"
        fillOpacity=".6"
        fontFamily="Georgia,serif"
        fontSize="26"
        fontStyle="italic"
      >
        <text x="16" y="1120">
          &#960;
        </text>
        <text x="54" y="1286">
          &#8730;
        </text>
        <text x="760" y="214">
          &#247;
        </text>
        <text x="764" y="430">
          &#215;
        </text>
      </g>
      <g fill="none" stroke="#E2B58E" strokeOpacity=".6" strokeWidth="2">
        <path d="M14 1240l14 14M28 1240l-14 14" />
        <path d="M80 1264l12 0M86 1258l0 12" />
      </g>
    </>
  ),
  compa: (
    <>
      <circle cx="23" cy="8" r="4.5" fill="#fff" stroke="#1F3A5F" strokeWidth="2" />
      <path d="M21 12L9 52M25 12l12 40" stroke="#fff" strokeWidth="3" strokeLinecap="round" />
      <path d="M14 34h18" stroke="#FFC845" strokeWidth="2.4" strokeLinecap="round" />
      <path d="M9 52l-1 5M37 52l1 5" stroke="#FFC845" strokeWidth="2" strokeLinecap="round" />
    </>
  ),
  mayBay: (
    <>
      <path
        d="M2 20L56 2 40 44 28 28z"
        fill="none"
        stroke="#fff"
        strokeWidth="2.2"
        strokeLinejoin="round"
      />
      <path
        d="M56 2L28 28l-2 14 8-10"
        fill="none"
        stroke="#fff"
        strokeWidth="2.2"
        strokeLinejoin="round"
      />
    </>
  ),
  soTay: (
    <>
      <rect
        x="6"
        y="4"
        width="34"
        height="44"
        rx="4"
        fill="#F3A541"
        stroke="#B9661A"
        strokeWidth="2"
      />
      <rect x="13" y="12" width="20" height="8" rx="1.5" fill="#FFE7C2" />
      <path
        d="M6 10h-4M6 18h-4M6 26h-4M6 34h-4M6 42h-4"
        stroke="#1F3A5F"
        strokeWidth="2.4"
        strokeLinecap="round"
      />
    </>
  ),
  thuocKe: (
    <>
      <path
        d="M4 46L52 46 52 4z"
        fill="#FFC845"
        stroke="#B9781A"
        strokeWidth="2"
        strokeLinejoin="round"
      />
      <path d="M40 40L46 40 46 30z" fill="#1F3A5F" />
      <path d="M16 46v-4M24 46v-6M32 46v-4M40 46v-6" stroke="#B9781A" strokeWidth="1.6" />
    </>
  ),
  sao4: (
    <>
      <path
        d="M12 1.5c.9 5.6 4.9 9.6 10.5 10.5-5.6.9-9.6 4.9-10.5 10.5C11.1 16.9 7.1 12.9 1.5 12 7.1 11.1 11.1 7.1 12 1.5z"
        fill="#FFE08A"
      />
    </>
  ),
  sao4Nho: (
    <>
      <path
        d="M12 1.5c.9 5.6 4.9 9.6 10.5 10.5-5.6.9-9.6 4.9-10.5 10.5C11.1 16.9 7.1 12.9 1.5 12 7.1 11.1 11.1 7.1 12 1.5z"
        fill="#fff"
      />
    </>
  ),
  vongTron: (
    <>
      <circle cx="7" cy="7" r="5" fill="none" stroke="#FFE08A" strokeWidth="2" />
    </>
  ),
  huyChuong: (
    <>
      <path d="M15 26l-5 15 6-3 4 5 4-14z" fill="#1F3A5F" />
      <path d="M33 26l5 15-6-3-4 5-4-14z" fill="#E05A18" />
      <circle cx="24" cy="19" r="14" fill="#F6B93B" stroke="#C98A12" strokeWidth="1.5" />
      <circle cx="24" cy="19" r="10" fill="#FFD66B" stroke="#E0A526" strokeWidth="1" />
      <path
        d="M24 12.3l2 4.1 4.5.6-3.3 3.1.8 4.5-4-2.2-4 2.2.8-4.5-3.3-3.1 4.5-.6z"
        fill="#fff"
        stroke="#E0A526"
        strokeWidth=".6"
      />
    </>
  ),
  muTotNghiep: (
    <>
      <g fill="none" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round">
        <path d="M1.5 9.5L12 4.5l10.5 5L12 14.5z" fill="#1F3A5F" stroke="#1F3A5F" />
        <path
          d="M6 11.7v4.6c0 1.6 2.7 3.2 6 3.2s6-1.6 6-3.2v-4.6"
          fill="#DCE8F7"
          stroke="#1F3A5F"
        />
        <path d="M21 10v5.5" stroke="#E39B12" />
        <circle cx="21" cy="16.8" r="1.3" fill="#E39B12" stroke="none" />
      </g>
    </>
  ),
  icoMaLop: (
    <>
      <rect width="34" height="34" rx="10" fill="#FFF1E6" />
      <g
        transform="translate(5 5)"
        fill="none"
        strokeWidth="1.9"
        strokeLinecap="round"
        strokeLinejoin="round"
      >
        <rect x="2.5" y="5" width="19" height="14" rx="3" fill="#FFE1C9" stroke="#E8601C" />
        <path d="M8.5 9l-1 6M12.5 9l-1 6M6.5 10.8h7M6 13.2h7" stroke="#E8601C" />
        <path d="M16 10h3M16 13.5h2" stroke="#E8601C" />
      </g>
    </>
  ),
  icoCoSo: (
    <>
      <rect width="34" height="34" rx="10" fill="#EAF0F7" />
      <g
        transform="translate(5 5)"
        fill="none"
        strokeWidth="1.9"
        strokeLinecap="round"
        strokeLinejoin="round"
      >
        <path d="M3 20.5h18" stroke="#1F3A5F" />
        <path d="M5 20.5v-9l7-4.5 7 4.5v9" fill="#DCE8F7" stroke="#1F3A5F" />
        <path d="M10 20.5v-4.5h4v4.5" fill="#fff" stroke="#1F3A5F" />
        <path d="M12 7V2.5l3.5 1.2L12 5" fill="#FFD3B5" stroke="#E8601C" />
        <circle cx="12" cy="12" r="1.5" fill="#1F3A5F" stroke="none" />
      </g>
    </>
  ),
  icoGiaoVien: (
    <>
      <rect width="34" height="34" rx="10" fill="#E6F6EF" />
      <g
        transform="translate(5 5)"
        fill="none"
        strokeWidth="1.9"
        strokeLinecap="round"
        strokeLinejoin="round"
      >
        <rect x="10" y="3" width="11.5" height="8.5" rx="1.5" fill="#E3F4EC" stroke="#12946A" />
        <path d="M13 9l2-2 1.8 1.5 2.2-2.5" stroke="#12946A" />
        <circle cx="6.5" cy="9" r="2.8" fill="#FFE1C9" stroke="#1F3A5F" />
        <path d="M2 21c0-4 2-6.2 4.5-6.2S11 17 11 21" fill="#DCE8F7" stroke="#1F3A5F" />
        <path d="M9.5 15.5l3-2.5" stroke="#1F3A5F" />
      </g>
    </>
  ),
  icoDiemDanh: (
    <>
      <rect width="34" height="34" rx="10" fill="#fff" />
      <g
        transform="translate(5 5)"
        fill="none"
        strokeWidth="1.9"
        strokeLinecap="round"
        strokeLinejoin="round"
      >
        <circle cx="12" cy="12" r="9" fill="#C9EEDD" stroke="#12946A" />
        <path d="M7.8 12.3l2.8 2.8 5.6-5.8" stroke="#12946A" strokeWidth="2.3" />
      </g>
    </>
  ),
  saoVang: (
    <>
      <path
        d="M16 3l3.9 8 8.8 1.2-6.4 6.1 1.6 8.7L16 22.8 8.1 27l1.6-8.7-6.4-6.1L12.1 11z"
        fill="#FFC845"
        stroke="#D9951A"
        strokeWidth="1.4"
        strokeLinejoin="round"
      />
    </>
  ),
  icoNoiDung: (
    <>
      <rect width="34" height="34" rx="10" fill="#FFF1E6" />
      <g
        transform="translate(5 5)"
        fill="none"
        strokeWidth="1.9"
        strokeLinecap="round"
        strokeLinejoin="round"
      >
        <path
          d="M12 6.5C9.5 4.8 6 4.5 3 5.5v13c3-1 6.5-.7 9 1 2.5-1.7 6-2 9-1v-13c-3-1-6.5-.7-9 1z"
          fill="#FFE1C9"
          stroke="#E8601C"
        />
        <path d="M12 6.5v13" stroke="#E8601C" />
        <path d="M15.5 5v6l1.6-1.2L18.7 11V4.8" fill="#E8601C" stroke="#E8601C" strokeWidth="1.2" />
      </g>
    </>
  ),
  saoTieuDe: (
    <>
      <path
        d="M12 1.5c.9 5.6 4.9 9.6 10.5 10.5-5.6.9-9.6 4.9-10.5 10.5C11.1 16.9 7.1 12.9 1.5 12 7.1 11.1 11.1 7.1 12 1.5z"
        fill="#FFC845"
      />
    </>
  ),
  icoThaiDo: (
    <>
      <g fill="none" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round">
        <circle cx="12" cy="12" r="9" fill="rgba(255,255,255,.18)" stroke="#fff" />
        <path d="M8.3 14.2c.9 1.5 2.2 2.3 3.7 2.3s2.8-.8 3.7-2.3" stroke="#fff" />
        <circle cx="9" cy="9.8" r="1.2" fill="#fff" stroke="none" />
        <circle cx="15" cy="9.8" r="1.2" fill="#fff" stroke="none" />
      </g>
    </>
  ),
  icoKienThuc: (
    <>
      <g fill="none" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round">
        <path d="M9 17.5h6M9.8 20.5h4.4" stroke="#fff" />
        <path
          d="M12 3a6.3 6.3 0 00-3.8 11.3c.6.5.8 1.2.8 1.9V17h6v-.8c0-.7.3-1.4.8-1.9A6.3 6.3 0 0012 3z"
          fill="rgba(255,255,255,.18)"
          stroke="#fff"
        />
        <path d="M12 7.5v3.5M10.3 9.3h3.4" stroke="#FFE08A" />
      </g>
    </>
  ),
  icoKyNang: (
    <>
      <g fill="none" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round">
        <path
          d="M9.5 3.5h5v3a2 2 0 103 0v-3h0v0M3.5 9.5h3a2 2 0 110 4h-3"
          stroke="#fff"
          opacity="0"
        />
        <path
          d="M4 4h6v2.2a1.8 1.8 0 103.6 0V4H20v6.4h-2.2a1.8 1.8 0 100 3.6H20V20h-6.4v-2.2a1.8 1.8 0 10-3.6 0V20H4v-6h2.2a1.8 1.8 0 100-3.6H4z"
          fill="rgba(255,255,255,.18)"
          stroke="#fff"
        />
      </g>
    </>
  ),
  icoBtXong: (
    <>
      <rect width="34" height="34" rx="10" fill="#fff" />
      <g
        transform="translate(5 5)"
        fill="none"
        strokeWidth="1.9"
        strokeLinecap="round"
        strokeLinejoin="round"
      >
        <rect x="4.5" y="4" width="15" height="17.5" rx="2.5" fill="#C9EEDD" stroke="#12946A" />
        <rect x="8.5" y="2.5" width="7" height="3.5" rx="1.2" fill="#fff" stroke="#12946A" />
        <path d="M8.5 13.2l2.5 2.5 4.6-4.8" stroke="#12946A" strokeWidth="2.2" />
      </g>
    </>
  ),
  icoBtMoi: (
    <>
      <rect width="34" height="34" rx="10" fill="#fff" />
      <g
        transform="translate(5 5)"
        fill="none"
        strokeWidth="1.9"
        strokeLinecap="round"
        strokeLinejoin="round"
      >
        <rect x="3.5" y="4" width="14" height="17.5" rx="2.5" fill="#FFE1C9" stroke="#E8601C" />
        <rect x="7" y="2.5" width="7" height="3.5" rx="1.2" fill="#fff" stroke="#E8601C" />
        <path d="M7 10.5h7M7 14h4.5" stroke="#E8601C" />
        <path
          d="M13.5 20l.8-3.3 6-6 2.5 2.5-6 6z"
          fill="#FFF3D6"
          stroke="#1F3A5F"
          strokeWidth="1.6"
        />
      </g>
    </>
  ),
  icoLoiNhan: (
    <>
      <rect width="34" height="34" rx="10" fill="#fff" />
      <g
        transform="translate(5 5)"
        fill="none"
        strokeWidth="1.9"
        strokeLinecap="round"
        strokeLinejoin="round"
      >
        <path
          d="M4 4.5h16a2 2 0 012 2V16a2 2 0 01-2 2h-9l-5 3.5V18H4a2 2 0 01-2-2V6.5a2 2 0 012-2z"
          fill="#FFE1C9"
          stroke="#E8601C"
        />
        <path
          d="M12 14.5s-3.8-2.3-3.8-4.6c0-1.2.9-2 1.9-2 .8 0 1.5.5 1.9 1.2.4-.7 1.1-1.2 1.9-1.2 1 0 1.9.8 1.9 2 0 2.3-3.8 4.6-3.8 4.6z"
          fill="#E0475E"
          stroke="#E0475E"
          strokeWidth="1.2"
        />
      </g>
    </>
  ),
  traiTim: (
    <>
      <path
        d="M13 22S2 15.5 2 8.2C2 4.8 4.6 2.5 7.6 2.5c2.3 0 4.1 1.3 5.4 3.1 1.3-1.8 3.1-3.1 5.4-3.1 3 0 5.6 2.3 5.6 5.7C24 15.5 13 22 13 22z"
        fill="#E8506A"
      />
    </>
  ),
  saoNhan: (
    <>
      <path
        d="M12 1.5c.9 5.6 4.9 9.6 10.5 10.5-5.6.9-9.6 4.9-10.5 10.5C11.1 16.9 7.1 12.9 1.5 12 7.1 11.1 11.1 7.1 12 1.5z"
        fill="#F3B33D"
      />
    </>
  ),
  butChi: (
    <>
      <path
        d="M8 36l4-11 20-20 7 7-20 20z"
        fill="#F6B93B"
        stroke="#B9661A"
        strokeWidth="1.6"
        strokeLinejoin="round"
      />
      <path
        d="M8 36l4-11 7 7z"
        fill="#FCE3C0"
        stroke="#B9661A"
        strokeWidth="1.4"
        strokeLinejoin="round"
      />
      <path d="M8 36l1.6-4.4 2.8 2.8z" fill="#3B3B4F" />
      <path d="M28 9l7 7 4-4-7-7z" fill="#E8506A" stroke="#B9661A" strokeWidth="1.4" />
    </>
  ),
  chamHoa: (
    <>
      <path d="M6 0l1.6 4.4L12 6l-4.4 1.6L6 12 4.4 7.6 0 6l4.4-1.6z" fill="#E8C7A9" />
    </>
  ),
  matTroi: (
    <>
      <g fill="#E8C7A9">
        <circle cx="9" cy="9" r="3" />
        <path d="M9 0l1.4 4h-2.8zM9 18l-1.4-4h2.8zM0 9l4-1.4v2.8zM18 9l-4 1.4V7.6zM2.6 2.6l3.8 1.9-2 2zM15.4 15.4l-3.8-1.9 2-2zM15.4 2.6l-1.9 3.8-2-2zM2.6 15.4l1.9-3.8 2 2z" />
      </g>
    </>
  ),
  icoKiemTra: (
    <>
      <rect width="34" height="34" rx="10" fill="#FFF6DC" />
      <g
        transform="translate(5 5)"
        fill="none"
        strokeWidth="1.9"
        strokeLinecap="round"
        strokeLinejoin="round"
      >
        <rect x="4" y="3" width="16" height="18" rx="2.5" fill="#FFF3D6" stroke="#E39B12" />
        <path d="M7.5 8h6M7.5 11.5h4" stroke="#E39B12" />
        <circle cx="15" cy="15.5" r="3.6" fill="#fff" stroke="#E8601C" />
        <path d="M13.5 15.5l1.1 1.1 2-2.1" stroke="#E8601C" strokeWidth="1.6" />
      </g>
    </>
  ),
  cup: (
    <>
      <path d="M28 52l-10 28 11-5 7 9 8-27z" fill="#E05A18" />
      <path d="M64 52l10 28-11-5-7 9-8-27z" fill="#F26B2A" />
      <circle cx="46" cy="38" r="30" fill="#F6B93B" stroke="#C98A12" strokeWidth="2" />
      <path
        d="M46 9l4 4h6l1 6 5 3-2 6 2 6-5 3-1 6h-6l-4 4-4-4h-6l-1-6-5-3 2-6-2-6 5-3 1-6h6z"
        fill="#FFD66B"
        opacity=".55"
      />
      <circle cx="46" cy="38" r="21" fill="#FFE29A" stroke="#E0A526" strokeWidth="1.5" />
      <path d="M37 28h18v6a9 9 0 01-18 0z" fill="#F6B93B" stroke="#B9781A" strokeWidth="1.4" />
      <path
        d="M37 30h-4a4 4 0 004 5M55 30h4a4 4 0 01-4 5"
        fill="none"
        stroke="#B9781A"
        strokeWidth="1.4"
      />
      <path d="M44 42h4v4h3v3H41v-3h3z" fill="#B9781A" />
      <path d="M46 29.5l1 2 2.2.3-1.6 1.5.4 2.2-2-1.1-2 1.1.4-2.2-1.6-1.5 2.2-.3z" fill="#fff" />
    </>
  ),
  icoXepLoai: (
    <>
      <g fill="none" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round">
        <circle cx="12" cy="9" r="6" fill="#C9EEDD" stroke="#12946A" />
        <path
          d="M12 6.2l.9 1.8 2 .3-1.45 1.4.35 2-1.8-.95-1.8.95.35-2L9.1 8.3l2-.3z"
          fill="#12946A"
          stroke="none"
        />
        <path d="M8.5 14l-1.8 7 3-1.4 2.3 2.4M15.5 14l1.8 7-3-1.4-2.3 2.4" stroke="#12946A" />
      </g>
    </>
  ),
  icoTbLop: (
    <>
      <g fill="none" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round">
        <path d="M3 21h18" stroke="#1F3A5F" />
        <rect x="4.5" y="12" width="4" height="9" rx="1" fill="#FFD3B5" stroke="#E8601C" />
        <rect x="10" y="6" width="4" height="15" rx="1" fill="#DCE8F7" stroke="#1F3A5F" />
        <rect x="15.5" y="9.5" width="4" height="11.5" rx="1" fill="#C9EEDD" stroke="#12946A" />
      </g>
    </>
  ),
  icoCaoNhat: (
    <>
      <g fill="none" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round">
        <path d="M7 4h10v4.5a5 5 0 01-10 0z" fill="#FFE1C9" stroke="#E8601C" />
        <path d="M7 5.5H4.5a2.5 2.5 0 002.8 3.4M17 5.5h2.5a2.5 2.5 0 01-2.8 3.4" stroke="#E8601C" />
        <path d="M12 13.5v3.5M8.5 20.5h7M9.5 17h5v3.5h-5z" stroke="#E8601C" />
      </g>
    </>
  ),
  icoLop: (
    <>
      <g fill="none" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round">
        <circle cx="12" cy="7.5" r="3" fill="#FFE1C9" stroke="#E8601C" />
        <path d="M6.5 19.5c0-3.4 2.4-5.5 5.5-5.5s5.5 2.1 5.5 5.5" fill="#FFE1C9" stroke="#E8601C" />
        <circle cx="4.8" cy="10" r="2.1" stroke="#E8601C" />
        <circle cx="19.2" cy="10" r="2.1" stroke="#E8601C" />
        <path d="M1.5 18c0-2.4 1.4-3.8 3.3-3.8M22.5 18c0-2.4-1.4-3.8-3.3-3.8" stroke="#E8601C" />
      </g>
    </>
  ),
  icoTbThaiDo: (
    <>
      <g fill="none" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round">
        <circle cx="12" cy="12" r="9" fill="#FFE1C9" stroke="#E8601C" />
        <path d="M8.3 14.2c.9 1.5 2.2 2.3 3.7 2.3s2.8-.8 3.7-2.3" stroke="#E8601C" />
        <circle cx="9" cy="9.8" r="1.2" fill="#E8601C" stroke="none" />
        <circle cx="15" cy="9.8" r="1.2" fill="#E8601C" stroke="none" />
      </g>
    </>
  ),
  icoTbKienThuc: (
    <>
      <g fill="none" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round">
        <path d="M9 17.5h6M9.8 20.5h4.4" stroke="#2F5A93" />
        <path
          d="M12 3a6.3 6.3 0 00-3.8 11.3c.6.5.8 1.2.8 1.9V17h6v-.8c0-.7.3-1.4.8-1.9A6.3 6.3 0 0012 3z"
          fill="#DCE8F7"
          stroke="#2F5A93"
        />
        <path d="M12 7.5v3.5M10.3 9.3h3.4" stroke="#2F5A93" />
      </g>
    </>
  ),
  icoTbKyNang: (
    <>
      <g fill="none" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round">
        <path
          d="M9.5 3.5h5v3a2 2 0 103 0v-3h0v0M3.5 9.5h3a2 2 0 110 4h-3"
          stroke="#12946A"
          opacity="0"
        />
        <path
          d="M4 4h6v2.2a1.8 1.8 0 103.6 0V4H20v6.4h-2.2a1.8 1.8 0 100 3.6H20V20h-6.4v-2.2a1.8 1.8 0 10-3.6 0V20H4v-6h2.2a1.8 1.8 0 100-3.6H4z"
          fill="#C9EEDD"
          stroke="#12946A"
        />
      </g>
    </>
  ),
} satisfies Record<string, ReactElement>;
