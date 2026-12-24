// YC-01 Yêu cầu buổi (danh sách và duyệt, khuôn K03 danh sách chung; mig 994, Soi UX Đào tạo dòng 122, 81): tìm, lọc nhanh, Filters, Group By,
// sắp xếp, phân trang ở máy chủ (app.list_session_requests, app.session_request_group_counts). Trưởng cơ sở (Admin duyệt thay) Duyệt hoặc
// Từ chối ở dòng Chờ duyệt; người tạo Huỷ yêu cầu Nháp hoặc Chờ duyệt. Máy chủ quyết quyền và trạng thái (can_approve).
import { useMemo, useState } from 'react';

import { ViewBranchChip } from '../../layout/ViewBranchChip';
import { FromLink } from '../../layout/FromLink';
import { useNavigateFrom } from '../../layout/crumbTrail';
import { errorOf, useIntSetting } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import {
  isPlainObject,
  useListMemory,
  useRememberedListState,
  useRememberedSort,
} from '../../list/listMemory';
import { ListScreen } from '../../list/ListScreen';
import { useAccess } from '../../nav/AccessContext';
import { withViewBranch } from '../../nav/viewBranch';
import { Button, IconButton } from '../../ui/Button';
import { ConfirmDialog, FormDialog } from '../../ui/Dialogs';
import { TextAreaField } from '../../ui/Field';
import { Alert } from '../../ui/Feedback';
import { DropdownMenu } from '../../ui/Overlays';
import { OptionalSelect } from '../../ui/OptionalSelect';
import { useToast } from '../../ui/toastContext';
import { buildLeadGroupTree } from '../lead/leadGroups';
import { useLeadCatalogs } from '../lead/useCatalogs';
import { useLeafRows } from '../lead/useLeadData';
import { buildRequestConfig } from './requestConfig';
import { CREATE_REQUEST_LABEL, requestCreateItems } from './createMenu';
import {
  EMPTY_REQUEST_STATE,
  REQUEST_GROUP_FIELD_OF,
  buildRequestFilters,
  requestGroupFilter,
} from './requestFilters';
import { kindName, roomApproveStep, targetText, whenText, type RequestRow } from './requestLogic';
import {
  useApproveRequest,
  useRequestClashCheck,
  useCancelRequest,
  useRejectRequest,
  useRequestGroupCounts,
  useRequestPage,
} from './useRequestData';
import { ShiftPreview } from './ShiftPreview';

export function SessionRequestListPage() {
  const access = useAccess();
  const toast = useToast();
  const openFrom = useNavigateFrom();
  const pageSize = useIntSetting('list_page_size_default');
  const [state, setState] = useRememberedListState(EMPTY_REQUEST_STATE);
  const [sort, setSort] = useRememberedSort();
  const [paging, setPaging] = useListMemory('paging', { key: '', page: 0 }, isPlainObject);
  const debouncedSearch = useDebounced(state.search);
  // UX-K02: «Cơ sở đang xem» ở thanh trên là phạm vi của danh sách (như các danh sách khác).
  const viewBranch = access.branchFilter;
  const filters = useMemo(
    () =>
      withViewBranch(buildRequestFilters({ ...state, search: debouncedSearch }, sort), viewBranch),
    [state, debouncedSearch, sort, viewBranch],
  );
  const pagingKey = JSON.stringify(filters);
  const page = paging.key === pagingKey ? paging.page : 0;
  const setPage = (next: number) => setPaging({ key: pagingKey, page: next });
  const groupFields = state.group.flatMap((k) =>
    REQUEST_GROUP_FIELD_OF[k] ? [REQUEST_GROUP_FIELD_OF[k]] : [],
  );
  const grouped = groupFields.length > 0;
  const [tick, setTick] = useState(0);
  const list = useRequestPage(filters, page * (pageSize ?? 0), grouped ? null : (pageSize ?? null));
  const counts = useRequestGroupCounts(filters, groupFields, grouped);
  const leaves = useLeafRows<RequestRow>(
    filters,
    null,
    pageSize,
    `${JSON.stringify(filters)}|${tick}`,
    (message) => toast({ tone: 'danger', title: message }),
    'list_session_requests',
  );
  const grouping = useMemo(
    () =>
      grouped && counts.data
        ? buildLeadGroupTree<RequestRow>(
            counts.data,
            groupFields,
            leaves.leaves,
            (key, spec) => leaves.more(key, spec.filters),
            requestGroupFilter,
          )
        : null,
    // groupFields suy ra từ state.group; leaves.more đổi theo bộ lọc.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [grouped, counts.data, state.group, leaves.leaves, leaves.more],
  );
  const rows: RequestRow[] = list.data?.rows ?? [];
  const total = grouped ? (counts.data?.total ?? 0) : (list.data?.total ?? 0);
  const activeQuery = grouped ? counts : list;

  const approve = useApproveRequest();
  const clashCheck = useRequestClashCheck();
  const [clashing, setClashing] = useState<{ row: RequestRow; lines: string[] } | null>(null);
  const cancel = useCancelRequest();
  const [rejecting, setRejecting] = useState<RequestRow | null>(null);
  const [cancelling, setCancelling] = useState<RequestRow | null>(null);
  // Soi UX YC-01 (dao-tao dòng 123): Duyệt mở hộp xác nhận nêu buổi sẽ tạo (củng cố: xem trước dời nhãn bài) trước khi gọi máy chủ.
  const [confirming, setConfirming] = useState<RequestRow | null>(null);
  const [error, setError] = useState<string | null>(null);
  const canCreate = access.can('SESSION', 'TAO');

  // G21: kiểm trùng giờ TRƯỚC khi duyệt. R-LOP-08 (08/12/2026): trùng giờ giáo viên thì không duyệt được (máy chủ chặn, ở đây báo sớm);
  // phòng (mig 1093): sai luật phòng học thì báo sớm, không duyệt (máy chủ cũng chặn); chỉ nhắc sĩ số vượt chỗ thì hỏi lại. Kiểm lỗi thì cứ duyệt như cũ, máy chủ vẫn chặn trùng giáo viên.
  async function startApprove(r: RequestRow) {
    setError(null);
    try {
      const clash = await clashCheck.mutateAsync(r.id);
      if (clash.teacher_clash.length > 0) {
        setError(
          `${clash.teacher_clash.join('. ')}. Không duyệt được: giáo viên, trợ giảng không được có hai buổi chồng giờ.`,
        );
        return;
      }
      const room = roomApproveStep(clash);
      if (room.kind === 'block') {
        setError(room.text);
        return;
      }
      if (room.kind === 'confirm') {
        setClashing({ row: r, lines: room.lines });
        return;
      }
    } catch {
      // Không kiểm được thì không chặn việc duyệt: máy chủ vẫn trả cảnh báo sau khi duyệt.
    }
    await doApprove(r);
  }

  async function doApprove(r: RequestRow) {
    setError(null);
    try {
      const res = await approve.mutateAsync(r.id);
      toast({
        tone: res.warnings.length > 0 ? 'warning' : 'success',
        title:
          res.warnings.length > 0
            ? `Đã duyệt ${r.code}, kèm cảnh báo: ${res.warnings.join(' ')}`
            : `Đã duyệt ${r.code}`,
      });
    } catch (e) {
      setError(errorOf(e).message);
    }
  }

  async function doCancel() {
    if (!cancelling) return;
    setError(null);
    try {
      await cancel.mutateAsync(cancelling.id);
      toast({ tone: 'success', title: `Đã huỷ ${cancelling.code}` });
      setCancelling(null);
    } catch (e) {
      setCancelling(null);
      setError(errorOf(e).message);
    }
  }

  // Soi UX Đào tạo 165 (Chat 08:26 24/12): Duyệt để ngoài; Từ chối, Huỷ yêu cầu gom vào nút «⋯» để cột Xử lý hẹp, không che Tình trạng.
  const actions = (r: RequestRow) => {
    const canCancel = canCreate && (r.status_code === 'NHAP' || r.status_code === 'CHO_DUYET');
    const more = [
      ...(r.can_approve
        ? [{ kind: 'action' as const, label: 'Từ chối', onSelect: () => setRejecting(r) }]
        : []),
      ...(canCancel
        ? [{ kind: 'action' as const, label: 'Huỷ yêu cầu', onSelect: () => setCancelling(r) }]
        : []),
    ];
    return (
      <span className="flex flex-nowrap items-center gap-2 whitespace-nowrap">
        {r.can_approve && (
          <Button
            size="sm"
            variant="primary"
            disabled={approve.isPending || clashCheck.isPending}
            onClick={() => setConfirming(r)}
          >
            Duyệt
          </Button>
        )}
        {more.length > 0 && (
          <DropdownMenu
            trigger={<IconButton icon="more" label={`Thao tác: ${r.code}`} />}
            items={more}
          />
        )}
        {r.status_code === 'CHO_DUYET' && !r.can_approve && (
          <span className="text-caption text-fg-muted">chỉ Trưởng cơ sở duyệt</span>
        )}
        {r.status_code === 'DA_DUYET' && r.created_session_id && (
          <FromLink className="text-link underline" to={`/crm/buoi-hoc/${r.created_session_id}`}>
            Mở buổi
          </FromLink>
        )}
      </span>
    );
  };
  // Cột «Xử lý» dựng lại khi trạng thái nút đổi (đang duyệt, quyền tạo); hàm thao tác chỉ gọi setter và mutation ổn định.
  /* eslint-disable react-hooks/exhaustive-deps */
  const config = useMemo(
    () => buildRequestConfig(access, actions),
    [access, approve.isPending, clashCheck.isPending, canCreate],
  );
  /* eslint-enable react-hooks/exhaustive-deps */

  return (
    <>
      {error !== null && (
        <Alert tone="danger" className="mb-3">
          {error}
        </Alert>
      )}
      <ListScreen
        belowToolbar={<ViewBranchChip branchId={viewBranch} />}
        config={config}
        state={state}
        onStateChange={setState}
        view="list"
        onViewChange={() => undefined}
        actions={
          canCreate
            ? [
                {
                  // Soi UX 2 (SOI2_YC01_menu_mo): một nút mở menu Học bù, Củng cố, Bổ trợ.
                  label: CREATE_REQUEST_LABEL,
                  primary: true,
                  onClick: () => undefined,
                  menu: requestCreateItems(openFrom),
                },
              ]
            : undefined
        }
        rows={rows}
        rowKey={(r) => r.id}
        rowLabel={(r) => `${r.code} ${r.class_code}`}
        sort={sort}
        onSortChange={setSort}
        loading={activeQuery.isPending || activeQuery.isPlaceholderData}
        error={activeQuery.isError ? errorOf(activeQuery.error).message : null}
        onRetry={() => void activeQuery.refetch()}
        onRefresh={() => setTick((t) => t + 1)}
        groupTree={grouping?.tree}
        onGroupToggle={(key, open) => {
          const spec = grouping?.specs.get(key);
          if (spec) leaves.toggle(key, spec.filters, open);
        }}
        pager={
          grouped
            ? undefined
            : {
                from: total === 0 ? 0 : page * (pageSize ?? 0) + 1,
                to: page * (pageSize ?? 0) + rows.length,
                total,
                ...(page > 0 ? { onPrev: () => setPage(page - 1) } : {}),
                ...(page * (pageSize ?? 0) + rows.length < total
                  ? { onNext: () => setPage(page + 1) }
                  : {}),
              }
        }
        emptyMessage={{
          title: 'Chưa có yêu cầu buổi nào',
          // UX-I01 (thư Chat 02:15 25/12): câu theo quyền; người không có quyền tạo không thấy nút «Tạo yêu cầu».
          hint: canCreate
            ? `Bấm «${CREATE_REQUEST_LABEL}» để xin học bù, củng cố hoặc bổ trợ cho một lớp.`
            : 'Yêu cầu học bù, củng cố, bổ trợ đã tạo sẽ hiện ở đây.',
        }}
      />
      <RejectDialog row={rejecting} onClose={() => setRejecting(null)} />
      <ConfirmDialog
        open={confirming !== null}
        onOpenChange={(o) => !o && setConfirming(null)}
        title={confirming ? `Duyệt ${confirming.code}?` : 'Duyệt yêu cầu buổi?'}
        description={confirming ? <ApprovePreview row={confirming} /> : undefined}
        confirmLabel="Duyệt"
        cancelLabel="Quay lại"
        busy={approve.isPending || clashCheck.isPending}
        onConfirm={() => {
          const row = confirming;
          setConfirming(null);
          if (row) void startApprove(row);
        }}
      />
      <ConfirmDialog
        open={clashing !== null}
        onOpenChange={(o) => !o && setClashing(null)}
        title="Sĩ số đông hơn số chỗ của phòng, vẫn duyệt?"
        description={
          clashing ? (
            <span className="flex flex-col gap-1">
              {clashing.lines.map((l) => (
                <span key={l}>{l}</span>
              ))}
            </span>
          ) : undefined
        }
        note="Đây chỉ là lời nhắc, bạn vẫn duyệt được."
        confirmLabel="Vẫn duyệt"
        cancelLabel="Quay lại"
        busy={approve.isPending}
        onConfirm={() => {
          const row = clashing?.row;
          setClashing(null);
          if (row) void doApprove(row);
        }}
      />
      <ConfirmDialog
        open={cancelling !== null}
        onOpenChange={(o) => !o && setCancelling(null)}
        title="Huỷ yêu cầu buổi?"
        description={
          cancelling ? `Huỷ ${cancelling.code}? Yêu cầu sẽ không còn xử lý được nữa.` : undefined
        }
        confirmLabel="Xác nhận huỷ"
        cancelLabel="Giữ lại"
        busy={cancel.isPending}
        onConfirm={() => void doCancel()}
      />
    </>
  );
}

function RejectDialog({ row, onClose }: { row: RequestRow | null; onClose: () => void }) {
  // Khoá theo yêu cầu đang từ chối để dựng lại trạng thái nhập, không dùng effect.
  return row ? <RejectBody key={row.id} row={row} onClose={onClose} /> : null;
}

function RejectBody({ row, onClose }: { row: RequestRow; onClose: () => void }) {
  const toast = useToast();
  const catalogs = useLeadCatalogs();
  const reject = useRejectRequest();
  const [reason, setReason] = useState('');
  const [note, setNote] = useState('');
  const [error, setError] = useState<string | null>(null);
  const needsNote = reason !== '' && catalogs.requiresNote('REJECT_REASON', reason);
  async function submit() {
    setError(null);
    try {
      await reject.mutateAsync({
        id: row.id,
        reason,
        note: note.trim() === '' ? null : note.trim(),
      });
      toast({ tone: 'success', title: `Đã từ chối ${row.code}` });
      onClose();
    } catch (e) {
      setError(errorOf(e).message);
    }
  }
  return (
    <FormDialog
      open
      onOpenChange={(o) => !o && onClose()}
      title="Từ chối yêu cầu buổi"
      subtitle={row.code}
      confirmLabel="Từ chối"
      tone="danger"
      cancelLabel="Đóng"
      canSubmit={reason !== '' && (!needsNote || note.trim() !== '')}
      busy={reject.isPending}
      error={error}
      onSubmit={() => void submit()}
    >
      <div className="flex flex-col gap-3">
        <OptionalSelect
          label="Lý do"
          value={reason}
          onChange={setReason}
          options={catalogs.optionsFor('REJECT_REASON', 'YEU_CAU_BUOI')}
          placeholder="Chọn lý do"
        />
        <TextAreaField
          label="Ghi chú"
          required={needsNote}
          value={note}
          onChange={(e) => setNote(e.target.value)}
        />
      </div>
    </FormDialog>
  );
}

/** Nội dung hộp xác nhận Duyệt: buổi sẽ tạo; củng cố chèn vào lịch lớp nên kèm bảng dời nhãn bài (R-BUOI-04). */
function ApprovePreview({ row }: { row: RequestRow }) {
  return (
    <span className="flex flex-col gap-2">
      <span>
        Tạo buổi {kindName(row.kind).toLowerCase()} cho lớp {row.class_code}: {whenText(row)}
        {row.room_name ? ` · ${row.room_name}` : ''}
        {row.teacher_name ? ` · ${row.teacher_name}` : ''}.
      </span>
      <span>Học sinh: {targetText(row)}.</span>
      {row.kind === 'CUNG_CO' && (
        <>
          <span>Buổi củng cố chèn vào lịch lớp; các buổi sau lùi số buổi.</span>
          <ShiftPreview classId={row.class_id} date={row.session_date} start={row.start_time} />
        </>
      )}
    </span>
  );
}
