import { describe, expect, it } from 'vitest';
import {
  findLostPatches,
  outOfOrderTouches,
  patchCommentTails,
  patchFnPairs,
  tempFunctionsWithoutDrop,
} from './do-va-mat';

const fn = (name: string, body: string) =>
  `create or replace function app.${name}() returns void language sql as $$ ${body} $$;`;

describe('Dò bản vá động bị mất', () => {
  it('hàm chép lại SAU mig 616 mà thiếu «parent_code is null» thì báo; trước 616 thì không', () => {
    const found = findLostPatches([
      ['20261101000100_a.sql', fn('cu', 'select 1 where student_code is null')],
      ['20261121000616_va.sql', ''],
      [
        '20261223000999_b.sql',
        fn(
          'moi',
          'select 1 where u.student_code is null and u.parent_code is null or student_code is null',
        ),
      ],
    ]);
    expect(found.map((x) => x.fn)).toEqual(['moi']);
  });

  it('bản cuối mất cơ sở thành viên thì báo; đổi tên hàm thì thân đi theo tên mới', () => {
    const found = findLostPatches([
      [
        '20261213000863_a.sql',
        fn('ds', 'select app.in_my_branches(null)') + fn('nap', 'select app.my_branch_ids()'),
      ],
      [
        '20261222000959_b.sql',
        'alter function app.nap() rename to nap_mot;' + fn('nap', 'select app.nap_mot()'),
      ],
      ['20261223000990_c.sql', fn('ds', 'select 1')],
    ]);
    expect(found.map((x) => x.fn)).toEqual(['ds']);
  });

  it('hàm học sinh, lớp chép lại SAU mig 1011 mà mất legacy_ref_safe thì báo', () => {
    const found = findLostPatches([
      ['20261223001011_va.sql', ''],
      [
        '20261223001020_a.sql',
        fn('get_class_record', 'select c.legacy_ref, app.class_projected_end_date(c)'),
      ],
      [
        '20261223001021_b.sql',
        fn('get_student_record', 'select app.legacy_ref_safe(s.legacy_ref)'),
      ],
    ]);
    expect(found.map((x) => x.fn)).toEqual(['get_class_record']);
  });

  it('hàm tiền chép lại SAU mig 999 mà còn current_date thì báo', () => {
    const found = findLostPatches([
      ['20261223000999_va.sql', ''],
      ['20261223001030_a.sql', fn('save_opening_debt_receipt', 'select current_date')],
      ['20261223001031_b.sql', fn('create_opening_debt_receipt', 'select app.vn_today()')],
    ]);
    expect(found.map((x) => x.fn)).toEqual(['save_opening_debt_receipt']);
  });

  it('vụ #1739: mig 1010 gộp SAU 1011 (chạy sau trên staging) làm mất vá 1011 thì báo, dù số nhỏ hơn', () => {
    const main: [string, string][] = [
      ['20261223001011_va.sql', fn('list_classes', 'select app.legacy_ref_safe(c.legacy_ref)')],
    ];
    const added: [string, string][] = [
      ['20261223001010_sap_xep.sql', fn('list_classes', 'select c.legacy_ref')],
    ];
    expect(findLostPatches([...main, ...added]).map((x) => x.fn)).toEqual(['list_classes']);
    expect(outOfOrderTouches(main, added).map((x) => x.fn)).toEqual(['list_classes']);
  });

  it('migration số nhỏ hơn main nhưng đụng hàm khác, hoặc số lớn hơn: không cảnh báo thứ tự', () => {
    const main: [string, string][] = [
      [
        '20261223001011_va.sql',
        "select pg_get_functiondef('app.list_classes(jsonb)'::regprocedure)",
      ],
    ];
    expect(
      outOfOrderTouches(main, [['20261223001010_a.sql', fn('list_students', 'select 1')]]),
    ).toEqual([]);
    expect(
      outOfOrderTouches(main, [['20261223001020_b.sql', fn('list_classes', 'select 1')]]),
    ).toEqual([]);
    expect(
      outOfOrderTouches(main, [['20261223001010_c.sql', fn('list_classes', 'select 1')]]).length,
    ).toBe(1);
  });

  it('Tester 07:12: migration số nhỏ chỉ VÁ TẠI CHỖ (pg_get_functiondef) hàm main đã đổi: không báo thứ tự', () => {
    const main: [string, string][] = [['20261223001011_va.sql', fn('list_classes', 'select 1')]];
    const patch = "select pg_get_functiondef('app.list_classes(jsonb)'::regprocedure)";
    expect(outOfOrderTouches(main, [['20261223001010_va_tai_cho.sql', patch]])).toEqual([]);
  });
});

describe('Hàm tạm pg_temp phải xoá trong cùng file (vụ #1767)', () => {
  const mk =
    'create function pg_temp.patch_fn(p_fn regprocedure, p_pairs text[]) returns void language plpgsql as $f$ begin end $f$;';
  it('tạo mà không xoá thì báo', () => {
    const found = tempFunctionsWithoutDrop([['20261223001021_a.sql', mk]]);
    expect(found.map((x) => x.fn)).toEqual(['pg_temp.patch_fn']);
  });
  it('có drop sau lần tạo cuối (kèm hoặc không drop if exists ở đầu) thì không báo', () => {
    expect(
      tempFunctionsWithoutDrop([
        ['20261223001021_a.sql', `${mk}\ndrop function pg_temp.patch_fn(regprocedure, text[]);`],
        [
          '20261223001025_b.sql',
          `drop function if exists pg_temp.patch_fn(regprocedure, text[]);\n${mk}\ndrop function pg_temp.patch_fn(regprocedure, text[]);`,
        ],
      ]),
    ).toEqual([]);
  });
  it('drop chỉ đứng trước create (không xoá sau khi dùng) thì báo', () => {
    const found = tempFunctionsWithoutDrop([
      [
        '20261223001030_d.sql',
        `drop function if exists pg_temp.patch_fn(regprocedure, text[]);\n${mk}`,
      ],
    ]);
    expect(found.map((x) => x.fn)).toEqual(['pg_temp.patch_fn']);
  });
  it('migration đã chạy trước luật (1016) không xét', () => {
    expect(tempFunctionsWithoutDrop([['20261223001016_c.sql', mk]])).toEqual([]);
  });
});

describe('Chuỗi thay ở patch_fn không kết thúc bằng ghi chú «--» (#1923)', () => {
  const positional = (fresh: string) =>
    `create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$ begin null; end $f$;
select pg_temp.patch_fn('app.get_class_record(uuid)'::regprocedure,
  $o$'end_date', c.end_date,$o$,
  $n$${fresh}$n$);
drop function pg_temp.patch_fn(regprocedure, text, text);`;
  const arrayForm = (old: string, fresh: string) =>
    `select pg_temp.patch_fn(f, array[$o1$${old}$o1$, $n1$${fresh}$n1$, 'cũ', 'mới'])
  from unnest(array['app.list_classes(jsonb,text,integer,integer)'::regprocedure]) f;`;

  it('đọc đúng cặp cũ, mới ở cả hai dạng gọi; bỏ chuỗi tên hàm', () => {
    expect(patchFnPairs(positional("'x', 1, -- Mig 1080"))).toEqual([
      ["'end_date', c.end_date,", "'x', 1, -- Mig 1080"],
    ]);
    expect(patchFnPairs(arrayForm(' v_off boolean;', ' v_off boolean; v_t uuid;'))).toEqual([
      [' v_off boolean;', ' v_off boolean; v_t uuid;', 'cũ', 'mới'],
    ]);
  });
  it('chuỗi mới dòng cuối có «--» thì báo (vụ #1923: «-- Mig 1080» làm mất vá 1013 đứng sau trên cùng dòng)', () => {
    const found = patchCommentTails([
      ['20261224001080_a.sql', positional("'x', 1, -- Mig 1080")],
      ['20261224001090_b.sql', arrayForm(' v_off boolean;', ' v_off boolean; -- Mig 1090')],
    ]);
    expect(found.map((x) => [x.file, x.fn])).toEqual([
      ['20261224001080_a.sql', 'pg_temp.patch_fn (lần gọi 1, cặp 1)'],
      ['20261224001090_b.sql', 'pg_temp.patch_fn (lần gọi 1, cặp 1)'],
    ]);
  });
  it('ghi chú khối kín, ghi chú ở dòng trước, kết thúc bằng xuống dòng, chuỗi cũ có «--»: không báo; trước mig 1080 không xét', () => {
    const found = patchCommentTails([
      ['20261224001080_a.sql', positional("'x', 1, /* Mig 1080 */")],
      ['20261224001081_b.sql', positional("-- Mig 1081: thêm khoá\n  'x', 1,")],
      ['20261224001082_c.sql', positional("'x', 1, -- Mig 1082\n")],
      ['20261224001083_d.sql', arrayForm(' v_off boolean; -- cũ', ' v_off boolean;')],
      ['20261223001027_e.sql', positional("'x', 1, -- Mig 1027")],
    ]);
    expect(found).toEqual([]);
  });
});
