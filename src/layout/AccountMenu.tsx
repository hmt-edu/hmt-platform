import { useNavigate } from 'react-router';
import { useAuth } from '../lib/auth/authContext';
import { PORTALS, portalAccess, type Portal } from '../lib/auth/claims';
import { Avatar } from '../ui/Feedback';
import { Icon } from '../ui/icons';
import { DropdownMenu, type MenuItem } from '../ui/Overlays';
import { accountLabel } from './accountLabel';
import { PORTAL_NAMES } from './portalNames';
import { useDemoAvailable } from '../pages/du-lieu-mau/useDemoData';

/** Góc tài khoản: tên, vai trò và cơ sở mỗi thứ một dòng (T13); mở ra Hồ sơ cá nhân, Đổi cổng, Đăng xuất. */
export function AccountMenu({
  portal,
  roleLines,
  compact,
  caret,
}: {
  portal: Portal;
  roleLines: string[];
  compact?: boolean | undefined;
  /** Mũi tên cạnh tên (canvas cổng Giáo viên). */
  caret?: boolean | undefined;
}) {
  const { claims, signOut } = useAuth();
  const navigate = useNavigate();
  const demo = useDemoAvailable();
  if (!claims) return null;

  const others = PORTALS.filter((p) => p !== portal && portalAccess(claims, p) !== 'none');
  const items: MenuItem[] = [
    { kind: 'link', label: 'Hồ sơ cá nhân', to: `/${portal}/tai-khoan`, icon: 'user' },
    ...(portal === 'crm' || portal === 'gv'
      ? [
          {
            kind: 'link',
            label: 'Hướng dẫn sử dụng',
            to: `/${portal}/huong-dan`,
            icon: 'info',
          } satisfies MenuItem,
        ]
      : []),
    ...(demo.data === true
      ? [
          {
            kind: 'link',
            label: 'Dữ liệu mẫu của tôi',
            to: `/${portal}/du-lieu-mau`,
            icon: 'info',
          } satisfies MenuItem,
        ]
      : []),
    ...others.map<MenuItem>((p) => ({
      kind: 'link',
      label: `Sang cổng ${PORTAL_NAMES[p]}`,
      to: `/${p}`,
      icon: 'switchPortal',
    })),
    {
      kind: 'action',
      label: 'Đăng xuất',
      icon: 'logout',
      onSelect: () => void signOut().then(() => navigate('/dang-nhap')),
    },
  ];

  return (
    <DropdownMenu
      items={items}
      trigger={
        <button
          type="button"
          className="focus-ring touch-target flex items-center gap-2 rounded-control px-1 text-left hover:bg-hover"
        >
          <Avatar name={claims.name} large dark={portal === 'gv'} />
          {/* Tên đọc của nút lấy từ chữ ẩn này (không dùng aria-label), nên luật axe label-content-name-mismatch (WCAG 2.5.3) không còn so nhãn với chữ hiển thị; chữ hiển thị để aria-hidden tránh đọc hai lần. */}
          <span className="sr-only">{accountLabel(claims.name, roleLines, compact === true)}</span>
          {!compact && (
            // Khung 1 Soi UX (Chat 23/12): ba dòng (tên, vai trò, cơ sở, T13) cao 20+16+16 = đúng 52px thanh trên nên sát mép.
            // Thu khoảng dòng còn 16+14+14 = 44px; mỗi dòng vẫn cắt «…», đủ chữ hiện khi rê chuột (title) và ở nhãn đọc.
            <span
              aria-hidden="true"
              title={[claims.name, ...roleLines].join('\n')}
              className="hidden min-w-0 max-w-56 sm:block"
            >
              <span
                className="block truncate text-body leading-4 font-semibold text-fg"
                data-testid="ten-nguoi-dung"
              >
                {claims.name}
              </span>
              {roleLines.map((line) => (
                <span
                  key={line}
                  className="block truncate text-caption leading-[14px] text-fg-muted"
                >
                  {line}
                </span>
              ))}
            </span>
          )}
          {caret && <Icon name="chevronDown" size={16} className="max-sm:hidden" />}
        </button>
      }
    />
  );
}
