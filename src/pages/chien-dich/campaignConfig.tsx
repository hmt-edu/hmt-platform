// Cấu hình danh sách Chiến dịch (Soi UX 2, khung SOI2_TS08_danh_sach): khuôn danh sách chung (K03) như Lead, Cơ hội.
// Tìm, lọc Tình trạng, phân trang ở máy chủ (list_campaigns). Chưa có Group By: máy chủ chưa có hàm đếm nhóm cho chiến dịch.
import type { ReactNode } from 'react';
import { Link } from 'react-router';
import { formatDate, formatNumber } from '../../lib/format';
import type { ListConfig, ListState } from '../../list/types';
import { Tag } from '../../ui/Data';
import {
  PHASE_LABEL,
  campaignPhase,
  conversionText,
  periodText,
  type CampaignRow,
} from './campaignLogic';

export const EMPTY_CAMPAIGN_STATE: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: '',
  datePreset: '',
};

export function buildCampaignConfig(opts: {
  today: string;
  onEdit: (c: CampaignRow) => void;
  rowAction: (c: CampaignRow) => ReactNode;
}): ListConfig<CampaignRow> {
  const { today, onEdit, rowAction } = opts;
  return {
    screenCode: 'CH-08',
    title: 'Chiến dịch marketing',
    searchPlaceholder: 'Tìm tên chiến dịch…',
    columns: [
      {
        key: 'name',
        label: 'Tên',
        locked: true,
        primary: true,
        // Khung SOI2_TS08_sua: bấm tên mở hộp Sửa tên và ngày (Admin hoặc người tạo; DB kiểm lại).
        render: (c) =>
          c.can_toggle ? (
            <button
              type="button"
              className="focus-ring text-left font-semibold text-fg-link hover:underline"
              onClick={() => onEdit(c)}
            >
              {c.name}
            </button>
          ) : (
            <b>{c.name}</b>
          ),
      },
      {
        key: 'leads',
        label: 'Lead gắn',
        numeric: true,
        // Mở danh sách Lead lọc sẵn Campaign này.
        render: (c) =>
          c.lead_count > 0 ? (
            <Link
              className="focus-ring tabular text-fg-link hover:underline"
              to={`/crm/lead?campaign=${encodeURIComponent(c.id)}`}
            >
              {formatNumber(c.lead_count)}
            </Link>
          ) : (
            formatNumber(c.lead_count)
          ),
      },
      {
        key: 'opps',
        label: 'Cơ hội',
        numeric: true,
        render: (c) => formatNumber(c.opportunity_count),
      },
      {
        key: 'enrolled',
        label: 'Đăng ký học',
        numeric: true,
        render: (c) => formatNumber(c.enrolled_count),
      },
      {
        key: 'rate',
        label: 'Tỉ lệ chuyển đổi',
        numeric: true,
        render: (c) => conversionText(c.enrolled_count, c.lead_count),
      },
      {
        key: 'period',
        label: 'Ngày chạy',
        render: (c) => periodText(c.starts_on, c.ends_on, formatDate),
      },
      {
        key: 'creator',
        label: 'Người tạo',
        defaultVisible: false,
        render: (c) => c.created_by_name ?? '—',
      },
      {
        key: 'status',
        label: 'Tình trạng',
        // Tình trạng theo ngày chạy (Sắp chạy, Đang chạy, Đã kết thúc) hoặc Ngừng.
        render: (c) => {
          const phase = campaignPhase(c, today);
          return (
            <Tag
              tone={phase === 'DANG_CHAY' ? 'success' : phase === 'SAP_CHAY' ? 'info' : 'neutral'}
            >
              {PHASE_LABEL[phase]}
            </Tag>
          );
        },
      },
      // Cột khoá luôn đứng đầu (visibleColumnKeys) nên chỉ khoá Tên; Tình trạng giữ thứ tự khai báo; Thao tác khoá và luôn đứng cuối (pinEnd).
      { key: 'actions', label: 'Thao tác', locked: true, pinEnd: true, render: rowAction },
    ],
    quickGroups: [
      {
        key: 'status',
        label: 'Tình trạng',
        single: true,
        options: [
          { value: 'DANG_DUNG', label: 'Đang dùng', hint: 'gồm Sắp chạy, Đang chạy, Đã kết thúc' },
          { value: 'NGUNG', label: 'Ngừng' },
        ],
      },
    ],
    filterFields: [],
    groupFields: [],
    dateFields: [],
    views: ['list'],
  };
}
