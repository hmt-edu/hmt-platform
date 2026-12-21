// Biểu tượng của khung Báo cáo Kinh doanh, chép nguyên từ bản mẫu (design/hmt-canvas-baocao/Dashboard-HMT-ban-mau.html).
const ic = {
  className: 'ic',
  viewBox: '0 0 20 20',
  fill: 'none',
  stroke: 'currentColor',
  strokeWidth: 1.6,
  'aria-hidden': true,
} as const;
const sm = {
  width: 16,
  height: 16,
  viewBox: '0 0 20 20',
  fill: 'none',
  stroke: 'currentColor',
  strokeWidth: 1.7,
  strokeLinecap: 'round',
  'aria-hidden': true,
} as const;

export function IcOverview() {
  return (
    <svg {...ic}>
      <rect x="3" y="3" width="6" height="6" rx="1.5" />
      <rect x="11" y="3" width="6" height="6" rx="1.5" />
      <rect x="3" y="11" width="6" height="6" rx="1.5" />
      <rect x="11" y="11" width="6" height="6" rx="1.5" />
    </svg>
  );
}

export function IcBranch() {
  return (
    <svg {...ic}>
      <path d="M3 17V8l7-5 7 5v9" />
      <path d="M8 17v-5h4v5" />
    </svg>
  );
}

export function IcTeacher() {
  return (
    <svg {...ic}>
      <circle cx="10" cy="7" r="3" />
      <path d="M4 17c.8-3 3.2-4.5 6-4.5s5.2 1.5 6 4.5" />
    </svg>
  );
}

export function IcCollapse() {
  return (
    <svg {...ic}>
      <rect x="3" y="3.5" width="14" height="13" rx="2.5" />
      <path d="M8 3.5v13" />
      <path d="M13 8l-2 2 2 2" strokeLinecap="round" />
    </svg>
  );
}

/** Mũi tên mở/đóng nhóm (xuống) và mũi tên nhóm đang khoá (phải). */
export function IcChevron({ right = false }: { right?: boolean }) {
  return (
    <svg width="10" height="10" viewBox="0 0 10 10" aria-hidden>
      <path
        d={right ? 'M3.5 2l3 3-3 3' : 'M2 3.5l3 3 3-3'}
        stroke="currentColor"
        strokeWidth="1.5"
        fill="none"
        strokeLinecap="round"
      />
    </svg>
  );
}

export function IcRefresh() {
  return (
    <svg {...sm}>
      <path d="M16 10a6 6 0 1 1-1.8-4.3" />
      <path d="M16 4v3.5h-3.5" />
    </svg>
  );
}

export function IcTheme() {
  return (
    <svg {...sm}>
      <path d="M16.5 12.5A7 7 0 0 1 7.5 3.5a7 7 0 1 0 9 9z" />
    </svg>
  );
}

/** Các biểu tượng nhỏ của ô KPI (doanh số, mới, tái tục, học sinh) và ô tóm tắt. */
export function IcMoney() {
  return (
    <svg {...sm}>
      <path d="M10 3v14M13.5 6.5c0-1.4-1.6-2.5-3.5-2.5S6.5 5.1 6.5 6.5 8 9 10 9.5s3.5 1.2 3.5 2.8S11.9 15 10 15s-3.5-1.1-3.5-2.5" />
    </svg>
  );
}

export function IcGrowth() {
  return (
    <svg {...sm}>
      <path d="M4 14l4-4 3 3 5-6" />
      <path d="M12 7h4v4" />
    </svg>
  );
}

export function IcRenew() {
  return (
    <svg {...sm}>
      <path d="M15.5 8A6 6 0 0 0 4.6 7M4.5 12a6 6 0 0 0 10.9 1" />
      <path d="M4.5 3.5V7H8M15.5 16.5V13H12" />
    </svg>
  );
}

export function IcStudent() {
  return (
    <svg {...sm}>
      <circle cx="8" cy="7" r="3" />
      <path d="M2.5 16c.7-2.6 2.8-4 5.5-4s4.8 1.4 5.5 4M15.5 6v5M13 8.5h5" />
    </svg>
  );
}

export function IcSpark() {
  return (
    <svg {...sm}>
      <path d="M10 2.5l1.8 4.7 4.7 1.8-4.7 1.8L10 15.5l-1.8-4.7L3.5 9l4.7-1.8z" />
    </svg>
  );
}

/** Mũi tên quay về (nút «Về CRM» đầu sidebar, 14.6). */
export function IcBack() {
  return (
    <svg {...ic}>
      <path d="M12 4l-6 6 6 6" />
    </svg>
  );
}
