// Kiểu dữ liệu cụm Thu tiền: TC-08 Khoản tiền vào (list_money_in) và TC-13 Công nợ (list_receivables). Chỉ đọc.
export type MoneyInRow = {
  id: string;
  code: string;
  receipt_id: string | null;
  receipt_code: string | null;
  /** Khoản thu nợ đầu kỳ (TC-02, R-V2-15) không có đơn: null. */
  order_id: string | null;
  order_code: string | null;
  parent_id: string;
  parent_name: string;
  amount: number;
  created_at: string;
  branch_code: string;
  /** Khoản đảo (TC-09): mã khoản gốc. Khoản thu thường: null. */
  reversal_of_code: string | null;
  /** Khoản gốc đã bị hoàn tác (không hoàn tác lần hai). */
  is_reversed: boolean;
  /** Mã khoản đảo đã hoàn tác khoản này (migration 438). */
  reversed_by_code?: string | null;
  reason_code: string | null;
  /** Mig 1052: Hình thức, Tài khoản nhận của phiếu thu (khoản đảo lấy của phiếu khoản gốc); tài khoản tuỳ chọn. */
  payment_method_code?: string | null;
  payment_method_name?: string | null;
  receiving_account_code?: string | null;
  receiving_account_name?: string | null;
};
export type MoneyInPage = { total: number; sum: number; rows: MoneyInRow[] };

export type DebtStatus = 'QUA_HAN' | 'SAP_DEN_HAN' | 'CHUA_DEN_HAN';
export type ReceivableRow = {
  order_id: string;
  order_code: string;
  parent_id: string;
  parent_name: string;
  /** Mig 1042: chỉ có khi người xem được hồ sơ phụ huynh. */
  parent_phone: string | null;
  branch_code: string;
  sale_name: string | null;
  seq: number;
  seq_count: number;
  due_date: string;
  due_amount: number;
  paid_amount: number;
  owed: number;
  status: DebtStatus;
  overdue_days: number | null;
};
export type ReceivablePage = { total: number; owed_sum: number; rows: ReceivableRow[] };

export const DEBT_STATUS_LABEL: Record<DebtStatus, string> = {
  QUA_HAN: 'Quá hạn',
  SAP_DEN_HAN: 'Sắp đến hạn',
  CHUA_DEN_HAN: 'Chưa đến hạn',
};
