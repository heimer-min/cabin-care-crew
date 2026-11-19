import { useEffect, useMemo, useState } from 'react';
import { useSearchParams } from 'react-router';
import { useAircraft, useOps, useStaff } from '../lib/api';
import { useAuth } from '../lib/auth';
import { STATUS_LABEL, STATUS_TONE } from '../lib/crew';
import { errorText } from '../lib/errors';
import { KIND_LABEL, LOGIN_ID_RE, newPassword, nextLoginId, type Staff, type StaffKind } from '../lib/staff';
import { stampKst } from '../lib/time';
import type { CrewStatus } from '../lib/types';
import { Badge, Button, Card, Dialog, Empty, Field, inputClass, MenuButton, MenuItem, useConfirm, useToast } from '../components/ui';

// UI_SPEC 6.13 직원 목록 — 사람·계정(직급·자격·로그인 가능 여부). 비행 일정은 승무원 스케줄에서

export function StaffPage() {
  const staff = useStaff();
  const { session } = useAuth();
  const me = session?.user.id;
  const ops = useOps();
  const toast = useToast();
  const { confirm, confirmNode } = useConfirm();
  const [params, setParams] = useSearchParams();
  const [search, setSearch] = useState('');
  const [kind, setKind] = useState<'all' | StaffKind>('all');
  const [state, setState] = useState<'all' | 'active' | 'off' | 'locked'>('all');
  const [adding, setAdding] = useState(false);
  const [editing, setEditing] = useState<Staff | null>(null);
  const [result, setResult] = useState<{ title: string; loginId: string; password: string } | null>(null);

  // 승무원 스케줄의 [직원 목록에서 수정] → /staff?edit=crew01
  const editId = params.get('edit');
  useEffect(() => {
    if (!editId || !staff.data) return;
    const s = staff.data.find((x) => x.login_id === editId);
    if (s) setEditing(s);
    setParams({}, { replace: true });
  }, [editId, staff.data, setParams]);

  const all = useMemo(
    () => [...(staff.data ?? [])].sort((a, b) => (a.kind === b.kind ? a.login_id.localeCompare(b.login_id, 'en', { numeric: true }) : a.kind === 'admin' ? 1 : -1)),
    [staff.data],
  );
  const rows = useMemo(() => {
    const q = search.trim().toLowerCase();
    return all.filter((s) =>
      (kind === 'all' || s.kind === kind) &&
      (state === 'all' || (state === 'locked' ? s.locked : state === 'active' ? !s.locked && (s.status ?? 'active') === 'active' : !s.locked && s.status != null && s.status !== 'active')) &&
      (!q || s.login_id.includes(q) || s.display_name.toLowerCase().includes(q)));
  }, [all, search, kind, state]);
  const count = (k: StaffKind) => all.filter((s) => s.kind === k).length;

  async function resetPassword(s: Staff) {
    if (!(await confirm('비밀번호 초기화', `${s.login_id}의 비밀번호를 새로 만들까요?\n지금 비밀번호로는 더 이상 로그인할 수 없습니다.`, '새로 만들기', true))) return;
    const pw = newPassword();
    try {
      await ops.setStaffPassword.mutateAsync({ userId: s.user_id, password: pw });
      setResult({ title: `${s.login_id} 비밀번호를 새로 만들었습니다.`, loginId: s.login_id, password: pw });
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  async function setLocked(s: Staff, locked: boolean) {
    if (locked && !(await confirm('계정 잠금', `${s.login_id} 계정을 잠글까요?\n로그인할 수 없게 됩니다(이미 로그인한 기기는 최대 1시간 뒤 끊김).`, '잠금', true))) return;
    try {
      await ops.setStaffLocked.mutateAsync({ userId: s.user_id, locked });
      toast(locked ? `${s.login_id} 계정을 잠갔습니다.` : `${s.login_id} 계정 잠금을 풀었습니다.`);
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  async function remove(s: Staff) {
    if (!(await confirm('직원 삭제', `${s.login_id} 계정을 삭제할까요? 되돌릴 수 없습니다.`, '삭제', true))) return;
    try {
      await ops.deleteStaff.mutateAsync(s.user_id);
      toast(`${s.login_id} 계정을 삭제했습니다.`);
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  return (
    <div className="flex flex-col gap-4">
      <div className="flex flex-wrap items-center gap-2">
        <input className={`${inputClass} w-48`} value={search} onChange={(e) => setSearch(e.target.value)} placeholder="이름·아이디 검색" aria-label="검색" />
        <select className={inputClass} value={kind} onChange={(e) => setKind(e.target.value as typeof kind)} aria-label="역할">
          <option value="all">역할 전체</option><option value="crew">승무원</option><option value="admin">운영 관리자</option>
        </select>
        <select className={inputClass} value={state} onChange={(e) => setState(e.target.value as typeof state)} aria-label="상태">
          <option value="all">상태 전체</option><option value="active">근무</option><option value="off">휴가·병가</option><option value="locked">잠김</option>
        </select>
        <span className="ml-2 text-xs font-bold text-muted">승무원 {count('crew')} · 운영 관리자 {count('admin')} · 잠김 {all.filter((s) => s.locked).length}</span>
        <Button variant="primary" className="ml-auto" onClick={() => setAdding(true)}>＋ 직원 추가</Button>
      </div>

      <Card className="overflow-x-auto">
        <table className="w-full min-w-[1000px] text-sm [&_td]:whitespace-nowrap [&_th]:whitespace-nowrap">
          <thead>
            <tr className="bg-panel text-left text-xs font-extrabold text-muted">
              {['아이디', '이름', '역할', '직급', '근무 상태', '자격 기종', '계정', '최근 로그인', ''].map((h) => <th key={h} className="px-4 py-2.5">{h}</th>)}
            </tr>
          </thead>
          <tbody>
            {rows.map((s) => {
              const mine = s.user_id === me;
              return (
                <tr key={s.user_id} onClick={() => setEditing(s)} className={`h-11 cursor-pointer border-t border-line hover:bg-panel ${s.locked ? 'text-muted opacity-60' : ''}`}>
                  <td className="num px-4 text-muted">{s.login_id}</td>
                  <td className="px-4 font-extrabold text-navy">{s.display_name}{mine && <> <Badge tone="blue">나</Badge></>}</td>
                  <td className="px-4">{s.kind === 'admin' ? <span className="inline-flex rounded-full bg-navy px-2.5 py-0.5 text-xs font-extrabold text-white">운영 관리자</span> : <Badge tone="blue">승무원</Badge>}</td>
                  <td className="px-4">{s.kind === 'crew' ? (s.rank === 'purser' ? <Badge tone="gold">사무장</Badge> : '승무원') : <span className="text-muted">-</span>}</td>
                  <td className="px-4">{s.kind === 'crew' && s.status ? <Badge tone={STATUS_TONE[s.status]}>{STATUS_LABEL[s.status]}</Badge> : <span className="text-muted">-</span>}</td>
                  <td className="px-4">{s.kind === 'crew' ? (s.qualified_models.length ? s.qualified_models.join(', ') : <span className="text-muted">모든 기종</span>) : <span className="text-muted">-</span>}</td>
                  <td className="px-4">{s.locked ? <Badge tone="red">잠김</Badge> : <Badge tone="green">사용 중</Badge>}</td>
                  <td className="num px-4">{s.last_sign_in_at ? stampKst(s.last_sign_in_at).slice(0, -3) : <span className="text-muted">-</span>}</td>
                  <td className="px-4 text-right">
                    <MenuButton width={150}>
                      {(close) => (
                        <>
                          <MenuItem close={close} onClick={() => setEditing(s)}>정보 수정</MenuItem>
                          <MenuItem close={close} onClick={() => resetPassword(s)}>비밀번호 초기화</MenuItem>
                          {!mine && (s.locked
                            ? <MenuItem close={close} onClick={() => setLocked(s, false)}>잠금 해제</MenuItem>
                            : <MenuItem close={close} danger onClick={() => setLocked(s, true)}>계정 잠금</MenuItem>)}
                          {!mine && <MenuItem close={close} danger onClick={() => remove(s)}>삭제</MenuItem>}
                        </>
                      )}
                    </MenuButton>
                  </td>
                </tr>
              );
            })}
          </tbody>
        </table>
        {staff.isLoading && <Empty>불러오는 중…</Empty>}
        {staff.error && <Empty>직원 목록을 불러오지 못했습니다. ({errorText(staff.error)})</Empty>}
        {!staff.isLoading && !staff.error && rows.length === 0 && <Empty>조건에 맞는 직원이 없습니다.</Empty>}
      </Card>
      <p className="-mt-2 text-xs text-muted">비행 일정과 편성은 승무원 스케줄에서 봅니다. 잠긴 계정은 로그인할 수 없고, 비행 기록이 없는 계정만 삭제할 수 있습니다.</p>

      {adding && <AddDialog taken={all.map((s) => s.login_id)} onClose={() => setAdding(false)} onDone={(r) => { setAdding(false); setResult(r); }} />}
      {editing && <EditDialog staff={editing} onClose={() => setEditing(null)} />}
      {result && <ResultDialog {...result} onClose={() => setResult(null)} />}
      {confirmNode}
    </div>
  );
}

function ModelToggles({ value, onChange }: { value: string[]; onChange: (v: string[]) => void }) {
  const models = [...new Set((useAircraft().data ?? []).map((a) => a.model).filter((m): m is string => !!m))].sort();
  return (
    <div className="flex flex-wrap gap-2">
      {models.map((m) => {
        const on = value.includes(m);
        return <button key={m} type="button" onClick={() => onChange(on ? value.filter((x) => x !== m) : [...value, m].sort())}
          className={`rounded-full border px-3 py-1 text-sm font-bold ${on ? 'border-blue bg-[#EAF3FA] text-navy' : 'border-line text-muted'}`}>{on ? '✓ ' : ''}{m}</button>;
      })}
      {models.length === 0 && <span className="text-sm text-muted">기체 화면에서 기종을 먼저 입력하세요.</span>}
    </div>
  );
}

function AddDialog({ taken, onClose, onDone }: { taken: string[]; onClose: () => void; onDone: (r: { title: string; loginId: string; password: string }) => void }) {
  const [v, setV] = useState(() => ({ kind: 'crew' as StaffKind, loginId: nextLoginId('crew', taken), name: '', rank: 'crew' as 'purser' | 'crew', models: [] as string[], password: newPassword() }));
  const ops = useOps();
  const toast = useToast();
  const set = (p: Partial<typeof v>) => setV((x) => ({ ...x, ...p }));
  const idBad = !LOGIN_ID_RE.test(v.loginId);
  const idTaken = taken.includes(v.loginId);
  const ok = !idBad && !idTaken && v.name.trim().length >= 1 && v.name.trim().length <= 30 && v.password.length >= 8;

  async function save() {
    try {
      await ops.createStaff.mutateAsync({ ...v, name: v.name.trim() });
      toast(`${v.loginId} 계정을 만들었습니다.`);
      onDone({ title: `${v.loginId} 계정을 만들었습니다.`, loginId: v.loginId, password: v.password });
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  return (
    <Dialog open title="직원 추가" onClose={onClose} width={520}
      footer={<><Button onClick={onClose}>취소</Button><Button variant="primary" disabled={!ok || ops.createStaff.isPending} onClick={save}>{ops.createStaff.isPending ? '만드는 중…' : '만들기'}</Button></>}>
      <div className="flex flex-col gap-3">
        <Field label="역할">
          <div className="inline-flex w-fit overflow-hidden rounded-[10px] border border-line">
            {(['crew', 'admin'] as const).map((k) => (
              <button key={k} type="button" aria-pressed={v.kind === k} onClick={() => set({ kind: k, loginId: nextLoginId(k, taken) })}
                className={`h-9 px-4 text-sm font-bold ${v.kind === k ? 'bg-navy text-white' : 'text-navy hover:bg-panel'}`}>{KIND_LABEL[k]}</button>
            ))}
          </div>
        </Field>
        <div className="grid grid-cols-2 gap-3">
          <Field label="아이디" hint={idTaken ? undefined : '영문 소문자·숫자·-·_ 2~20자'}>
            <input className={inputClass} value={v.loginId} maxLength={20} onChange={(e) => set({ loginId: e.target.value.toLowerCase().replace(/[^a-z0-9_-]/g, '') })} />
            {idTaken && <span className="text-xs font-bold text-danger">이미 있는 아이디입니다.</span>}
          </Field>
          <Field label="이름"><input className={inputClass} value={v.name} maxLength={30} onChange={(e) => set({ name: e.target.value })} placeholder="홍길동" /></Field>
        </div>
        {v.kind === 'crew' && (
          <>
            <Field label="직급">
              <select className={`${inputClass} w-40`} value={v.rank} onChange={(e) => set({ rank: e.target.value as 'purser' | 'crew' })}>
                <option value="crew">승무원</option><option value="purser">사무장</option>
              </select>
            </Field>
            <Field label="자격 기종 (아무것도 고르지 않으면 모든 기종)"><ModelToggles value={v.models} onChange={(models) => set({ models })} /></Field>
          </>
        )}
        <Field label="처음 비밀번호 (8자 이상)">
          <div className="flex gap-2">
            <input className={`${inputClass} num flex-1`} value={v.password} onChange={(e) => set({ password: e.target.value })} />
            <Button onClick={() => set({ password: newPassword() })}>다시 만들기</Button>
          </div>
        </Field>
        <p className="text-xs text-muted">만든 뒤 한 번만 비밀번호를 보여 줍니다. 로그인은 {v.kind === 'crew' ? '승무원 앱' : '이 운영 페이지'}에서 아이디로 합니다.</p>
      </div>
    </Dialog>
  );
}

function EditDialog({ staff: s, onClose }: { staff: Staff; onClose: () => void }) {
  const [v, setV] = useState({ name: s.display_name, rank: s.rank ?? 'crew', status: (s.status ?? 'active') as CrewStatus, models: s.qualified_models });
  const ops = useOps();
  const toast = useToast();
  const ok = v.name.trim().length >= 1 && v.name.trim().length <= 30;

  async function save() {
    try {
      await ops.updateStaff.mutateAsync(s.kind === 'crew'
        ? { userId: s.user_id, name: v.name.trim(), rank: v.rank, status: v.status, models: v.models }
        : { userId: s.user_id, name: v.name.trim() });
      toast('저장했습니다.');
      onClose();
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  return (
    <Dialog open title={`${s.display_name} (${s.login_id})`} onClose={onClose} width={520}
      footer={<><Button onClick={onClose}>취소</Button><Button variant="primary" disabled={!ok || ops.updateStaff.isPending} onClick={save}>저장</Button></>}>
      <div className="flex flex-col gap-3">
        <div className="flex flex-wrap gap-2 text-xs">
          <Badge tone="blue">{KIND_LABEL[s.kind]}</Badge>
          {s.locked ? <Badge tone="red">잠김</Badge> : <Badge tone="green">사용 중</Badge>}
          <span className="text-muted">만든 날 {stampKst(s.created_at).slice(0, 5)} · 최근 로그인 {s.last_sign_in_at ? stampKst(s.last_sign_in_at).slice(0, -3) : '없음'}</span>
        </div>
        <Field label={s.kind === 'crew' ? '이름 (요청 담당자로 표시)' : '이름'}><input className={inputClass} value={v.name} maxLength={30} onChange={(e) => setV({ ...v, name: e.target.value })} /></Field>
        {s.kind === 'crew' && (
          <>
            <div className="grid grid-cols-2 gap-3">
              <Field label="직급">
                <select className={inputClass} value={v.rank} onChange={(e) => setV({ ...v, rank: e.target.value as 'purser' | 'crew' })}>
                  <option value="purser">사무장</option><option value="crew">승무원</option>
                </select>
              </Field>
              <Field label="근무 상태">
                <select className={inputClass} value={v.status} onChange={(e) => setV({ ...v, status: e.target.value as CrewStatus })}>
                  {(Object.keys(STATUS_LABEL) as CrewStatus[]).map((x) => <option key={x} value={x}>{STATUS_LABEL[x]}</option>)}
                </select>
              </Field>
            </div>
            <Field label="자격 기종 (아무것도 고르지 않으면 모든 기종)"><ModelToggles value={v.models} onChange={(models) => setV({ ...v, models })} /></Field>
            {v.status !== 'active' && <p className="text-xs text-muted">휴가·병가로 바꿔도 이미 한 편성은 남고, 승무원 스케줄의 경고에 뜹니다.</p>}
          </>
        )}
        <p className="text-xs text-muted">아이디와 역할은 바꿀 수 없습니다(바꾸려면 새로 만드세요).</p>
      </div>
    </Dialog>
  );
}

function ResultDialog({ title, loginId, password, onClose }: { title: string; loginId: string; password: string; onClose: () => void }) {
  const toast = useToast();
  const copy = async () => {
    try {
      await navigator.clipboard.writeText(`아이디 ${loginId} / 비밀번호 ${password}`);
      toast('복사했습니다.');
    } catch {
      toast('복사하지 못했습니다. 직접 적어 두세요.', false);
    }
  };
  return (
    <Dialog open title={title} onClose={onClose} width={440} footer={<Button variant="primary" onClick={onClose}>확인</Button>}>
      <div className="flex flex-col gap-3">
        <div className="grid grid-cols-[80px_1fr] gap-y-2 rounded-xl bg-panel px-4 py-3 text-sm">
          <span className="font-bold text-muted">아이디</span><span className="num font-extrabold text-navy">{loginId}</span>
          <span className="font-bold text-muted">비밀번호</span><span className="num font-extrabold text-navy select-all">{password}</span>
        </div>
        <Button onClick={copy} className="w-fit">복사</Button>
        <p className="text-xs text-[#A35F00]">이 비밀번호는 다시 볼 수 없습니다. 직원에게 전달하고, 잃어버리면 비밀번호 초기화를 쓰세요.</p>
      </div>
    </Dialog>
  );
}
