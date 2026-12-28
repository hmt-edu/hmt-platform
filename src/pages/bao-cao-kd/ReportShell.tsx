// Khung Báo cáo Kinh doanh (14.1), dựng theo bản mẫu anh OK 16:03 21/12 (Q-91, design/hmt-canvas-baocao/):
// sidebar dọc 3 cấp Khối → Loại báo cáo → Phần (thu gọn được), dải lọc dính Cơ sở · Kỳ · So với (nằm trong URL),
// sáng/tối, tooltip chung, làm nổi một cơ sở trên mọi biểu đồ của Tổng quan công ty. Nằm trong cổng CRM (/crm/bao-cao-kd),
// thay khung CRM; logo bấm về CRM. Quyền: sidebar chỉ hiện loại báo cáo người dùng được xem; máy chủ vẫn kiểm (mig 917).
import './bc.css';
import {
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
  type CSSProperties,
  type MouseEvent as ReactMouseEvent,
  type PointerEvent as ReactPointerEvent,
} from 'react';
import { NotificationBell } from '../../layout/NotificationBell';
import { Link, Navigate, Outlet, useLocation, useNavigate, useSearchParams } from 'react-router';
import { useAccess } from '../../nav/AccessContext';
import { CRM_MENU, checkRoute } from '../../nav/crmMenu';
import { useProduct } from '../../layout/useProduct';
import { USER_VIEW_PREFIX } from '../../lib/auth/userViewMemory';
import { TipProvider } from './charts/core';
import { branchSlot, csColor } from './charts/format';
import {
  IcBack,
  IcBranch,
  IcChevron,
  IcCollapse,
  IcGrowth,
  IcMoney,
  IcOverview,
  IcRefresh,
  IcRenew,
  IcStudent,
  IcTeacher,
  IcTheme,
} from './icons';
import { excludedNote, useExcludedBranches, withoutExcluded } from './excludedBranches';
import { usePrefetchReport } from './reportPrefetch';
import { branchLabel, type ReportBranch, type ReportContext } from './reportContext';
import {
  COMPARE_LABEL,
  COMPARE_MENU_LABEL,
  KD_SCREENS,
  SECTIONS,
  TIER_PATH,
  TIER_SLUG,
  activeSection,
  isSection,
  monthChoices,
  monthLabel,
  monthOf,
  periodOf,
  readFilters,
  reportHref,
  screenHref,
  screenOfPath,
  sectionId,
  updateLine,
  vnToday,
  type Compare,
  type ReportFilters,
  type ScreenKey,
  type SectionKey,
  type Tier,
} from './reportNav';

/** Biểu tượng của từng màn bổ sung trên sidebar (sidebar thu gọn chỉ còn biểu tượng). */
const SCREEN_ICON: Record<ScreenKey, () => React.JSX.Element> = {
  'doanh-so': IcGrowth,
  'tai-tuc': IcRenew,
  'nhan-vien': IcStudent,
  'thu-no': IcMoney,
};

/** Khoá lưu trên máy (không phải dữ liệu người dùng): kiểu sáng/tối và sidebar thu gọn của khung báo cáo. */
const THEME_KEY = 'hmt.bc.theme';
const SIDEBAR_KEY = 'hmt.bc.sidebar';
/** Cơ sở đang xem ở Chi tiết cơ sở, nhớ trong phiên (cách 15.2; tiền tố USER_VIEW_PREFIX nên đăng xuất, đổi người thì xoá). */
const BRANCH_MEMORY_KEY = `${USER_VIEW_PREFIX}bckd.cs`;
/** Vạch đánh dấu phần đang xem (px từ đỉnh cửa sổ), dưới dải lọc dính, như bản mẫu. */
const SPY_LINE = 140; // allow-number: hình học (px) chép từ bản mẫu
/** Cuộn quá chừng này (px) thì dải lọc có viền dưới. */
const SCROLLED_AT = 4;

function readStored(key: string): string | null {
  try {
    return window.localStorage.getItem(key);
  } catch {
    return null;
  }
}
function store(key: string, value: string) {
  try {
    window.localStorage.setItem(key, value);
  } catch {
    // Trình duyệt chặn lưu trữ: chỉ không nhớ được lựa chọn.
  }
}

function readSession(key: string): string | null {
  try {
    return window.sessionStorage.getItem(key);
  } catch {
    return null;
  }
}
function storeSession(key: string, value: string) {
  try {
    window.sessionStorage.setItem(key, value);
  } catch {
    // Trình duyệt chặn lưu trữ: chỉ không nhớ được cơ sở.
  }
}

function initialDark(): boolean {
  const saved = readStored(THEME_KEY);
  if (saved) return saved === 'dark';
  return (
    typeof window.matchMedia === 'function' &&
    window.matchMedia('(prefers-color-scheme: dark)').matches
  );
}

/** Loại báo cáo của đường dẫn đang mở. */
function tierOfPath(pathname: string): Tier | null {
  if (pathname.startsWith(TIER_PATH.t1)) return 't1';
  if (pathname.startsWith(TIER_PATH.t2)) return 't2';
  return null;
}

type MenuItem = { value: string; label: string; selected: boolean; dot?: string };

/** Hộp chọn nhỏ dưới một ô lọc, như #menu của bản mẫu. */
/** Soi UX Báo cáo dòng 15: khối Giáo viên chưa có, nói rõ thay vì để mục xám bấm không phản hồi. */
const TEACHER_BLOCK_HINT =
  'Khối này chưa có báo cáo. Mục sẽ bật khi báo cáo chất lượng giảng dạy sẵn sàng.';

function FilterMenu({
  anchor,
  items,
  onPick,
  onClose,
  note,
}: {
  anchor: DOMRect;
  items: MenuItem[];
  onPick: (v: string) => void;
  onClose: () => void;
  note?: string | null;
}) {
  const box = useRef<HTMLDivElement | null>(null);
  useEffect(() => {
    const onDown = (e: MouseEvent) => {
      if (box.current && !box.current.contains(e.target as Node)) onClose();
    };
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onClose();
    };
    document.addEventListener('mousedown', onDown, true);
    document.addEventListener('keydown', onKey);
    box.current?.querySelector<HTMLButtonElement>('.mi.sel, .mi')?.focus();
    return () => {
      document.removeEventListener('mousedown', onDown, true);
      document.removeEventListener('keydown', onKey);
    };
  }, [onClose]);
  return (
    <div
      ref={box}
      className="menu open"
      role="listbox"
      style={{ left: anchor.left, top: anchor.bottom + 6 }}
    >
      {items.map((it) => (
        <button
          key={it.value}
          type="button"
          role="option"
          aria-selected={it.selected}
          className={`mi${it.selected ? ' sel' : ''}`}
          onClick={() => onPick(it.value)}
        >
          {it.dot && <i className="dot" style={{ background: it.dot }} />}
          {it.label}
          {it.selected && <span className="ck">✓</span>}
        </button>
      ))}
      {note && <p className="mnote">{note}</p>}
    </div>
  );
}

export function ReportShell() {
  useProduct('crm');
  const access = useAccess();
  const location = useLocation();
  const navigate = useNavigate();
  const [params] = useSearchParams();
  const tier = tierOfPath(location.pathname);
  // Màn bổ sung của Khối Kinh doanh (Doanh số, Tái tục, Nhân viên, Thu nợ) dưới đường dẫn của loại báo cáo đang xem.
  const screen = screenOfPath(location.pathname);
  const today = useMemo(() => vnToday(), []);

  // Mục sidebar theo đúng luật của menu CRM: quyền xem (BC_KD_*), công tắc Báo cáo của cơ sở, Admin xem được mọi mục.
  const canT1 = checkRoute(CRM_MENU, TIER_SLUG.t1, access).status === 'ok';
  const canT2 = checkRoute(CRM_MENU, TIER_SLUG.t2, access).status === 'ok';

  // Cơ sở: ô màu cố định theo mã cơ sở; Tầng 2 chọn trong số cơ sở người dùng được xem.
  // Báo cáo KD bỏ các cơ sở ở tham số «Cơ sở không đưa vào báo cáo Khối Kinh doanh» (mig 926, mặc định Hội sở CS3).
  // Chưa đọc xong tham số thì chưa có cơ sở nào để chọn; cơ sở mặc định rơi về cơ sở kinh doanh đầu tiên được xem.
  const excluded = useExcludedBranches();
  const reportBranches = useMemo(
    () => (excluded ? withoutExcluded(access.teachingBranches, excluded) : []),
    [access.teachingBranches, excluded],
  );
  const allBranches: ReportBranch[] = useMemo(
    () =>
      reportBranches.map((b) => ({
        id: b.id,
        code: b.code,
        name: branchLabel(b),
        slot: branchSlot(b.code),
      })),
    [reportBranches],
  );
  const pickable: ReportBranch[] = useMemo(() => {
    const own = excluded
      ? withoutExcluded(access.seesAllBranches ? reportBranches : access.pickableBranches, excluded)
      : [];
    return own.map(
      (b) =>
        allBranches.find((a) => a.code === b.code) ?? {
          id: b.id,
          code: b.code,
          name: branchLabel(b),
          slot: branchSlot(b.code),
        },
    );
  }, [access.seesAllBranches, access.pickableBranches, reportBranches, excluded, allBranches]);
  // Soi UX dòng 14: nói vì sao thiếu cơ sở (tham số bỏ khỏi báo cáo KD), chỉ với cơ sở người dùng được xem.
  const branchNote = useMemo(
    () =>
      excludedNote(
        access.seesAllBranches ? access.teachingBranches : access.pickableBranches,
        excluded,
        branchLabel,
      ),
    [access.seesAllBranches, access.teachingBranches, access.pickableBranches, excluded],
  );
  // Cơ sở mặc định khi URL không ghi cơ sở (sang Tổng quan công ty rồi quay lại, mở từ menu): cơ sở đã xem gần nhất trong phiên, rồi cơ sở của người dùng.
  // Đọc lại mỗi khi URL đổi (params trong phụ thuộc) vì cơ sở nhớ được ghi sau mỗi lần xem.
  const filters = useMemo(() => {
    const remembered = readSession(BRANCH_MEMORY_KEY);
    const defaultCode =
      remembered && pickable.some((b) => b.code === remembered)
        ? remembered
        : (pickable.find((b) => b.id === access.defaultBranchId)?.code ??
          pickable[0]?.code ??
          null);
    return readFilters(
      params,
      today,
      pickable.map((b) => b.code),
      defaultCode,
    );
  }, [params, today, pickable, access.defaultBranchId]);
  const branch = tier === 't2' ? (pickable.find((b) => b.code === filters.branch) ?? null) : null;
  useEffect(() => {
    if (branch) storeSession(BRANCH_MEMORY_KEY, branch.code);
  }, [branch]);
  const slotOf = useCallback(
    (code: string) => allBranches.find((b) => b.code === code)?.slot ?? branchSlot(code),
    [allBranches],
  );

  // Sáng/tối và sidebar thu gọn: nhớ trên máy.
  const [dark, setDark] = useState(initialDark);
  const [collapsed, setCollapsed] = useState(() => readStored(SIDEBAR_KEY) === '1');
  const [groupOpen, setGroupOpen] = useState(true);
  const toggleDark = () => {
    setDark((d) => {
      store(THEME_KEY, d ? 'light' : 'dark');
      return !d;
    });
  };
  const toggleCollapsed = () => {
    setCollapsed((c) => {
      store(SIDEBAR_KEY, c ? '0' : '1');
      return !c;
    });
  };

  // Đang tải, làm mới, thời điểm số liệu.
  const [busy, setBusy] = useState(false);
  const [refreshKey, setRefreshKey] = useState(0);
  // Lúc tải số xong gần nhất (busy từ true về false): giờ «cập nhật» của dòng đầu khung.
  const [loadedAt, setLoadedAt] = useState<Date | null>(null);
  const wasBusy = useRef(false);
  useEffect(() => {
    if (wasBusy.current && !busy) setLoadedAt(new Date());
    wasBusy.current = busy;
  }, [busy]);

  // Cuộn: viền dải lọc và phần đang xem.
  const [scrolled, setScrolled] = useState(false);
  const [current, setCurrent] = useState<SectionKey>('ketqua');
  useEffect(() => {
    const onScroll = () => {
      setScrolled(window.scrollY > SCROLLED_AT);
      if (!tier) return;
      const tops = SECTIONS.flatMap((s) => {
        const el = document.getElementById(sectionId(tier, s.key));
        return el ? [{ key: s.key, top: el.getBoundingClientRect().top }] : [];
      });
      const atBottom =
        window.innerHeight + window.scrollY >= document.body.scrollHeight - SCROLLED_AT;
      setCurrent(activeSection(tops, SPY_LINE, atBottom));
    };
    onScroll();
    window.addEventListener('scroll', onScroll, { passive: true });
    return () => window.removeEventListener('scroll', onScroll);
  }, [tier]);

  // Mở với #phần (từ Tầng 1 hoặc liên kết): cuộn tới phần đó khi màn đã dựng.
  const hash = location.hash.replace('#', '');
  useEffect(() => {
    if (!tier || !isSection(hash)) return;
    const t = window.setTimeout(
      () => document.getElementById(sectionId(tier, hash))?.scrollIntoView({ block: 'start' }),
      0,
    );
    return () => window.clearTimeout(t);
  }, [tier, hash, location.key]);

  const setFilters = useCallback(
    (next: Partial<ReportFilters>) => {
      const f = { ...filters, ...next };
      if (!tier) return;
      void navigate(screen ? screenHref(tier, screen, f, today) : reportHref(tier, f, today), {
        replace: true,
      });
    },
    [navigate, tier, screen, filters, today],
  );
  const goTo = useCallback(
    (to: Tier, opts?: { section?: SectionKey; branch?: string }) => {
      const f = { ...filters, ...(opts?.branch ? { branch: opts.branch } : {}) };
      if (to === tier && opts?.section) {
        document
          .getElementById(sectionId(to, opts.section))
          ?.scrollIntoView({ behavior: 'smooth', block: 'start' });
        if (!opts.branch || opts.branch === filters.branch) return;
      }
      void navigate(reportHref(to, f, today, opts?.section));
      if (!opts?.section) window.scrollTo(0, 0);
    },
    [filters, navigate, tier, today],
  );

  // Làm nổi một cơ sở khi rê chuột trên Tổng quan công ty; bấm thì mở Chi tiết cơ sở đó (đúng phần của thẻ).
  const root = useRef<HTMLDivElement | null>(null);
  const onPointerMove = (e: ReactPointerEvent<HTMLDivElement>) => {
    const el = root.current;
    if (!el || tier !== 't1') return;
    const target = e.target as Element;
    if (target.closest('.xhov')) return;
    const c = target.closest('[data-tier="t1"] [data-cs]');
    const cs = c?.getAttribute('data-cs');
    if (cs) el.dataset.hl = cs;
    else delete el.dataset.hl;
  };
  const onPointerLeave = () => {
    if (root.current) delete root.current.dataset.hl;
  };
  const onClick = (e: ReactMouseEvent<HTMLDivElement>) => {
    if (tier !== 't1' || !canT2) return;
    const target = e.target as Element;
    const c = target.closest('[data-tier="t1"] [data-cs]');
    const slot = Number(c?.getAttribute('data-cs'));
    if (!slot) return;
    const b = pickable.find((x) => x.slot === slot);
    if (!b) return;
    const sec = c?.closest('[data-sec]')?.getAttribute('data-sec');
    if (root.current) delete root.current.dataset.hl;
    goTo('t2', { branch: b.code, ...(isSection(sec) ? { section: sec } : {}) });
  };

  // Ô lọc đang mở.
  const [menu, setMenu] = useState<{ kind: 'cs' | 'ky' | 'so'; anchor: DOMRect } | null>(null);
  const closeMenu = useCallback(() => setMenu(null), []);
  const openMenu = (kind: 'cs' | 'ky' | 'so') => (e: ReactMouseEvent<HTMLButtonElement>) =>
    setMenu({ kind, anchor: e.currentTarget.getBoundingClientRect() });
  const months = useMemo(() => monthChoices(today), [today]);
  const curMonth = monthOf(today);
  const menuItems: MenuItem[] =
    menu?.kind === 'cs'
      ? pickable.map((b) => ({
          value: b.code,
          label: b.name,
          selected: b.code === filters.branch,
          dot: csColor(b.slot),
        }))
      : menu?.kind === 'ky'
        ? months.map((m) => ({
            value: m,
            label: `${monthLabel(m)}${m === curMonth ? ' (đang chạy)' : ''}`,
            selected: m === filters.month,
          }))
        : (['prev', 'yoy'] as const).map((c) => ({
            value: c,
            label: COMPARE_MENU_LABEL[c],
            selected: c === filters.cmp,
          }));
  const pick = (v: string) => {
    if (menu?.kind === 'cs') setFilters({ branch: v });
    else if (menu?.kind === 'ky') setFilters({ month: v });
    else setFilters({ cmp: v as Compare });
    setMenu(null);
  };

  // Gọi sớm số của màn chính (Chat 11:46 28/12), song song với tải mã màn; chỉ khi được xem màn đó.
  const period = periodOf(filters.month, today);
  usePrefetchReport({
    tier,
    screen,
    allowed: tier === 't1' ? canT1 : canT2,
    base: { period, cmp: filters.cmp, refreshKey },
    branchId: branch?.id,
  });

  // Không vào đúng loại báo cáo (/crm/bao-cao-kd) thì mở loại đầu tiên được xem.
  if (!tier) {
    if (canT1) return <Navigate to={TIER_PATH.t1} replace />;
    if (canT2) return <Navigate to={TIER_PATH.t2} replace />;
    return <Navigate to="/crm" replace />;
  }

  const ctx: ReportContext = {
    tier,
    screen,
    filters,
    today,
    period,
    cmp: filters.cmp,
    month: filters.month,
    branches: tier === 't1' ? allBranches : pickable,
    branch,
    slotOf,
    refreshKey,
    setBusy,
    goTo,
  };
  const acc = tier === 't2' && branch ? csColor(branch.slot) : 'var(--brand)';
  const kyMod = filters.month !== curMonth;
  const soMod = filters.cmp !== 'prev';
  const caret = <IcChevron />;

  return (
    <div
      ref={root}
      className={`bc${dark ? ' dark' : ''}`}
      data-view={tier}
      data-cs={branch?.slot}
      onPointerMove={onPointerMove}
      onPointerLeave={onPointerLeave}
      onClick={onClick}
    >
      <TipProvider>
        <div
          className={`app${collapsed ? ' collapsed' : ''}`}
          style={{ '--acc': acc } as CSSProperties}
        >
          <div className="sbw">
            <aside className="sb" aria-label="Điều hướng báo cáo">
              <Link
                to="/crm"
                className="sb-top"
                title="Về CRM"
                style={{ color: 'inherit', textDecoration: 'none' }}
              >
                <div className="logo">H</div>
                <div className="brand">
                  <b>Hòa Ma Toán</b>
                  <span>BÁO CÁO</span>
                </div>
              </Link>
              {/* 14.6: nút chữ rõ ràng để quay về CRM (ngoài logo), mở cùng tab. */}
              <Link to="/crm" className="it" data-label="Về CRM">
                <IcBack />
                <span className="lab">Về CRM</span>
              </Link>
              <nav className="nav">
                <div className={`grp${groupOpen ? '' : ' closed'}`}>
                  <button
                    type="button"
                    className="grp-h"
                    aria-expanded={groupOpen}
                    onClick={() => !collapsed && setGroupOpen((o) => !o)}
                  >
                    <IcChevron />
                    <span>KHỐI KINH DOANH</span>
                  </button>
                  <div className="grp-b">
                    {canT1 && (
                      <Link
                        to={reportHref('t1', filters, today)}
                        className={`it${tier === 't1' && !screen ? ' on' : ''}`}
                        data-label="Tổng quan công ty"
                        aria-current={tier === 't1' && !screen ? 'page' : undefined}
                        onClick={() => window.scrollTo(0, 0)}
                      >
                        <IcOverview />
                        <span className="lab">Tổng quan công ty</span>
                      </Link>
                    )}
                    {canT2 && (
                      <>
                        <Link
                          to={reportHref('t2', filters, today)}
                          className={`it${tier === 't2' && !screen ? ' on' : ''}`}
                          data-label="Chi tiết cơ sở"
                          aria-current={tier === 't2' && !screen ? 'page' : undefined}
                          onClick={() => window.scrollTo(0, 0)}
                        >
                          <IcBranch />
                          <span className="lab">Chi tiết cơ sở</span>
                          <i
                            className="csd"
                            style={{
                              background:
                                tier === 't2' && branch ? csColor(branch.slot) : 'transparent',
                            }}
                          />
                        </Link>
                        <div className="subs">
                          {SECTIONS.map((s) => (
                            <a
                              key={s.key}
                              href={reportHref('t2', filters, today, s.key)}
                              className={`sub${tier === 't2' && !screen && current === s.key ? ' on' : ''}`}
                              onClick={(e) => {
                                e.preventDefault();
                                goTo('t2', { section: s.key });
                              }}
                            >
                              {s.label}
                            </a>
                          ))}
                        </div>
                      </>
                    )}
                    {(canT1 || canT2) &&
                      KD_SCREENS.map((x) => {
                        const Icon = SCREEN_ICON[x.key];
                        return (
                          <Link
                            key={x.key}
                            to={screenHref(
                              tier === 't1' || (tier !== 't2' && canT1) ? 't1' : 't2',
                              x.key,
                              filters,
                              today,
                            )}
                            className={`it${screen === x.key ? ' on' : ''}`}
                            data-label={x.label}
                            aria-current={screen === x.key ? 'page' : undefined}
                            onClick={() => window.scrollTo(0, 0)}
                          >
                            <Icon />
                            <span className="lab">{x.label}</span>
                          </Link>
                        );
                      })}
                  </div>
                </div>
                <div className="grp dis">
                  <div className="grp-h">
                    <IcChevron right />
                    <span>KHỐI GIÁO VIÊN</span>
                    <i className="chip-s">sắp có</i>
                  </div>
                  <span
                    className="it"
                    data-label="Khối Giáo viên · sắp có"
                    aria-disabled="true"
                    title={TEACHER_BLOCK_HINT}
                  >
                    <IcTeacher />
                    <span className="lab">Chất lượng giảng dạy</span>
                  </span>
                  {/* Soi UX dòng 15: nói rõ khối chưa có, thay vì mục xám bấm không phản hồi. */}
                  <p className="grp-note">{TEACHER_BLOCK_HINT}</p>
                </div>
              </nav>
              <div className="sb-foot">
                <button
                  type="button"
                  className="it colbtn"
                  data-label={collapsed ? 'Mở rộng' : 'Thu gọn'}
                  onClick={toggleCollapsed}
                  style={{ width: '100%' }}
                >
                  <IcCollapse />
                  <span className="lab">{collapsed ? 'Mở rộng' : 'Thu gọn'}</span>
                </button>
              </div>
            </aside>
          </div>
          <main className="main">
            <div className={`fbar${scrolled ? ' scrolled' : ''}`}>
              <div className="fbar-in">
                {tier === 't2' && branch && (
                  <button
                    type="button"
                    className="fchip"
                    onClick={openMenu('cs')}
                    aria-haspopup="listbox"
                  >
                    <i className="cd" style={{ background: csColor(branch.slot) }} />
                    Cơ sở <b>{branch.name}</b>
                    {caret}
                  </button>
                )}
                <button
                  type="button"
                  className={`fchip${kyMod ? ' mod' : ''}`}
                  onClick={openMenu('ky')}
                  aria-haspopup="listbox"
                >
                  Kỳ <b>{monthLabel(filters.month)}</b>
                  {kyMod ? (
                    <span
                      className="x"
                      role="button"
                      aria-label="Về tháng đang chạy"
                      onClick={(e) => {
                        e.stopPropagation();
                        setFilters({ month: curMonth });
                      }}
                    >
                      ×
                    </span>
                  ) : (
                    caret
                  )}
                </button>
                <button
                  type="button"
                  className={`fchip${soMod ? ' mod' : ''}`}
                  onClick={openMenu('so')}
                  aria-haspopup="listbox"
                >
                  So với <b>{COMPARE_LABEL[filters.cmp]}</b>
                  {soMod ? (
                    <span
                      className="x"
                      role="button"
                      aria-label="Về so với kỳ trước"
                      onClick={(e) => {
                        e.stopPropagation();
                        setFilters({ cmp: 'prev' });
                      }}
                    >
                      ×
                    </span>
                  ) : (
                    caret
                  )}
                </button>
                <span className="fsp" />
                {loadedAt && <span className="upd">{updateLine(loadedAt)}</span>}
                <button
                  type="button"
                  className="ibtn"
                  title="Làm mới"
                  aria-label="Làm mới"
                  disabled={busy}
                  onClick={() => setRefreshKey((k) => k + 1)}
                >
                  <IcRefresh />
                </button>
                <button
                  type="button"
                  className="ibtn"
                  title="Sáng / tối"
                  aria-label="Sáng / tối"
                  onClick={toggleDark}
                >
                  <IcTheme />
                </button>
                {/* Q-136 (anh chốt 22/12): giữ khung Báo cáo; thêm đường về CRM rõ ở thanh trên và chuông thông báo như cổng CRM.
                    Không truyền within: within là chế độ cổng Giáo viên (đích /gv); chuông ở đây mở đích CRM như CrmShell (Tester #1639). */}
                <NotificationBell allPath="/crm/thong-bao" />
                <Link to="/crm" className="fchip" data-label="Về CRM">
                  <IcBack />
                  Về CRM
                </Link>
              </div>
            </div>
            <div className="wrap">
              <div className={`view on${busy ? ' busy' : ''}`} data-tier={tier}>
                <Outlet context={ctx} />
              </div>
            </div>
          </main>
        </div>
        <div className={`loadbar${busy ? ' on' : ''}`}>
          <i />
        </div>
        {menu && (
          <FilterMenu
            anchor={menu.anchor}
            items={menuItems}
            onPick={pick}
            onClose={closeMenu}
            note={menu.kind === 'cs' ? branchNote : null}
          />
        )}
      </TipProvider>
    </div>
  );
}
