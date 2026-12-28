import { DEBT_PATH } from '../nav/teacherNav';
import { Navigate, type RouteObject } from 'react-router';
import { LmsHiddenRedirect } from '../pages/gv/LmsHiddenRedirect';
import { parseAppEnv } from '../lib/env';
import { NotFoundView, RouteErrorPage } from '../pages/common/StatePages';
import { NoPortalPage, RequirePortal, RootRedirect } from './guards';
import { lazyScreen } from './lazyScreen';
import { PrefetchMyWork } from '../pages/viec-cua-toi/myWorkQuery';

// Tách gói tải theo cổng và theo màn: vào cổng nào chỉ tải khung của cổng đó, mở màn nào chỉ tải màn đó.
const CrmShell = lazyScreen(() => import('../layout/CrmShell'), 'CrmShell');
const TeacherShell = lazyScreen(() => import('../layout/TeacherShell'), 'TeacherShell');
const SessionOverviewPage = lazyScreen(
  () => import('../pages/gv/SessionOverviewPage'),
  'SessionOverviewPage',
);
const SessionContentPage = lazyScreen(
  () => import('../pages/gv/SessionContentPage'),
  'SessionContentPage',
);
const StudentShell = lazyScreen(() => import('../layout/TabShell'), 'StudentShell');
const ParentShell = lazyScreen(() => import('../layout/TabShell'), 'ParentShell');
const LoginPage = lazyScreen(() => import('../pages/auth/LoginPages'), 'LoginPage');
const StudentLoginPage = lazyScreen(() => import('../pages/auth/LoginPages'), 'StudentLoginPage');
const ParentLoginPage = lazyScreen(() => import('../pages/auth/LoginPages'), 'ParentLoginPage');
const MfaSetupPage = lazyScreen(() => import('../pages/auth/MfaPages'), 'MfaSetupPage');
const MfaVerifyPage = lazyScreen(() => import('../pages/auth/MfaPages'), 'MfaVerifyPage');
const CannotLoginPage = lazyScreen(() => import('../pages/auth/PasswordPages'), 'CannotLoginPage');
const ChangePasswordPage = lazyScreen(
  () => import('../pages/auth/PasswordPages'),
  'ChangePasswordPage',
);
const ForgotPasswordPage = lazyScreen(
  () => import('../pages/auth/PasswordPages'),
  'ForgotPasswordPage',
);
const ResetPasswordPage = lazyScreen(
  () => import('../pages/auth/PasswordPages'),
  'ResetPasswordPage',
);
const ChoosePortalPage = lazyScreen(
  () => import('../pages/common/ChoosePortalPage'),
  'ChoosePortalPage',
);
const EnrollmentListPage = lazyScreen(
  () => import('../pages/ghi-danh/EnrollmentListPage'),
  'EnrollmentListPage',
);
const EnrollmentRecordPage = lazyScreen(
  () => import('../pages/ghi-danh/EnrollmentRecordPage'),
  'EnrollmentRecordPage',
);
const EnrollmentLedgerPage = lazyScreen(
  () => import('../pages/ghi-danh/EnrollmentLedgerPage'),
  'EnrollmentLedgerPage',
);
const TeacherAttendancePage = lazyScreen(
  () => import('../pages/gv/TeacherAttendancePage'),
  'TeacherAttendancePage',
);
const TeacherTodayPage = lazyScreen(
  () => import('../pages/gv/TeacherTodayPage'),
  'TeacherTodayPage',
);
const SessionListPage = lazyScreen(
  () => import('../pages/buoi/SessionListPage'),
  'SessionListPage',
);
const SessionRecordPage = lazyScreen(
  () => import('../pages/buoi/SessionRecordPage'),
  'SessionRecordPage',
);
const SessionReviewPage = lazyScreen(
  () => import('../pages/buoi/SessionReviewPage'),
  'SessionReviewPage',
);
const SessionOpsPage = lazyScreen(() => import('../pages/buoi/SessionOpsPage'), 'SessionOpsPage');
const AttendancePage = lazyScreen(
  () => import('../pages/diem-danh/AttendancePage'),
  'AttendancePage',
);
const HomeworkGradingPage = lazyScreen(
  () => import('../pages/gv/HomeworkGradingPage'),
  'HomeworkGradingPage',
);
// Bước 6 buổi dạy «Gửi phụ huynh» (Chat 15:25 15/12): tải riêng, thư viện xuất tệp chỉ tải khi bấm.
const ParentReportPage = lazyScreen(
  () => import('../pages/gv/ParentReportPage'),
  'ParentReportPage',
);
const ReviewGradingPage = lazyScreen(
  () => import('../pages/gv/ReviewGradingPage'),
  'ReviewGradingPage',
);
const ExamGradingPage = lazyScreen(() => import('../pages/gv/ExamGradingPage'), 'ExamGradingPage');
const CrmHome = lazyScreen(() => import('../pages/home/CrmHome'), 'CrmHome');
const CrmSectionPage = lazyScreen(() => import('../pages/common/PortalPages'), 'CrmSectionPage');
// Gọi sớm list_my_work song song với tải mã màn (tệp nhỏ, nạp cùng gói chính).
const MyWorkPage = lazyScreen(() => import('../pages/viec-cua-toi/MyWorkPage'), 'MyWorkPage');
const ApprovalsPage = lazyScreen(
  () => import('../pages/viec-cho-duyet/ApprovalsPage'),
  'ApprovalsPage',
);
const UpsaleRecordPage = lazyScreen(
  () => import('../pages/tai-tuc/UpsaleRecordPage'),
  'UpsaleRecordPage',
);
const UpsaleListPage = lazyScreen(
  () => import('../pages/tai-tuc/UpsaleListPage'),
  'UpsaleListPage',
);
const ReconcilePage = lazyScreen(() => import('../pages/tai-tuc/ReconcilePage'), 'ReconcilePage');
const TicketListPage = lazyScreen(() => import('../pages/ticket/TicketListPage'), 'TicketListPage');
const TicketRecordPage = lazyScreen(
  () => import('../pages/ticket/TicketRecordPage'),
  'TicketRecordPage',
);
const TicketCreatePage = lazyScreen(
  () => import('../pages/ticket/TicketCreatePage'),
  'TicketCreatePage',
);
const TicketSlaPage = lazyScreen(() => import('../pages/ticket/TicketSlaPage'), 'TicketSlaPage');
const NotificationListPage = lazyScreen(
  () => import('../pages/thong-bao/NotificationListPage'),
  'NotificationListPage',
);
const NotificationConfigPage = lazyScreen(
  () => import('../pages/thong-bao/NotificationConfigPage'),
  'NotificationConfigPage',
);
const TicketCategoriesPage = lazyScreen(
  () => import('../pages/ticket/TicketCategoriesPage'),
  'TicketCategoriesPage',
);
const BranchRoomPage = lazyScreen(() => import('../pages/co-so/BranchRoomPage'), 'BranchRoomPage');
const TeachingProfilePage = lazyScreen(
  () => import('../pages/ho-so-day/TeachingProfilePage'),
  'TeachingProfilePage',
);
const TaskListPage = lazyScreen(() => import('../pages/phieu/TaskListPage'), 'TaskListPage');
const TaskDestinationListPage = lazyScreen(
  () => import('../pages/phieu-den/TaskDestinationListPage'),
  'TaskDestinationListPage',
);
const TaskDestinationPage = lazyScreen(
  () => import('../pages/phieu-den/TaskDestinationPage'),
  'TaskDestinationPage',
);
const TaskRecordPage = lazyScreen(() => import('../pages/phieu/TaskRecordPage'), 'TaskRecordPage');
const GatedCrmEntry = lazyScreen(() => import('../pages/common/PortalPages'), 'GatedCrmEntry');
const LeadListPage = lazyScreen(() => import('../pages/lead/LeadListPage'), 'LeadListPage');
const OpportunityListPage = lazyScreen(
  () => import('../pages/co-hoi/OpportunityListPage'),
  'OpportunityListPage',
);
const QuotationListPage = lazyScreen(
  () => import('../pages/bao-gia/QuotationListPage'),
  'QuotationListPage',
);
const ReceiptRecordPage = lazyScreen(
  () => import('../pages/phieu-thu/ReceiptRecordPage'),
  'ReceiptRecordPage',
);
const ReceiptPrintPage = lazyScreen(
  () => import('../pages/phieu-thu/ReceiptPrintPage'),
  'ReceiptPrintPage',
);
const MoneyInListPage = lazyScreen(
  () => import('../pages/thu-tien/TreasuryListPages'),
  'MoneyInListPage',
);
const ReceivableListPage = lazyScreen(
  () => import('../pages/thu-tien/TreasuryListPages'),
  'ReceivableListPage',
);
const ApproverConfigPage = lazyScreen(
  () => import('../pages/nguoi-duyet-ticket/ApproverConfigPage'),
  'ApproverConfigPage',
);
const ReceiptReconcilePage = lazyScreen(
  () => import('../pages/doi-soat/ReceiptReconcilePage'),
  'ReceiptReconcilePage',
);
const ReceiptListPage = lazyScreen(
  () => import('../pages/phieu-thu/ReceiptListPage'),
  'ReceiptListPage',
);
const VoucherListPage = lazyScreen(
  () => import('../pages/phieu-chi/VoucherListPage'),
  'VoucherListPage',
);
const VoucherRecordPage = lazyScreen(
  () => import('../pages/phieu-chi/VoucherRecordPage'),
  'VoucherRecordPage',
);
const VoucherPrintPage = lazyScreen(
  () => import('../pages/phieu-chi/VoucherPrintPage'),
  'VoucherPrintPage',
);
const BalanceListPage = lazyScreen(
  () => import('../pages/so-du/BalanceListPage'),
  'BalanceListPage',
);
const BalanceHistoryPage = lazyScreen(
  () => import('../pages/so-du/BalanceHistoryPage'),
  'BalanceHistoryPage',
);
const SessionRequestListPage = lazyScreen(
  () => import('../pages/yeu-cau-buoi/SessionRequestListPage'),
  'SessionRequestListPage',
);
const SessionRequestMakeupPage = lazyScreen(
  () => import('../pages/yeu-cau-buoi/SessionRequestMakeupPage'),
  'SessionRequestMakeupPage',
);
const SessionRequestSupportPage = lazyScreen(
  () => import('../pages/yeu-cau-buoi/SessionRequestSupportPage'),
  'SessionRequestSupportPage',
);
const SessionRequestCreatePage = lazyScreen(
  () => import('../pages/yeu-cau-buoi/SessionRequestCreatePage'),
  'SessionRequestCreatePage',
);
const OrderCreatePage = lazyScreen(
  () => import('../pages/don-hang/OrderCreatePage'),
  'OrderCreatePage',
);
const OrderListPage = lazyScreen(() => import('../pages/don-hang/OrderListPage'), 'OrderListPage');
const OrderPrintPage = lazyScreen(
  () => import('../pages/don-hang/OrderPrintPage'),
  'OrderPrintPage',
);
const OrderRecordPage = lazyScreen(
  () => import('../pages/don-hang/OrderRecordPage'),
  'OrderRecordPage',
);
const QuotationCreatePage = lazyScreen(
  () => import('../pages/bao-gia/QuotationCreatePage'),
  'QuotationCreatePage',
);
const QuotationRecordPage = lazyScreen(
  () => import('../pages/bao-gia/QuotationRecordPage'),
  'QuotationRecordPage',
);
const QuotationPrintPage = lazyScreen(
  () => import('../pages/bao-gia/QuotationPrintPage'),
  'QuotationPrintPage',
);
const OpportunityRecordPage = lazyScreen(
  () => import('../pages/co-hoi/OpportunityRecordPage'),
  'OpportunityRecordPage',
);
const OpportunityCreatePage = lazyScreen(
  () => import('../pages/co-hoi/OpportunityCreatePage'),
  'OpportunityCreatePage',
);
const ImportDataPage = lazyScreen(
  () => import('../pages/nhap-du-lieu/ImportDataPage'),
  'ImportDataPage',
);
const CatalogPage = lazyScreen(() => import('../pages/danh-muc/CatalogPage'), 'CatalogPage');
const RoleListPage = lazyScreen(() => import('../pages/vai-tro/RoleListPage'), 'RoleListPage');
const LateTeachersPage = lazyScreen(
  () => import('../pages/bao-cao-tre-han/LateTeachersPage'),
  'LateTeachersPage',
);
const LoginLogPage = lazyScreen(
  () => import('../pages/nhat-ky-dang-nhap/LoginLogPage'),
  'LoginLogPage',
);
const AuditLogPage = lazyScreen(() => import('../pages/nhat-ky/AuditLogPage'), 'AuditLogPage');
const TeachingHoursPage = lazyScreen(
  () => import('../pages/bao-cao-gio-day/TeachingHoursPage'),
  'TeachingHoursPage',
);
const OverviewPage = lazyScreen(() => import('../pages/bao-cao/OverviewPage'), 'OverviewPage');
// Báo cáo Khối Kinh doanh (14.1): khung riêng theo bản mẫu thay khung CRM, hai màn Tầng 1 và Tầng 2.
// Tải song song mã khung, cổng quyền và hai màn chính (Chat 11:46 28/12): trước đây ba tệp nối tiếp nhau (khung → GatedCrmEntry → màn),
// mỗi tệp chỉ bắt đầu tải khi tệp trước đã dựng xong. import() cùng tệp dùng chung một lần tải nên các lazyScreen bên dưới không tải lại.
const ReportShell = lazyScreen(() => {
  void import('../pages/common/PortalPages');
  void import('../pages/bao-cao-kd/ReportPages');
  return import('../pages/bao-cao-kd/ReportShell');
}, 'ReportShell');
const CompanyOverviewPage = lazyScreen(
  () => import('../pages/bao-cao-kd/ReportPages'),
  'CompanyOverviewPage',
);
const BranchDetailPage = lazyScreen(
  () => import('../pages/bao-cao-kd/ReportPages'),
  'BranchDetailPage',
);
const DoanhSoPage = lazyScreen(() => import('../pages/bao-cao-kd/man/DoanhSoPage'), 'DoanhSoPage');
const TaiTucPage = lazyScreen(() => import('../pages/bao-cao-kd/man/TaiTucPage'), 'TaiTucPage');
const NhanVienPage = lazyScreen(
  () => import('../pages/bao-cao-kd/man/NhanVienPage'),
  'NhanVienPage',
);
const ThuNoPage = lazyScreen(() => import('../pages/bao-cao-kd/thu-no/DebtPage'), 'DebtPage');
const PermissionMatrixPage = lazyScreen(
  () => import('../pages/ma-tran/PermissionMatrixPage'),
  'PermissionMatrixPage',
);
const RubricPage = lazyScreen(() => import('../pages/rubric/RubricPage'), 'RubricPage');
const CampaignPage = lazyScreen(() => import('../pages/chien-dich/CampaignPage'), 'CampaignPage');
const HolidayPage = lazyScreen(() => import('../pages/ngay-nghi/HolidayPage'), 'HolidayPage');
const LessonListPage = lazyScreen(
  () => import('../pages/khung-chuong-trinh/LessonListPage'),
  'LessonListPage',
);
const CurriculumFramePage = lazyScreen(
  () => import('../pages/khung-chuong-trinh/CurriculumFramePage'),
  'CurriculumFramePage',
);
const DiscountPolicyPage = lazyScreen(
  () => import('../pages/chiet-khau/DiscountPolicyPage'),
  'DiscountPolicyPage',
);
const PaymentTermPage = lazyScreen(
  () => import('../pages/dieu-khoan/PaymentTermPage'),
  'PaymentTermPage',
);
const FeatureFlagsPage = lazyScreen(
  () => import('../pages/cong-tac/FeatureFlagsPage'),
  'FeatureFlagsPage',
);
const SettingsPage = lazyScreen(() => import('../pages/tham-so/SettingsPage'), 'SettingsPage');
const SalesTargetPage = lazyScreen(
  () => import('../pages/muc-tieu/SalesTargetPage'),
  'SalesTargetPage',
);
const PackageRecordPage = lazyScreen(
  () => import('../pages/goi-ban/PackageRecordPage'),
  'PackageRecordPage',
);
const PackageListPage = lazyScreen(
  () => import('../pages/goi-ban/PackageListPage'),
  'PackageListPage',
);
const PriceListPage = lazyScreen(() => import('../pages/bang-gia/PriceListPage'), 'PriceListPage');
const UserListPage = lazyScreen(() => import('../pages/nguoi-dung/UserListPage'), 'UserListPage');
const ParentAccountPage = lazyScreen(
  () => import('../pages/tai-khoan-phu-huynh/ParentAccountPage'),
  'ParentAccountPage',
);
const StudentAccountPage = lazyScreen(
  () => import('../pages/tai-khoan-hoc-sinh/StudentAccountPage'),
  'StudentAccountPage',
);
const GradePromotionPage = lazyScreen(
  () => import('../pages/len-khoi/GradePromotionPage'),
  'GradePromotionPage',
);
const UserRecordPage = lazyScreen(
  () => import('../pages/nguoi-dung/UserRecordPage'),
  'UserRecordPage',
);
const ClassListPage = lazyScreen(() => import('../pages/lop/ClassListPage'), 'ClassListPage');
const ClassFormPage = lazyScreen(() => import('../pages/lop/ClassFormPage'), 'ClassFormPage');
const ClassStudentsPage = lazyScreen(
  () => import('../pages/lop/ClassStudentsPage'),
  'ClassStudentsPage',
);
const ClassRecordPage = lazyScreen(() => import('../pages/lop/ClassRecordPage'), 'ClassRecordPage');
const WeekCalendarPage = lazyScreen(
  () => import('../pages/lop/WeekCalendarPage'),
  'WeekCalendarPage',
);
const ParentListPage = lazyScreen(
  () => import('../pages/khach-hang/CustomerListPages'),
  'ParentListPage',
);
const StudentListPage = lazyScreen(
  () => import('../pages/khach-hang/CustomerListPages'),
  'StudentListPage',
);
const ParentRecordPage = lazyScreen(
  () => import('../pages/khach-hang/ParentRecordPage'),
  'ParentRecordPage',
);
const StudentRecordPage = lazyScreen(
  () => import('../pages/khach-hang/StudentRecordPage'),
  'StudentRecordPage',
);
const TestListPage = lazyScreen(() => import('../pages/phieu/TestListPage'), 'TestListPage');
const TestRecordPage = lazyScreen(() => import('../pages/phieu/TestRecordPage'), 'TestRecordPage');
const LeadRecordPage = lazyScreen(() => import('../pages/lead/LeadRecordPage'), 'LeadRecordPage');
const HomeworkToGradePage = lazyScreen(
  () => import('../pages/gv/HomeworkToGradePage'),
  'HomeworkToGradePage',
);
const TestGradingPage = lazyScreen(() => import('../pages/gv/TestGradingPage'), 'TestGradingPage');
const TeacherClassesPage = lazyScreen(
  () => import('../pages/gv/TeacherClassesPage'),
  'TeacherClassesPage',
);
const TeacherClassPage = lazyScreen(
  () => import('../pages/gv/TeacherClassPage'),
  'TeacherClassPage',
);
const TeacherReportPage = lazyScreen(
  () => import('../pages/gv/TeacherReportPage'),
  'TeacherReportPage',
);
const TeacherStudentPage = lazyScreen(
  () => import('../pages/gv/TeacherStudentPage'),
  'TeacherStudentPage',
);
const TeacherNotificationsPage = lazyScreen(
  () => import('../pages/gv/TeacherNotificationsPage'),
  'TeacherNotificationsPage',
);
const TeacherTicketsPage = lazyScreen(
  () => import('../pages/gv/TeacherTicketsPage'),
  'TeacherTicketsPage',
);
const TeacherTicketDetailPage = lazyScreen(
  () => import('../pages/gv/TeacherTicketDetailPage'),
  'TeacherTicketDetailPage',
);
const TeacherTicketCreatePage = lazyScreen(
  () => import('../pages/gv/TeacherTicketCreatePage'),
  'TeacherTicketCreatePage',
);
const ExpiringListPage = lazyScreen(
  () => import('../pages/sap-het-gio/ExpiringListPage'),
  'ExpiringListPage',
);
const TeacherLichPage = lazyScreen(() => import('../pages/gv/TeacherLichPage'), 'TeacherLichPage');
const ParentHomePage = lazyScreen(() => import('../pages/ph/ParentHomePage'), 'ParentHomePage');
const StudentSchedulePage = lazyScreen(
  () => import('../pages/hoc/StudentSchedulePage'),
  'StudentSchedulePage',
);
const StudentResultsPage = lazyScreen(
  () => import('../pages/hoc/StudentResultsPage'),
  'StudentResultsPage',
);
const StudentReviewsPage = lazyScreen(
  () => import('../pages/hoc/StudentReviewsPage'),
  'StudentReviewsPage',
);
const StudentHomePage = lazyScreen(() => import('../pages/hoc/StudentHomePage'), 'StudentHomePage');
const StudentAssignmentsPage = lazyScreen(
  () => import('../pages/hoc/StudentAssignmentsPage'),
  'StudentAssignmentsPage',
);
const StudentAssignmentPage = lazyScreen(
  () => import('../pages/hoc/StudentAssignmentPage'),
  'StudentAssignmentPage',
);
const ParentResultsPage = lazyScreen(
  () => import('../pages/ph/ParentResultsPage'),
  'ParentResultsPage',
);
const ParentRequestsPage = lazyScreen(
  () => import('../pages/ph/ParentRequestsPages'),
  'ParentRequestsPage',
);
const ParentRequestNewPage = lazyScreen(
  () => import('../pages/ph/ParentRequestsPages'),
  'ParentRequestNewPage',
);
const ParentRequestDetailPage = lazyScreen(
  () => import('../pages/ph/ParentRequestsPages'),
  'ParentRequestDetailPage',
);
const ParentSchedulePage = lazyScreen(
  () => import('../pages/ph/ParentSchedulePage'),
  'ParentSchedulePage',
);
const ParentFeesPage = lazyScreen(() => import('../pages/ph/ParentFeesPage'), 'ParentFeesPage');
const ParentOrderPage = lazyScreen(() => import('../pages/ph/ParentOrderPage'), 'ParentOrderPage');
const ProfilePage = lazyScreen(() => import('../pages/common/ProfilePage'), 'ProfilePage');
const DemoDataPage = lazyScreen(() => import('../pages/du-lieu-mau/DemoDataPage'), 'DemoDataPage');
const GuidePage = lazyScreen(() => import('../pages/huong-dan/GuidePage'), 'GuidePage');
const HomePage = lazyScreen(() => import('../pages/HomePage'), 'HomePage');
const DetailDemoPage = lazyScreen(() => import('../pages/dev/DetailDemoPage'), 'DetailDemoPage');
const DialogsDemoPage = lazyScreen(() => import('../pages/dev/DialogsDemoPage'), 'DialogsDemoPage');
const ListDemoPage = lazyScreen(() => import('../pages/dev/ListDemoPage'), 'ListDemoPage');
const PatternPage = lazyScreen(() => import('../pages/dev/PatternPage'), 'PatternPage');

// Trang mẫu thành phần: chỉ có ở bản thử nghiệm, xem trước và local; bản chạy thật không có route này.
const SHOW_PATTERNS = parseAppEnv(import.meta.env.VITE_APP_ENV) !== 'production';

export const routes: RouteObject[] = [
  {
    path: '/',
    errorElement: <RouteErrorPage />,
    children: [
      { index: true, element: <RootRedirect /> },
      // Đăng nhập và các bước bắt buộc (khuôn K11).
      { path: 'dang-nhap', element: <LoginPage /> },
      { path: 'dang-nhap/hoc-sinh', element: <StudentLoginPage /> },
      { path: 'dang-nhap/phu-huynh', element: <ParentLoginPage /> },
      { path: 'xac-thuc-hai-buoc', element: <MfaVerifyPage /> },
      { path: 'thiet-lap-hai-buoc', element: <MfaSetupPage /> },
      { path: 'quen-mat-khau', element: <ForgotPasswordPage /> },
      { path: 'dat-mat-khau', element: <ResetPasswordPage /> },
      { path: 'doi-mat-khau', element: <ChangePasswordPage /> },
      { path: 'khong-dang-nhap-duoc', element: <CannotLoginPage /> },
      { path: 'chon-cong', element: <ChoosePortalPage /> },
      { path: 'khong-co-quyen', element: <NoPortalPage /> },
      ...(SHOW_PATTERNS
        ? [
            {
              path: 'dev',
              element: (
                <RequirePortal portal="crm">
                  <CrmShell />
                </RequirePortal>
              ),
              children: [
                { path: 'khuon', element: <PatternPage /> },
                { path: 'danh-sach', element: <ListDemoPage /> },
                { path: 'chi-tiet', element: <DetailDemoPage /> },
                { path: 'hop-thoai', element: <DialogsDemoPage /> },
              ],
            } satisfies RouteObject,
          ]
        : []),
      // Trang kiểm tra kết nối (bước 1), không nằm trong menu.
      { path: 'trang-thai', element: <HomePage /> },
      // Báo cáo Khối Kinh doanh: vẫn trong cổng CRM (cùng đăng nhập), khung riêng theo bản mẫu (Q-91).
      // Quyền từng màn (BC_KD_TONG_QUAN, BC_KD_CO_SO) kiểm trong ReportShell và trong app.report_business.
      {
        path: 'crm/bao-cao-kd',
        element: (
          <RequirePortal portal="crm">
            <ReportShell />
          </RequirePortal>
        ),
        children: [
          {
            path: 'tong-quan',
            element: (
              <GatedCrmEntry slug="bao-cao-kd/tong-quan">
                <CompanyOverviewPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'co-so',
            element: (
              <GatedCrmEntry slug="bao-cao-kd/co-so">
                <BranchDetailPage />
              </GatedCrmEntry>
            ),
          },

          // Màn bổ sung của Khối Kinh doanh (bản mẫu 24/12): dưới từng loại báo cáo, cùng quyền và bộ lọc; mỗi màn một tệp
          // (man/ của Code B, D; thu-no/DebtPage của Code E).
          {
            path: 'tong-quan/doanh-so',
            element: (
              <GatedCrmEntry slug="bao-cao-kd/tong-quan">
                <DoanhSoPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'tong-quan/tai-tuc',
            element: (
              <GatedCrmEntry slug="bao-cao-kd/tong-quan">
                <TaiTucPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'tong-quan/nhan-vien',
            element: (
              <GatedCrmEntry slug="bao-cao-kd/tong-quan">
                <NhanVienPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'tong-quan/thu-no',
            element: (
              <GatedCrmEntry slug="bao-cao-kd/tong-quan">
                <ThuNoPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'co-so/doanh-so',
            element: (
              <GatedCrmEntry slug="bao-cao-kd/co-so">
                <DoanhSoPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'co-so/tai-tuc',
            element: (
              <GatedCrmEntry slug="bao-cao-kd/co-so">
                <TaiTucPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'co-so/nhan-vien',
            element: (
              <GatedCrmEntry slug="bao-cao-kd/co-so">
                <NhanVienPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'co-so/thu-no',
            element: (
              <GatedCrmEntry slug="bao-cao-kd/co-so">
                <ThuNoPage />
              </GatedCrmEntry>
            ),
          },
        ],
      },
      {
        path: 'crm',
        element: (
          <RequirePortal portal="crm">
            <CrmShell />
          </RequirePortal>
        ),
        children: [
          { index: true, element: <CrmHome /> },
          { path: 'huong-dan/:slug?', element: <GuidePage /> },
          { path: 'tai-khoan', element: <ProfilePage /> },
          { path: 'du-lieu-mau', element: <DemoDataPage /> },
          {
            path: 'lead',
            element: (
              <GatedCrmEntry slug="lead">
                <LeadListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'lead/moi',
            element: (
              <GatedCrmEntry slug="lead" need={['LEAD', 'TAO']}>
                <LeadRecordPage creating />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'lead/:id',
            element: (
              <GatedCrmEntry slug="lead">
                <LeadRecordPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'co-hoi/moi',
            element: (
              <GatedCrmEntry slug="co-hoi" need={['OPPORTUNITY', 'TAO']}>
                <OpportunityCreatePage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'co-hoi',
            element: (
              <GatedCrmEntry slug="co-hoi">
                <OpportunityListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'co-hoi/:id',
            element: (
              <GatedCrmEntry slug="co-hoi">
                <OpportunityRecordPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'bao-gia',
            element: (
              <GatedCrmEntry slug="bao-gia">
                <QuotationListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'phieu-thu',
            element: (
              <GatedCrmEntry slug="phieu-thu">
                <ReceiptListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'phieu-thu/:id/in',
            element: (
              <GatedCrmEntry slug="phieu-thu">
                <ReceiptPrintPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'phieu-thu/:id',
            element: (
              <GatedCrmEntry slug="phieu-thu">
                <ReceiptRecordPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'phieu-chi',
            element: (
              <GatedCrmEntry slug="phieu-chi">
                <VoucherListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'phieu-chi/:id/in',
            element: (
              <GatedCrmEntry slug="phieu-chi">
                <VoucherPrintPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'phieu-chi/:id',
            element: (
              <GatedCrmEntry slug="phieu-chi">
                <VoucherRecordPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'so-du-khach-hang',
            element: (
              <GatedCrmEntry slug="so-du-khach-hang">
                <BalanceListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'so-du-khach-hang/:parentId',
            element: (
              <GatedCrmEntry slug="so-du-khach-hang">
                <BalanceHistoryPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'khoan-tien-vao',
            element: (
              <GatedCrmEntry slug="khoan-tien-vao">
                <MoneyInListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'doi-soat-thu-tien',
            element: (
              <GatedCrmEntry slug="doi-soat-thu-tien">
                <ReceiptReconcilePage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'cong-no',
            element: (
              <GatedCrmEntry slug="cong-no">
                <ReceivableListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'cho-ke-toan-duyet',
            element: (
              <GatedCrmEntry slug="cho-ke-toan-duyet">
                <ReceiptListPage waitingAccounting />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'viec-cua-toi',
            element: (
              <GatedCrmEntry slug="viec-cua-toi">
                <PrefetchMyWork />
                <MyWorkPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'viec-cho-duyet',
            element: (
              <GatedCrmEntry slug="viec-cho-duyet">
                <ApprovalsPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'tai-tuc',
            element: (
              <GatedCrmEntry slug="tai-tuc">
                <UpsaleListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'tai-tuc/:id',
            element: (
              <GatedCrmEntry slug="tai-tuc">
                <UpsaleRecordPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'doi-chieu-tai-tuc',
            element: (
              <GatedCrmEntry slug="doi-chieu-tai-tuc">
                <ReconcilePage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'ticket',
            element: (
              <GatedCrmEntry slug="ticket">
                <TicketListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'phieu-nghiep-vu',
            element: (
              <GatedCrmEntry slug="phieu-nghiep-vu">
                <TaskListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'phieu-chuyen-co-so-den',
            element: (
              <GatedCrmEntry slug="phieu-chuyen-co-so-den">
                <TaskDestinationListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'phieu-chuyen-co-so-den/:id',
            element: (
              <GatedCrmEntry slug="phieu-chuyen-co-so-den">
                <TaskDestinationPage />
              </GatedCrmEntry>
            ),
          },
          // 28/11 anh bỏ mục menu CS-16 «Nhận xét chờ gửi»: đường dẫn cũ về Trang chủ CRM.
          { path: 'nhan-xet-cho-gui', element: <Navigate to="/crm" replace /> },
          {
            path: 'phieu-nghiep-vu/:id',
            element: (
              <GatedCrmEntry slug="phieu-nghiep-vu">
                <TaskRecordPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'ticket/moi',
            element: (
              <GatedCrmEntry slug="ticket">
                <TicketCreatePage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'ticket/:id',
            element: (
              <GatedCrmEntry slug="ticket">
                <TicketRecordPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'ghi-danh',
            element: (
              <GatedCrmEntry slug="ghi-danh">
                <EnrollmentListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'ghi-danh/:id',
            element: (
              <GatedCrmEntry slug="ghi-danh">
                <EnrollmentRecordPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'ghi-danh/:id/so-gio',
            element: (
              <GatedCrmEntry slug="ghi-danh">
                <EnrollmentLedgerPage />
              </GatedCrmEntry>
            ),
          },
          // Đường cũ của «Điểm danh trong ngày» chuyển sang màn «Điểm danh».
          { path: 'diem-danh-trong-ngay', element: <Navigate to="/crm/diem-danh" replace /> },
          {
            path: 'sap-het-gio',
            element: (
              <GatedCrmEntry slug="sap-het-gio">
                <ExpiringListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'cho-xep-lop',
            // Hàng chờ xếp lớp đã bỏ (27/11): đường dẫn cũ mở danh sách Ghi danh đã lọc Chờ xếp lớp.
            element: <Navigate to="/crm/ghi-danh?loc=cho-xep-lop" replace />,
          },
          {
            path: 'buoi-hoc',
            element: (
              <GatedCrmEntry slug="buoi-hoc">
                <SessionListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'buoi-hoc/:id',
            element: (
              <GatedCrmEntry slug="buoi-hoc">
                <SessionRecordPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'buoi-hoc/:id/nhan-xet',
            element: (
              <GatedCrmEntry slug="buoi-hoc">
                <SessionReviewPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'yeu-cau-buoi',
            element: (
              <GatedCrmEntry slug="yeu-cau-buoi">
                <SessionRequestListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'yeu-cau-buoi/tao-hoc-bu',
            element: (
              <GatedCrmEntry slug="yeu-cau-buoi">
                <SessionRequestMakeupPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'yeu-cau-buoi/tao-bo-tro',
            element: (
              <GatedCrmEntry slug="yeu-cau-buoi">
                <SessionRequestSupportPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'yeu-cau-buoi/tao-cung-co',
            element: (
              <GatedCrmEntry slug="yeu-cau-buoi">
                <SessionRequestCreatePage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'buoi-chua-done',
            element: <Navigate to="/crm/buoi-hoc?loc=chua-hoan-tat" replace />,
          },
          {
            path: 'diem-danh',
            element: (
              <GatedCrmEntry slug="diem-danh">
                <AttendancePage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'diem-danh/buoi/:id',
            element: (
              <GatedCrmEntry slug="diem-danh">
                <SessionOpsPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'don-hang',
            element: (
              <GatedCrmEntry slug="don-hang">
                <OrderListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'don-hang/:id/in',
            element: (
              <GatedCrmEntry slug="don-hang">
                <OrderPrintPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'don-hang/:id',
            element: (
              <GatedCrmEntry slug="don-hang">
                <OrderRecordPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'don-hang/tao',
            element: (
              <GatedCrmEntry slug="don-hang">
                <OrderCreatePage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'bao-gia/tao',
            element: (
              <GatedCrmEntry slug="bao-gia">
                <QuotationCreatePage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'bao-gia/:id/in',
            element: (
              <GatedCrmEntry slug="bao-gia">
                <QuotationPrintPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'bao-gia/:id',
            element: (
              <GatedCrmEntry slug="bao-gia">
                <QuotationRecordPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'phieu-kiem-tra',
            element: (
              <GatedCrmEntry slug="phieu-kiem-tra">
                <TestListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'phieu-kiem-tra/:id',
            element: (
              <GatedCrmEntry slug="phieu-kiem-tra">
                <TestRecordPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'quan-tri/nhap-du-lieu',
            element: (
              <GatedCrmEntry slug="quan-tri/nhap-du-lieu">
                <ImportDataPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'cau-hinh/nhom-ticket',
            element: (
              <GatedCrmEntry slug="cau-hinh/nhom-ticket">
                <TicketCategoriesPage />
              </GatedCrmEntry>
            ),
          },
          // Q-197: thông báo của chính mình, ai đăng nhập cũng xem (chân chuông «Xem tất cả thông báo», ô nổi gộp).
          { path: 'thong-bao', element: <NotificationListPage /> },
          {
            path: 'cau-hinh/thong-bao',
            element: (
              <GatedCrmEntry slug="cau-hinh/thong-bao">
                <NotificationConfigPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'cau-hinh/sla-ticket',
            element: (
              <GatedCrmEntry slug="cau-hinh/sla-ticket">
                <TicketSlaPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'cau-hinh/goi-ban',
            element: (
              <GatedCrmEntry slug="cau-hinh/goi-ban">
                <PackageListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'cau-hinh/goi-ban/:id',
            element: (
              <GatedCrmEntry slug="cau-hinh/goi-ban">
                <PackageRecordPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'cau-hinh/bang-gia',
            element: (
              <GatedCrmEntry slug="cau-hinh/bang-gia">
                <PriceListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'quan-tri/danh-muc',
            element: (
              <GatedCrmEntry slug="quan-tri/danh-muc">
                <CatalogPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'quan-tri/ma-tran-quyen',
            element: (
              <GatedCrmEntry slug="quan-tri/ma-tran-quyen">
                <PermissionMatrixPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'quan-tri/co-so',
            element: (
              <GatedCrmEntry slug="quan-tri/co-so">
                <BranchRoomPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'quan-tri/giao-vien',
            element: (
              <GatedCrmEntry slug="quan-tri/giao-vien">
                <TeachingProfilePage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'cau-hinh/rubric',
            element: (
              <GatedCrmEntry slug="cau-hinh/rubric">
                <RubricPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'cau-hinh/khung-chuong-trinh/:id',
            element: (
              <GatedCrmEntry slug="cau-hinh/khung-chuong-trinh">
                <LessonListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'cau-hinh/khung-chuong-trinh',
            element: (
              <GatedCrmEntry slug="cau-hinh/khung-chuong-trinh">
                <CurriculumFramePage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'cau-hinh/ngay-nghi',
            element: (
              <GatedCrmEntry slug="cau-hinh/ngay-nghi">
                <HolidayPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'cau-hinh/nguoi-duyet-ticket',
            element: (
              <GatedCrmEntry slug="cau-hinh/nguoi-duyet-ticket">
                <ApproverConfigPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'cau-hinh/chiet-khau',
            element: (
              <GatedCrmEntry slug="cau-hinh/chiet-khau">
                <DiscountPolicyPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'cau-hinh/dieu-khoan-thanh-toan',
            element: (
              <GatedCrmEntry slug="cau-hinh/dieu-khoan-thanh-toan">
                <PaymentTermPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'quan-tri/cong-tac',
            element: (
              <GatedCrmEntry slug="quan-tri/cong-tac">
                <FeatureFlagsPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'cau-hinh/muc-tieu-thang',
            element: (
              <GatedCrmEntry slug="cau-hinh/muc-tieu-thang">
                <SalesTargetPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'quan-tri/tham-so',
            element: (
              <GatedCrmEntry slug="quan-tri/tham-so">
                <SettingsPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'quan-tri/nhat-ky-dang-nhap',
            element: (
              <GatedCrmEntry slug="quan-tri/nhat-ky-dang-nhap">
                <LoginLogPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'quan-tri/nhat-ky',
            element: (
              <GatedCrmEntry slug="quan-tri/nhat-ky">
                <AuditLogPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'bao-cao/giao-vien-tre-han',
            element: (
              <GatedCrmEntry slug="bao-cao/giao-vien-tre-han">
                <LateTeachersPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'bao-cao/gio-day',
            element: (
              <GatedCrmEntry slug="bao-cao/gio-day">
                <TeachingHoursPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'chien-dich',
            element: (
              <GatedCrmEntry slug="chien-dich">
                <CampaignPage />
              </GatedCrmEntry>
            ),
          },
          // Đường cũ (trước Soi UX 2, 23/12): giữ cho dấu trang cũ.
          { path: 'cau-hinh/chien-dich', element: <Navigate to="/crm/chien-dich" replace /> },
          {
            path: 'bao-cao/tong-quan',
            element: (
              <GatedCrmEntry slug="bao-cao/tong-quan">
                <OverviewPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'quan-tri/vai-tro',
            element: (
              <GatedCrmEntry slug="quan-tri/vai-tro">
                <RoleListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'quan-tri/nguoi-dung',
            element: (
              <GatedCrmEntry slug="quan-tri/nguoi-dung">
                <UserListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'quan-tri/tai-khoan-phu-huynh',
            element: (
              <GatedCrmEntry slug="quan-tri/tai-khoan-phu-huynh">
                <ParentAccountPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'quan-tri/tai-khoan-hoc-sinh',
            element: (
              <GatedCrmEntry slug="quan-tri/tai-khoan-hoc-sinh">
                <StudentAccountPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'len-khoi-dau-nam',
            element: (
              <GatedCrmEntry slug="len-khoi-dau-nam">
                <GradePromotionPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'quan-tri/nguoi-dung/:id',
            element: (
              <GatedCrmEntry slug="quan-tri/nguoi-dung">
                <UserRecordPage />
              </GatedCrmEntry>
            ),
          },
          // Màn danh sách Lịch hẹn đã bỏ (anh yêu cầu 01/12); đường cũ gõ tay hoặc đã lưu về «Việc của tôi».
          { path: 'lich-hen', element: <Navigate to="/crm/viec-cua-toi" replace /> },
          {
            path: 'lop',
            element: (
              <GatedCrmEntry slug="lop">
                <ClassListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'lich-tuan',
            element: (
              <GatedCrmEntry slug="lich-tuan">
                <WeekCalendarPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'lop/tao',
            element: (
              <GatedCrmEntry slug="lop" need={['CLASS', 'TAO']}>
                <ClassFormPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'lop/:id/sua',
            element: (
              <GatedCrmEntry slug="lop" need={['CLASS', 'SUA']}>
                <ClassFormPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'lop/:id/hoc-sinh',
            element: (
              <GatedCrmEntry slug="lop">
                <ClassStudentsPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'lop/:id',
            element: (
              <GatedCrmEntry slug="lop">
                <ClassRecordPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'phu-huynh',
            element: (
              <GatedCrmEntry slug="phu-huynh">
                <ParentListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'phu-huynh/:id',
            element: (
              <GatedCrmEntry slug="phu-huynh">
                <ParentRecordPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'hoc-sinh',
            element: (
              <GatedCrmEntry slug="hoc-sinh">
                <StudentListPage />
              </GatedCrmEntry>
            ),
          },
          {
            path: 'hoc-sinh/:id',
            element: (
              <GatedCrmEntry slug="hoc-sinh">
                <StudentRecordPage />
              </GatedCrmEntry>
            ),
          },
          { path: '*', element: <CrmSectionPage /> },
        ],
      },
      {
        path: 'gv',
        element: (
          <RequirePortal portal="gv">
            <TeacherShell />
          </RequirePortal>
        ),
        children: [
          { index: true, element: <TeacherTodayPage /> },
          { path: 'huong-dan/:slug?', element: <GuidePage /> },
          { path: 'lich', element: <TeacherLichPage /> },
          // Đường dẫn cũ (dấu trang, tài liệu đã gửi) chuyển sang đường dẫn mới của BA Cổng Giáo viên mục 4.
          { path: 'lich-day', element: <Navigate to="/gv/lich" replace /> },
          { path: 'viec-can-lam', element: <Navigate to={DEBT_PATH} replace /> },
          { path: 'bao-cao', element: <TeacherReportPage /> },
          { path: 'gio-day', element: <Navigate to="/gv/bao-cao" replace /> },
          { path: 'ticket', element: <Navigate to="/gv/ho-tro" replace /> },
          { path: 'ticket/tao', element: <Navigate to="/gv/ho-tro/tao" replace /> },
          { path: 'lop', element: <TeacherClassesPage /> },
          { path: 'lop/:classId', element: <TeacherClassPage /> },
          // Bài LMS (Giao bài, Bài đã giao, Chấm bài) tạm ẩn theo canvas GV11 (Chat 13/12): chuyển về Chi tiết lớp, mã giữ nguyên.
          { path: 'lop/:classId/hoc-sinh/:studentId', element: <TeacherStudentPage /> },
          { path: 'lop/:classId/bai-giao/*', element: <LmsHiddenRedirect /> },
          { path: 'thong-bao', element: <TeacherNotificationsPage /> },
          { path: 'ho-tro', element: <TeacherTicketsPage /> },
          { path: 'ho-tro/tao', element: <TeacherTicketCreatePage /> },
          { path: 'ho-tro/:ticketId', element: <TeacherTicketDetailPage /> },
          { path: 'bai-can-cham', element: <HomeworkToGradePage /> },
          { path: 'phieu-test/:testId', element: <TestGradingPage /> },
          { path: 'buoi/:sessionId', element: <SessionOverviewPage /> },
          { path: 'buoi/:sessionId/noi-dung', element: <SessionContentPage /> },
          { path: 'buoi/:sessionId/cham-btvn', element: <HomeworkGradingPage /> },
          { path: 'buoi/:sessionId/gui-phu-huynh', element: <ParentReportPage /> },
          { path: 'buoi/:sessionId/cham-nhan-xet', element: <ReviewGradingPage /> },
          { path: 'buoi/:sessionId/cham-kiem-tra', element: <ExamGradingPage /> },
          { path: 'buoi/:id/diem-danh', element: <TeacherAttendancePage /> },
          { path: 'tai-khoan', element: <ProfilePage /> },
          { path: 'du-lieu-mau', element: <DemoDataPage /> },
          { path: '*', element: <NotFoundView /> },
        ],
      },
      {
        path: 'hoc',
        element: (
          <RequirePortal portal="hoc">
            <StudentShell />
          </RequirePortal>
        ),
        children: [
          { index: true, element: <StudentHomePage /> },
          { path: 'bai-tap', element: <StudentAssignmentsPage /> },
          { path: 'bai-tap/:id', element: <StudentAssignmentPage /> },
          { path: 'lich', element: <StudentSchedulePage /> },
          { path: 'ket-qua', element: <StudentResultsPage /> },
          { path: 'ket-qua/nhan-xet', element: <StudentReviewsPage /> },
          { path: 'tai-khoan', element: <ProfilePage /> },
          { path: 'du-lieu-mau', element: <DemoDataPage /> },
          { path: '*', element: <NotFoundView /> },
        ],
      },
      {
        path: 'ph',
        element: (
          <RequirePortal portal="ph">
            <ParentShell />
          </RequirePortal>
        ),
        children: [
          { index: true, element: <ParentHomePage /> },
          { path: 'ket-qua', element: <ParentResultsPage /> },
          { path: 'ket-qua/nhan-xet', element: <ParentResultsPage /> },
          { path: 'hoc-phi', element: <ParentFeesPage /> },
          { path: 'hoc-phi/:orderId', element: <ParentOrderPage /> },
          { path: 'lich', element: <ParentSchedulePage /> },
          { path: 'de-nghi', element: <ParentRequestsPage /> },
          { path: 'de-nghi/moi', element: <ParentRequestNewPage /> },
          { path: 'de-nghi/:ticketId', element: <ParentRequestDetailPage /> },
          { path: 'tai-khoan', element: <ProfilePage /> },
          { path: 'du-lieu-mau', element: <DemoDataPage /> },
          { path: '*', element: <NotFoundView /> },
        ],
      },
      { path: '*', element: <NotFoundView /> },
    ],
  },
];
