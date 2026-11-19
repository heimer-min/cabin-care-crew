import { useEffect, useMemo, useRef, useState } from 'react';
import { Link, useNavigate, useParams, useSearchParams } from 'react-router';
import { useAirports, useOps, usePhotoUrl, useStaffDetail } from '../lib/api';
import { actionLabel } from '../lib/audit';
import { useAuth } from '../lib/auth';
import { STATUS_LABEL, STATUS_TONE } from '../lib/crew';
import { errorText } from '../lib/errors';
import { REQUEST_STATUS, requestText } from '../lib/members';
import { airportLabel } from '../lib/shared';
import { newPassword } from '../lib/staff';
import { handleMinutes, isUpcoming, staffStats, topHandled, type StaffFlight, type StaffRequest } from '../lib/staffDetail';
import { dateLabel, durationLabel, localTime, stampKst } from '../lib/time';
import { FIRST_ROW, LAST_ROW, zoneLabel } from '../lib/zones';
import type { FlightStatus } from '../lib/types';
import { Badge, Button, Card, Empty, useConfirm, useToast } from '../components/ui';
import { HBars } from '../components/Charts';
import { EditDialog, ResultDialog } from './Staff';

// UI_SPEC 6.13-1 직원 상세 (v4.9) — 계정 관리(예전 ⋯ 메뉴) + 승무원 성과·비행 기록 / 관리자 최근 변경

const FLIGHT_STATUS: Record<FlightStatus, { label: string; tone: 'blue' | 'green' | 'gray' | 'red' }> = {
  scheduled: { label: '예정', tone: 'blue' },
  active: { label: '운항 중', tone: 'green' },
  closed: { label: '종료', tone: 'gray' },
  cancelled: { label: '결항', tone: 'red' },
};

export function StaffDetailPage() {
  const { id = '' } = useParams();
  const detail = useStaffDetail(id);
  const { session } = useAuth();
  const navigate = useNavigate();
  const ops = useOps();
  const toast = useToast();
  const { confirm, confirmNode } = useConfirm();
  const [params, setParams] = useSearchParams();
  const [editing, setEditing] = useState(false);
  const [result, setResult] = useState<{ title: string; loginId: string; password: string } | null>(null);

  // 승무원 스케줄의 [직원 목록에서 수정] → 바로 수정 창
  useEffect(() => {
    if (params.get('edit') && detail.data) {
      setEditing(true);
      setParams({}, { replace: true });
    }
  }, [params, detail.data, setParams]);

  if (detail.isLoading) return <Card><Empty>불러오는 중…</Empty></Card>;
  if (!detail.data) return <Card><Empty>직원을 찾을 수 없습니다. <Link className="font-bold text-blue hover:underline" to="/staff">직원 목록으로</Link></Empty></Card>;
  const { profile: s } = detail.data;
  const mine = s.user_id === session?.user.id;

  async function resetPassword() {
    if (!(await confirm('비밀번호 초기화', `${s.login_id}의 비밀번호를 새로 만들까요?\n지금 비밀번호로는 더 이상 로그인할 수 없습니다.`, '새로 만들기', true))) return;
    const pw = newPassword();
    try {
      await ops.setStaffPassword.mutateAsync({ userId: s.user_id, password: pw });
      setResult({ title: `${s.login_id} 비밀번호를 새로 만들었습니다.`, loginId: s.login_id, password: pw });
    } catch (e) {
      toast(errorText(e), false);
    }
  }
  async function setLocked(locked: boolean) {
    if (locked && !(await confirm('계정 잠금', `${s.login_id} 계정을 잠글까요?\n로그인할 수 없게 됩니다(이미 로그인한 기기는 최대 1시간 뒤 끊김).`, '잠금', true))) return;
    try {
      await ops.setStaffLocked.mutateAsync({ userId: s.user_id, locked });
      toast(locked ? `${s.login_id} 계정을 잠갔습니다.` : `${s.login_id} 계정 잠금을 풀었습니다.`);
    } catch (e) {
      toast(errorText(e), false);
    }
  }
  async function remove() {
    if (!(await confirm('직원 삭제', `${s.login_id} 계정을 삭제할까요? 되돌릴 수 없습니다.`, '삭제', true))) return;
    try {
      await ops.deleteStaff.mutateAsync(s.user_id);
      toast(`${s.login_id} 계정을 삭제했습니다.`);
      navigate('/staff');
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  return (
    <div className="flex flex-col gap-4">
      <Card className="flex flex-wrap items-center gap-x-8 gap-y-3 px-5 py-4">
        <div className="flex items-center gap-3">
          {s.kind === 'crew' ? <StaffPhoto staff={s} /> : (
            <span className="flex h-12 w-12 items-center justify-center rounded-full bg-navy text-lg font-extrabold text-white">{s.display_name.slice(0, 1)}</span>
          )}
          <div>
            <div className="flex items-center gap-2 text-[22px] leading-tight font-extrabold text-navy">
              {s.display_name}{mine && <Badge tone="blue">나</Badge>}
            </div>
            <div className="num text-sm text-muted">{s.login_id}{s.employee_no && <> · <span className="font-bold text-navy">사번 {s.employee_no}</span></>}</div>
          </div>
        </div>
        <div className="flex flex-wrap items-center gap-1.5">
          {s.kind === 'admin' ? <span className="inline-flex rounded-full bg-navy px-2.5 py-0.5 text-xs font-extrabold text-white">운영 관리자</span> : <Badge tone="blue">승무원</Badge>}
          {s.kind === 'crew' && s.rank === 'purser' && <Badge tone="gold">★ 사무장</Badge>}
          {s.kind === 'crew' && s.status && <Badge tone={STATUS_TONE[s.status]}>{STATUS_LABEL[s.status]}</Badge>}
          {s.locked ? <Badge tone="red">잠김</Badge> : <Badge tone="green">사용 중</Badge>}
        </div>
        {s.kind === 'crew' && <div className="text-sm"><div className="text-xs font-extrabold text-muted">자격 기종</div>{s.qualified_models.length ? s.qualified_models.join(', ') : '모든 기종'}</div>}
        <div className="num text-sm"><div className="text-xs font-extrabold text-muted">최근 로그인</div>{s.last_sign_in_at ? stampKst(s.last_sign_in_at) : '-'}</div>
        <div className="ml-auto flex flex-wrap gap-2">
          <Button onClick={() => setEditing(true)}>정보 수정</Button>
          <Button onClick={resetPassword}>비밀번호 초기화</Button>
          {!mine && (s.locked ? <Button onClick={() => setLocked(false)}>잠금 해제</Button> : <Button variant="danger" onClick={() => setLocked(true)}>계정 잠금</Button>)}
          {!mine && <Button variant="danger" onClick={remove}>삭제</Button>}
        </div>
      </Card>

      {s.kind === 'crew' ? <CrewRecord flights={detail.data.flights} requests={detail.data.requests} /> : <AdminRecord audit={detail.data.audit} />}

      {editing && <EditDialog staff={s} onClose={() => setEditing(false)} />}
      {result && <ResultDialog {...result} onClose={() => setResult(null)} />}
      {confirmNode}
    </div>
  );
}

/** 증명사진 (승무원, v4.11): 사진 또는 이니셜 + 올리기·바꾸기·지우기. 승무원 앱 사원증·팀원 목록에 그대로 쓰임 */
function StaffPhoto({ staff: s }: { staff: { user_id: string; display_name: string; rank: string | null; photo_path: string | null } }) {
  const url = usePhotoUrl(s.photo_path).data;
  const ops = useOps();
  const toast = useToast();
  const input = useRef<HTMLInputElement>(null);
  const busy = ops.setStaffPhoto.isPending;
  async function pick(file: File | null) {
    try {
      await ops.setStaffPhoto.mutateAsync({ userId: s.user_id, file, old: s.photo_path });
      toast(file ? '사진을 올렸습니다. 승무원 앱은 다시 열면 바뀝니다.' : '사진을 지웠습니다.');
    } catch (e) {
      toast(errorText(e), false);
    }
  }
  return (
    <div className="flex flex-col items-center gap-1">
      <div className={`flex h-[72px] w-[60px] items-center justify-center overflow-hidden rounded-xl text-xl font-extrabold ${s.rank === 'purser' ? 'bg-[#F6EEDC] text-[#8A6116] ring-2 ring-gold' : 'bg-[#EAF3FA] text-navy'}`}>
        {url ? <img src={url} alt={`${s.display_name} 사진`} className="h-full w-full object-cover" /> : s.display_name.slice(0, 1)}
      </div>
      <div className="flex gap-1.5 text-[11px] font-bold">
        <button type="button" disabled={busy} onClick={() => input.current?.click()} className="text-blue hover:underline disabled:opacity-40">{busy ? '올리는 중…' : s.photo_path ? '사진 바꾸기' : '사진 올리기'}</button>
        {s.photo_path && <button type="button" disabled={busy} onClick={() => pick(null)} className="text-muted hover:underline">지우기</button>}
      </div>
      <input ref={input} type="file" accept="image/jpeg,image/png,image/webp" className="hidden"
        onChange={(e) => { const f = e.target.files?.[0]; e.target.value = ''; if (f) pick(f); }} />
    </div>
  );
}

function Tile({ label, value, sub, tone }: { label: string; value: string; sub?: string; tone?: 'gold' | 'green' }) {
  return (
    <Card className="px-4 py-3">
      <div className="text-xs font-extrabold text-muted">{label}</div>
      <div className={`num mt-1 text-[22px] font-extrabold ${tone === 'gold' ? 'text-[#8A6116]' : tone === 'green' ? 'text-[#21653F]' : 'text-navy'}`}>{value}</div>
      {sub && <div className="mt-0.5 text-xs text-muted">{sub}</div>}
    </Card>
  );
}

// ---------- 승무원: 성과 + 비행 기록 ----------

function CrewRecord({ flights, requests }: { flights: StaffFlight[]; requests: StaffRequest[] }) {
  const st = useMemo(() => staffStats({ flights, requests }), [flights, requests]);
  const top = useMemo(() => topHandled(requests), [requests]);
  const upcoming = flights.filter((f) => isUpcoming(f)).reverse(); // 가까운 순
  const past = flights.filter((f) => !isUpcoming(f));
  const unassigned = requests.filter((r) => !flights.some((f) => f.flight_uid === r.flight_uid)); // 배치 없이 처리(예전 직접 입력 구성)
  return (
    <>
      <div className="grid grid-cols-2 gap-3 lg:grid-cols-5">
        <Tile label="처리 완료 요청" value={`${st.done}건`} sub={top[0] ? `가장 많이: ${top[0].label}` : undefined} />
        <Tile label="평균 처리 시간" value={st.avgMin == null ? '-' : `${st.avgMin}분`} sub="접수 → 완료" />
        <Tile label="10분 안 처리" value={st.fastPct == null ? '-' : `${st.fastPct}%`} sub="완료 요청 중" tone={st.fastPct != null && st.fastPct >= 80 ? 'green' : undefined} />
        <Tile label="비행" value={`${st.flown}편`} sub={`예정 ${st.upcoming}편 · 이번 달 ${durationLabel(st.monthMinutes)}`} />
        <Tile label="사무장 근무" value={`${st.purser}편`} tone={st.purser ? 'gold' : undefined} />
      </div>

      <div className="grid gap-4 lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
        <Card className="flex flex-col">
          <div className="border-b border-line px-5 py-3 text-sm font-extrabold text-navy">비행 기록 <span className="font-bold text-muted">· 편마다 그때의 담당 구역과 처리한 요청</span></div>
          <div className="flex flex-col gap-2.5 p-4">
            {upcoming.length > 0 && <div className="text-xs font-extrabold tracking-wide text-blue">다가오는 비행 {upcoming.length}</div>}
            {upcoming.map((f) => <FlightRow key={f.flight_uid} f={f} requests={[]} />)}
            {past.length > 0 && <div className="mt-2 text-xs font-extrabold tracking-wide text-muted">지난 비행 {past.length}</div>}
            {past.map((f) => <FlightRow key={f.flight_uid} f={f} requests={requests.filter((r) => r.flight_uid === f.flight_uid)} />)}
            {flights.length === 0 && <Empty>배치된 비행이 없습니다.</Empty>}
            {unassigned.length > 0 && (
              <>
                <div className="mt-2 text-xs font-extrabold tracking-wide text-muted">배치 기록 없이 처리한 요청 {unassigned.length} <span className="font-medium">(운항편 배치 전·직접 입력 구성)</span></div>
                <RequestList requests={unassigned} showFlight />
              </>
            )}
          </div>
        </Card>
        <div className="flex flex-col gap-4">
          <Card className="px-5 py-4">
            <div className="mb-3 text-sm font-extrabold text-navy">많이 처리한 품목</div>
            {top.length ? <HBars data={top} /> : <p className="text-sm text-muted">완료한 요청이 없습니다.</p>}
          </Card>
          <Card className="px-5 py-4">
            <div className="mb-2 text-sm font-extrabold text-navy">처리 시간 분포</div>
            <TimeBuckets requests={requests} />
          </Card>
          <p className="px-1 text-xs leading-relaxed text-muted">처리 시간은 접수부터 마지막 상태 변경(완료)까지입니다. v4.9 전의 요청은 승무원 이름으로 맞춰 셉니다.</p>
        </div>
      </div>
    </>
  );
}

/** 한 편: 날짜·편명·구간·시각·상태 / 역할·담당 구역(객실 막대) / 처리 수 → 펼치면 요청 목록 */
function FlightRow({ f, requests }: { f: StaffFlight; requests: StaffRequest[] }) {
  const tz = useAirports().data ?? {};
  const [open, setOpen] = useState(false);
  const stale = f.status === 'scheduled' && !isUpcoming(f); // 날짜가 지났는데 비행 시작을 안 한 편
  const s = stale ? { label: '운항 기록 없음', tone: 'gray' as const } : FLIGHT_STATUS[f.status];
  const z1 = f.zone_from ?? FIRST_ROW, z2 = f.zone_to ?? LAST_ROW;
  const span = LAST_ROW - FIRST_ROW + 1;
  const share = f.flight_requests ? Math.round((f.done / f.flight_requests) * 100) : 0;
  return (
    <div className={`rounded-xl border ${f.status === 'cancelled' ? 'border-line bg-panel/60' : 'border-line bg-white'}`}>
      <div className="grid grid-cols-1 items-center gap-x-5 gap-y-2 px-4 py-3 md:grid-cols-[minmax(200px,1.3fr)_minmax(180px,1fr)_minmax(120px,0.7fr)]">
        <div>
          <div className="flex flex-wrap items-center gap-1.5">
            <Link to={`/flights/${f.flight_uid}`} className="font-extrabold text-navy hover:underline">{f.flight_no} {dateLabel(f.flight_date)}</Link>
            <Badge tone={s.tone}>{s.label}</Badge>
            {f.is_purser && <Badge tone="gold">★ 사무장</Badge>}
          </div>
          <div className="num mt-0.5 text-[13px] text-muted">
            {f.origin ? `${airportLabel(f.origin)} → ${airportLabel(f.destination)}` : '스케줄 없음'}
            {f.dep_time && f.origin && ` · ${localTime(f.dep_time, tz[f.origin] ?? 'Asia/Seoul')}`}{f.arr_time && f.destination && `–${localTime(f.arr_time, tz[f.destination] ?? 'Asia/Seoul')}`} · {f.tail_no}
          </div>
        </div>
        <div>
          <div className="flex items-baseline justify-between text-xs"><span className="font-extrabold text-muted">담당 구역</span><span className="num font-bold text-navy">{zoneLabel(f.zone_from, f.zone_to)}</span></div>
          {/* 객실 1열~48열 위에 담당 구역 */}
          <div className="relative mt-1 h-2 rounded-full bg-line" title={`${FIRST_ROW}–${LAST_ROW}열 중 ${zoneLabel(f.zone_from, f.zone_to)}`}>
            <div className={`absolute top-0 h-2 rounded-full ${f.is_purser ? 'bg-gold' : 'bg-blue'}`} style={{ left: `${((z1 - FIRST_ROW) / span) * 100}%`, width: `${((z2 - z1 + 1) / span) * 100}%` }} />
          </div>
          <div className="num mt-0.5 flex justify-between text-[10px] text-muted"><span>{FIRST_ROW}열</span><span>{LAST_ROW}열</span></div>
        </div>
        <div className="md:text-right">
          {f.status === 'scheduled' ? <span className="text-xs text-muted">{stale ? '비행 시작 안 함' : '비행 전'}</span> : (
            <>
              <div className="num text-lg leading-tight font-extrabold text-navy">{f.done}<span className="text-sm font-bold text-muted"> / {f.flight_requests}건</span></div>
              <div className="text-xs text-muted">이 편 요청 중 {share}% 처리</div>
              {requests.length > 0 && (
                <button type="button" onClick={() => setOpen((v) => !v)} className="mt-0.5 text-xs font-bold text-blue hover:underline">
                  처리한 요청 {open ? '접기 ▴' : '보기 ▾'}
                </button>
              )}
            </>
          )}
        </div>
      </div>
      {open && <div className="border-t border-line px-4 py-2"><RequestList requests={requests} /></div>}
    </div>
  );
}

function RequestList({ requests, showFlight }: { requests: StaffRequest[]; showFlight?: boolean }) {
  return (
    <table className="w-full text-sm">
      <tbody>
        {requests.map((r) => {
          const m = handleMinutes(r);
          const st = REQUEST_STATUS[r.status];
          return (
            <tr key={r.id} className="border-t border-line/60 first:border-t-0 align-top">
              <td className="num w-[92px] py-1.5 pr-2 text-xs whitespace-nowrap text-muted">{stampKst(r.created_at).slice(6)}</td>
              {showFlight && <td className="py-1.5 pr-2 text-xs whitespace-nowrap"><Link className="font-bold text-navy hover:underline" to={`/flights/${r.flight_uid}`}>{r.flight_uid.replace(/-(\d{4})(\d{2})(\d{2})$/, ' $2/$3')}</Link></td>}
              <td className="num w-[46px] py-1.5 pr-2 font-extrabold text-navy">{r.seat}</td>
              <td className="py-1.5 pr-2">
                <div className="font-bold">{requestText(r)}</div>
                {r.note && <div className="text-xs text-muted">💬 {r.note}</div>}
              </td>
              <td className="py-1.5 pr-2 text-right whitespace-nowrap"><Badge tone={st.tone}>{st.label}</Badge></td>
              <td className={`num w-[64px] py-1.5 text-right text-xs font-bold whitespace-nowrap ${m != null && m > 10 ? 'text-[#A35F00]' : 'text-muted'}`}>{m == null ? '' : m === 0 ? '1분 미만' : `${m}분`}</td>
            </tr>
          );
        })}
      </tbody>
    </table>
  );
}

/** 완료 요청의 처리 시간: 5분 이하 · 6–10분 · 11–20분 · 20분 넘음 */
function TimeBuckets({ requests }: { requests: StaffRequest[] }) {
  const mins = requests.map(handleMinutes).filter((m): m is number => m != null);
  if (!mins.length) return <p className="text-sm text-muted">완료한 요청이 없습니다.</p>;
  const b = [
    { label: '5분 이하', n: mins.filter((m) => m <= 5).length, c: 'bg-[#2E9A5E]' },
    { label: '6–10분', n: mins.filter((m) => m > 5 && m <= 10).length, c: 'bg-chart' },
    { label: '11–20분', n: mins.filter((m) => m > 10 && m <= 20).length, c: 'bg-[#E0A040]' },
    { label: '20분 넘음', n: mins.filter((m) => m > 20).length, c: 'bg-[#C9573A]' },
  ];
  return (
    <div className="flex flex-col gap-2">
      <div className="flex h-3 overflow-hidden rounded-full bg-line" aria-hidden>
        {b.map((x) => x.n > 0 && <div key={x.label} className={x.c} style={{ width: `${(x.n / mins.length) * 100}%` }} />)}
      </div>
      <div className="grid grid-cols-2 gap-1 text-xs">
        {b.map((x) => (
          <span key={x.label}><span className={`mr-1 inline-block h-2 w-2 rounded-full ${x.c}`} />{x.label} <b className="num">{x.n}건</b></span>
        ))}
      </div>
    </div>
  );
}

// ---------- 운영 관리자: 최근 변경 ----------

function AdminRecord({ audit }: { audit: { at: string; action: string; target: string | null }[] }) {
  return (
    <Card>
      <div className="border-b border-line px-5 py-3 text-sm font-extrabold text-navy">최근 변경 <span className="font-bold text-muted">· 이 관리자가 한 일 30건 (전체는 <Link to="/audit" className="text-blue hover:underline">변경 기록</Link>)</span></div>
      {audit.length === 0 ? <Empty>변경 기록이 없습니다.</Empty> : (
        <table className="w-full text-sm">
          <tbody>
            {audit.map((a, i) => (
              <tr key={i} className="border-t border-line first:border-t-0">
                <td className="num w-[150px] px-5 py-2 text-muted">{stampKst(a.at)}</td>
                <td className="px-2 py-2 font-bold">{actionLabel({ action: a.action, detail: null })}</td>
                <td className="num px-2 py-2 text-muted">{a.target ?? ''}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </Card>
  );
}
