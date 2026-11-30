// Màu viền trái của thẻ buổi theo nhãn (chú giải khung GV2-03_lich_tuan), dùng chung thẻ lịch và Kanban.
import type { CardEdge } from './scheduleLogic';

export const EDGE: Record<CardEdge, string> = {
  danger: 'border-l-danger-solid',
  info: 'border-l-info-solid',
  warning: 'border-l-warning-solid',
  success: 'border-l-success-solid',
  neutral: 'border-l-border-strong',
  nhap: 'border-dashed border-l-border-strong bg-canvas',
};
