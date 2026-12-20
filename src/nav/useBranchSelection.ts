import { useState } from 'react';

/**
 * Dòng đang tick ở danh sách Lead, Cơ hội. Đổi ô «Cơ sở đang xem» thì bỏ chọn hết: dòng của cơ sở cũ không còn trên
 * bảng, để nguyên thì Giao sẽ giao cả dòng không nhìn thấy.
 */
export function useBranchSelection<I>(branchId: string | null) {
  const [selected, setSelected] = useState<Set<string>>(new Set());
  const [selectedInfo, setSelectedInfo] = useState<Map<string, I>>(new Map());
  const [shownBranch, setShownBranch] = useState(branchId);
  // Chỉnh trạng thái ngay trong lần dựng (không dùng effect) để không có khung hình còn giữ lựa chọn cũ.
  if (shownBranch !== branchId) {
    setShownBranch(branchId);
    setSelected(new Set());
    setSelectedInfo(new Map());
  }
  return { selected, setSelected, selectedInfo, setSelectedInfo };
}
