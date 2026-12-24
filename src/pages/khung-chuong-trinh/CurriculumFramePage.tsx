// CH-05 Khung chương trình, danh sách phiên bản (khuôn K10, canvas 1aab CH05_*; Admin tạo, Trưởng cơ sở và các vai trò khác chỉ xem, máy tính).
// Luật R-LOP-07 (18/11/2026): mã Môn-Khối-Cấpđộ-Năm, bản kế thêm -v2, -v3; Tạo bản mới sao chép TOÀN BỘ bài từ bản trước; trạng thái chỉ Đang dùng, Ngừng; không xoá khung.
// Máy chủ quyết quyền và mã (app.list_curriculum_frames, create_curriculum_frame, create_curriculum_version, set_curriculum_frame_active); trang chỉ hiện và gọi.
// Mã khung dẫn tới danh sách bài (CH-06); thanh chuyển «Rubric nhận xét, Ngày nghỉ» đã có ở menu trái nên không lặp lại ở đây.
import { useMemo, useState } from 'react';
import { Link } from 'react-router';
import { errorOf, useDb } from '../../lib/db';
import { useAccess } from '../../nav/AccessContext';
import { Button } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { ConfirmDialog, FormDialog } from '../../ui/Dialogs';
import { Field } from '../../ui/Field';
import { Alert, StateView } from '../../ui/Feedback';
import { OptionalSelect } from '../../ui/OptionalSelect';
import { ListScreen } from '../../list/ListScreen';
import { isPlainObject, useListMemory, useRememberedListState } from '../../list/listMemory';
import type { ListConfig, ListState } from '../../list/types';
import { Select } from '../../ui/Overlays';
import { useToast } from '../../ui/toastContext';
import { useLeadCatalogs } from '../lead/useCatalogs';
import {
  LEVEL_OPTIONS,
  STATUS_NAME,
  FRAME_GROUP_FIELDS,
  buildFrameFilters,
  frameGroupFilter,
  frameCodePreview,
  nextVersion,
  yearLabel,
  yearOptions,
  type FrameFilters,
  type FrameRow,
} from './frameLogic';
import {
  FRAME_PAGE_SIZE,
  createFrame,
  createVersion,
  setFrameActive,
  useFrameGroupCounts,
  useFrames,
  useRefreshFrames,
} from './useFrameData';
import { FromLink } from '../../layout/FromLink';
import { PageFrame } from '../../ui/PageHeader';
import { useDebounced } from '../../lib/useDebounced';
import { buildLeadGroupTree } from '../lead/leadGroups';
import { useLeafRows } from '../lead/useLeadData';

// Khuôn danh sách chung (Soi UX Đào tạo dòng 85, UX-F01, UX-J01): Filters thay 5 ô thả; ô tìm và Group By ở máy chủ (mig 1005).
const EMPTY_STATE: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: '',
  datePreset: '',
};

export function CurriculumFramePage() {
  const access = useAccess();
  const toast = useToast();
  const supabase = useDb();
  const refresh = useRefreshFrames();
  const catalogs = useLeadCatalogs();
  const thisYear = new Date().getFullYear();
  const [state, setState] = useRememberedListState(EMPTY_STATE);
  const [paging, setPaging] = useListMemory('paging', { key: '', page: 0 }, isPlainObject);
  const [creating, setCreating] = useState(false);
  const [stopping, setStopping] = useState<FrameRow | null>(null);
  const [stopBusy, setStopBusy] = useState(false);
  const [stopError, setStopError] = useState<string | null>(null);
  const canView = access.can('CONFIG_TRAINING', 'XEM');
  const canCreate = access.can('CONFIG_TRAINING', 'TAO');
  const canStop = access.can('CONFIG_TRAINING', 'HUY');
  const debounced = useDebounced(state.search);
  const filters = useMemo(
    () => buildFrameFilters({ ...state, search: debounced }),
    [state, debounced],
  );
  const pagingKey = JSON.stringify(filters);
  const page = paging.key === pagingKey ? paging.page : 0;
  const setPage = (next: number) => setPaging({ key: pagingKey, page: next });
  // Group By ở máy chủ (mig 1005): số đếm từ curriculum_frame_group_counts, dòng tải khi mở nhóm lá (list_curriculum_frames).
  const groupFields = state.group.filter((k) =>
    (FRAME_GROUP_FIELDS as readonly string[]).includes(k),
  );
  const grouped = groupFields.length > 0;
  const [tick, setTick] = useState(0);
  const frames = useFrames(filters, page, canView && !grouped);
  const counts = useFrameGroupCounts(filters, groupFields, canView);
  const leaves = useLeafRows<FrameRow>(
    filters,
    null,
    FRAME_PAGE_SIZE,
    `${pagingKey}|${tick}`,
    (message) => toast({ tone: 'danger', title: message }),
    'list_curriculum_frames',
  );
  const grouping = useMemo(
    () =>
      grouped && counts.data
        ? buildLeadGroupTree<FrameRow>(
            counts.data,
            groupFields,
            leaves.leaves,
            (key, spec) => leaves.more(key, spec.filters),
            frameGroupFilter,
          )
        : null,
    // groupFields suy ra từ state.group; leaves.more đổi theo bộ lọc.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [grouped, counts.data, state.group, leaves.leaves, leaves.more],
  );
  const query = grouped ? counts : frames;
  // QT-L4 (soi UX 22/12): chưa có khung Đang dùng (theo Môn, Khối, Cấp độ, Năm đang lọc) thì cảnh báo, vì tạo lớp mới không có khung để chọn.
  const activeFilters: FrameFilters = { ...filters, status: ['DANG_DUNG'] };
  delete activeFilters.search;
  const active = useFrames(activeFilters, 0, canView);
  const noActive = active.isSuccess && active.data.total === 0;
  const scopeText = [
    filters.subject ? catalogs.name('SUBJECT', filters.subject) : null,
    filters.grade ? catalogs.name('GRADE', filters.grade) : null,
  ]
    .filter(Boolean)
    .join(' ');

  async function confirmStop() {
    if (!stopping) return;
    setStopBusy(true);
    setStopError(null);
    try {
      await setFrameActive(supabase, stopping.id, false);
      await refresh();
      // Đang nhóm: nạp lại dòng của các nhóm đã mở (Code F 02:50 23/12: Ngừng xong dòng lá vẫn hiện Đang dùng).
      setTick((t) => t + 1);
      toast({ title: `Đã ngừng khung ${stopping.code}.` });
      setStopping(null);
    } catch (e) {
      setStopError(errorOf(e).message);
    } finally {
      setStopBusy(false);
    }
  }

  const config: ListConfig<FrameRow> = {
    screenCode: 'CH-05',
    title: 'Khung chương trình',
    searchPlaceholder: 'Tìm mã khung, môn, khối…',
    columns: [
      {
        key: 'code',
        label: 'Mã khung',
        locked: true,
        primary: true,
        render: (f) => (
          <FromLink
            className="tabular font-semibold text-link underline"
            to={`/crm/cau-hinh/khung-chuong-trinh/${f.id}`}
          >
            {f.code}
          </FromLink>
        ),
      },
      { key: 'subject', label: 'Môn', render: (f) => f.subject_name },
      { key: 'grade', label: 'Khối', render: (f) => f.grade_name },
      { key: 'level', label: 'Cấp độ', render: (f) => f.level_name },
      { key: 'year', label: 'Năm học', render: (f) => yearLabel(f.year_code) },
      {
        key: 'status',
        label: 'Trạng thái',
        render: (f) => (
          <Tag tone={f.status_code === 'DANG_DUNG' ? 'success' : 'neutral'}>
            {STATUS_NAME[f.status_code]}
          </Tag>
        ),
      },
      {
        key: 'actions',
        label: 'Thao tác',
        // Soi UX Đào tạo dòng 168: khoá cột Thao tác ở cuối (pinEnd, như Gói bán #1871), không đứng ngay sau Mã khung.
        locked: true,
        pinEnd: true,
        render: (f) =>
          canStop && f.status_code === 'DANG_DUNG' ? (
            <Button variant="text" onClick={() => setStopping(f)}>
              Ngừng
            </Button>
          ) : null,
      },
    ],
    quickGroups: [
      {
        key: 'status',
        label: 'Trạng thái',
        options: (['DANG_DUNG', 'NGUNG'] as const).map((value) => ({
          value,
          label: STATUS_NAME[value],
        })),
      },
    ],
    filterFields: [
      {
        key: 'subject',
        label: 'Môn',
        type: 'select',
        ops: ['eq'],
        options: catalogs.options('SUBJECT'),
      },
      {
        key: 'grade',
        label: 'Khối',
        type: 'select',
        ops: ['eq'],
        options: catalogs.options('GRADE'),
      },
      { key: 'level', label: 'Cấp độ', type: 'select', ops: ['eq'], options: LEVEL_OPTIONS },
      {
        key: 'year',
        label: 'Năm học',
        type: 'select',
        ops: ['eq'],
        options: yearOptions(thisYear),
      },
    ],
    groupFields: [
      { key: 'subject', label: 'Môn', value: (f) => f.subject_code },
      { key: 'grade', label: 'Khối', value: (f) => f.grade_code },
      { key: 'level', label: 'Cấp độ', value: (f) => f.level_code },
      { key: 'year', label: 'Năm học', value: (f) => f.year_code },
      { key: 'status', label: 'Trạng thái', value: (f) => f.status_code },
    ],
    dateFields: [],
    views: ['list'],
  };

  if (!canView) {
    return (
      <div className="min-w-0">
        <StateView
          kind="forbidden"
          title="Bạn không có quyền xem màn này"
          actions={
            <Link className="text-link underline" to="/crm">
              Về Trang chủ
            </Link>
          }
        >
          Khung chương trình dành cho Admin và Trưởng cơ sở (chỉ xem). Liên hệ quản trị viên nếu bạn
          cần quyền.
        </StateView>
      </div>
    );
  }

  const total = grouped ? (counts.data?.total ?? 0) : (frames.data?.total ?? 0);
  const rows = frames.data?.rows ?? [];
  return (
    <PageFrame>
      {noActive && (
        <Alert tone="warning">
          Chưa có khung đang dùng{scopeText ? ` cho ${scopeText}` : ''}. Tạo lớp mới sẽ không có
          khung để chọn.
        </Alert>
      )}
      <ListScreen
        config={config}
        state={state}
        onStateChange={setState}
        view="list"
        onViewChange={() => undefined}
        rows={rows}
        rowKey={(f) => f.id}
        rowLabel={(f) => f.code}
        loading={query.isPending || query.isPlaceholderData}
        error={query.isError ? errorOf(query.error).message : null}
        onRetry={() => void query.refetch()}
        groupTree={grouping?.tree}
        onGroupToggle={(key, open) => {
          const spec = grouping?.specs.get(key);
          if (spec) leaves.toggle(key, spec.filters, open);
        }}
        actions={
          canCreate
            ? [{ label: 'Tạo bản mới', icon: 'plus' as const, onClick: () => setCreating(true) }]
            : []
        }
        onRefresh={() => {
          setTick((t) => t + 1);
          void refresh();
        }}
        pager={
          grouped
            ? undefined
            : {
                from: total === 0 ? 0 : page * FRAME_PAGE_SIZE + 1,
                to: page * FRAME_PAGE_SIZE + rows.length,
                total,
                ...(page > 0 ? { onPrev: () => setPage(page - 1) } : {}),
                ...(page * FRAME_PAGE_SIZE + rows.length < total
                  ? { onNext: () => setPage(page + 1) }
                  : {}),
              }
        }
        sort={null}
        onSortChange={() => undefined}
        emptyMessage={{
          title: 'Chưa có khung chương trình nào',
          hint: canCreate
            ? 'Bấm Tạo bản mới để lập khung đầu tiên (môn, khối, danh sách bài).'
            : 'Khung chương trình do bộ phận Đào tạo lập sẽ hiện ở đây.',
          // UX-I01: trống lần đầu có câu bước tiếp và nút việc kế; lọc không ra thì ListScreen tự hiện «Xoá bộ lọc» (soát trạng thái trống 25/12).
          action: canCreate
            ? { label: 'Tạo bản mới', onClick: () => setCreating(true) }
            : undefined,
        }}
      />
      {/* Soi UX Đào tạo dòng 88: bỏ câu «Sửa khung thì tạo bản mới», sai với luật R-LOP-07 (bài sửa thẳng được, kể cả khi đã có lớp dùng).
          Khung SOI2_CH06_khung_chuong_trinh không có câu chú thích ở cuối danh sách. */}
      {creating && (
        <CreateDialog
          thisYear={thisYear}
          onClose={() => setCreating(false)}
          onCreated={async (code) => {
            setCreating(false);
            await refresh();
            setTick((t) => t + 1);
            toast({ title: `Đã tạo khung ${code}.` });
          }}
        />
      )}
      <ConfirmDialog
        open={stopping !== null}
        onOpenChange={(open) => {
          if (!open) {
            setStopping(null);
            setStopError(null);
          }
        }}
        title={`Ngừng khung ${stopping?.code ?? ''}?`}
        summary={
          stopping
            ? [{ label: 'Môn · Khối', value: `${stopping.subject_name} · ${stopping.grade_name}` }]
            : undefined
        }
        description="Ngừng thì khung không hiện ở chỗ chọn khi tạo lớp mới. Lớp đang dùng khung này giữ nguyên khung. Không xoá khung."
        confirmLabel="Ngừng khung"
        cancelLabel="Giữ lại"
        tone="danger"
        busy={stopBusy}
        error={stopError}
        onConfirm={() => void confirmStop()}
      />
    </PageFrame>
  );
}

/** Hộp thoại Tạo bản mới (CH05_tao_pc): chọn Môn, Khối, Cấp độ, Năm học; có bản cũ thì sao chép toàn bộ bài từ bản chọn, chưa có thì tạo bản đầu. */
function CreateDialog({
  thisYear,
  onClose,
  onCreated,
}: {
  thisYear: number;
  onClose: () => void;
  onCreated: (code: string) => Promise<void>;
}) {
  const supabase = useDb();
  const catalogs = useLeadCatalogs();
  const [subject, setSubject] = useState('');
  const [grade, setGrade] = useState('');
  const [level, setLevel] = useState('');
  const [year, setYear] = useState('');
  const [fromId, setFromId] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const complete = subject !== '' && grade !== '' && level !== '' && year !== '';
  // Các bản đã có của đúng bộ (môn, khối, cấp độ, năm): quyết định tạo bản đầu hay bản kế.
  const existing = useFrames({ subject, grade, level, year }, 0, complete);
  const versions = (existing.data?.rows ?? []).slice().sort((a, b) => b.version - a.version);
  const source = versions.find((v) => v.id === fromId) ?? versions[0];
  const version = nextVersion(versions);
  const ready = complete && existing.data !== undefined;
  const preview = complete ? frameCodePreview(subject, grade, level, year, version) : '';
  return (
    <FormDialog
      open
      onOpenChange={(open) => !open && onClose()}
      title="Tạo bản mới của khung chương trình"
      confirmLabel="Tạo bản mới"
      canSubmit={ready}
      busy={busy}
      error={error}
      onSubmit={() => {
        setBusy(true);
        setError(null);
        const run = source
          ? createVersion(supabase, source.id)
          : createFrame(supabase, { subject, grade, level, year });
        void run
          .then((r) => onCreated(r.code))
          .catch((e: unknown) => setError(errorOf(e).message))
          .finally(() => setBusy(false));
      }}
    >
      <div className="flex flex-col gap-3">
        <Field label="Môn" required>
          {() => (
            <OptionalSelect
              label="Môn"
              placeholder="Chọn môn"
              value={subject}
              onChange={setSubject}
              options={catalogs.options('SUBJECT')}
              requiredEmpty={subject === ''}
            />
          )}
        </Field>
        <Field label="Khối" required>
          {() => (
            <OptionalSelect
              label="Khối"
              placeholder="Chọn khối"
              value={grade}
              onChange={setGrade}
              options={catalogs.options('GRADE')}
              requiredEmpty={grade === ''}
            />
          )}
        </Field>
        <Field label="Cấp độ" required>
          {() => (
            <OptionalSelect
              label="Cấp độ"
              placeholder="Chọn cấp độ"
              value={level}
              onChange={setLevel}
              options={LEVEL_OPTIONS}
              requiredEmpty={level === ''}
            />
          )}
        </Field>
        <Field label="Năm học" required>
          {() => (
            <OptionalSelect
              label="Năm học"
              placeholder="Chọn năm học"
              value={year}
              onChange={setYear}
              options={yearOptions(thisYear)}
              requiredEmpty={year === ''}
            />
          )}
        </Field>
        <Field
          label="Mã khung"
          help="Mã sắp cấp, chỉ xem. Bản đầu không có hậu tố; bản kế thêm -v2, -v3."
        >
          {() => <p className="tabular text-body font-semibold">{preview || '—'}</p>}
        </Field>
        {ready && source && (
          <Field label="Sao chép bài từ bản">
            {(field) => (
              <Select
                id={field.id}
                label="Sao chép bài từ bản"
                value={source.id}
                onChange={setFromId}
                options={versions.map((v) => ({
                  value: v.id,
                  label: `${v.code} (${v.lesson_count} bài)`,
                }))}
              />
            )}
          </Field>
        )}
        {ready && (
          <p className="text-caption text-fg-muted">
            {source
              ? `Sao chép ${source.lesson_count} bài từ bản ${source.code}. `
              : 'Bản đầu của khung này, chưa có bài. '}
            Sau khi tạo, anh chị sửa bài ở màn danh sách bài học. Lớp cũ giữ nguyên tên khung cũ.
          </p>
        )}
      </div>
    </FormDialog>
  );
}
