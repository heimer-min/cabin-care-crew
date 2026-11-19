import { useMemo, useState } from 'react';
import { Link, useNavigate, useParams } from 'react-router';
import { useAirports, useMemberDetail, useMembers, useOps } from '../lib/api';
import { errorText } from '../lib/errors';
import { bookingState, EMAIL_RE, memberPassword, REQUEST_STATUS, requestText, type Member, type MemberBooking, type MemberRequest } from '../lib/members';
import { airportLabel } from '../lib/shared';
import { dateLabel, delayMinutes, durationLabel, flightLabel, localTime, stampKst, won } from '../lib/time';
import { Badge, Button, Card, Dialog, Empty, Field, inputClass, useConfirm, useToast } from '../components/ui';

// UI_SPEC 6.14 회원 목록·회원 상세 (v4.8) — 고객 앱으로 가입한 승객 계정. 시연·테스트용 관리

export function MembersPage() {
  const members = useMembers();
  const navigate = useNavigate();
  const [search, setSearch] = useState('');
  const [filter, setFilter] = useState<'all' | 'upcoming' | 'none'>('all');
  const [adding, setAdding] = useState(false);
  const [result, setResult] = useState<{ email: string; password: string; title: string } | null>(null);

  const all = members.data ?? [];
  const rows = useMemo(() => {
    const q = search.trim().toLowerCase();
    return all.filter((m) =>
      (filter === 'all' || (filter === 'upcoming' ? m.upcoming > 0 : m.bookings === 0)) &&
      (!q || m.email.toLowerCase().includes(q) || m.name.toLowerCase().includes(q)));
  }, [all, search, filter]);

  return (
    <div className="flex flex-col gap-3">
      <div className="flex flex-wrap items-end gap-3">
        <input className={`${inputClass} w-56`} value={search} onChange={(e) => setSearch(e.target.value)} placeholder="이름·이메일 검색" aria-label="검색" />
        <select className={inputClass} value={filter} onChange={(e) => setFilter(e.target.value as typeof filter)} aria-label="예약">
          <option value="all">전체</option>
          <option value="upcoming">예정 티켓 있음</option>
          <option value="none">예약 없음</option>
        </select>
        <div className="ml-auto"><Button variant="primary" onClick={() => setAdding(true)}>＋ 회원 추가</Button></div>
      </div>
      <p className="text-xs text-muted">
        회원 {all.length}명 · 예정 티켓이 있는 회원 {all.filter((m) => m.upcoming > 0).length}명. 비밀번호는 암호화되어 저장되므로 볼 수 없습니다 — 잊었으면 회원 상세에서 <b>비밀번호 초기화</b>.
      </p>
      <Card className="overflow-x-auto">
        {members.isLoading ? <Empty>불러오는 중…</Empty> : rows.length === 0 ? <Empty>회원이 없습니다.</Empty> : (
          <table className="w-full min-w-[900px] text-sm [&_td]:whitespace-nowrap">
            <thead>
              <tr className="bg-panel text-left text-xs font-extrabold text-muted">
                {['이름', '이메일(로그인 아이디)', '가입', '최근 로그인', '예약', '기내 요청', '최근 예약', ''].map((h, i) => <th key={i} className="px-4 py-2.5">{h}</th>)}
              </tr>
            </thead>
            <tbody>
              {rows.map((m) => (
                <tr key={m.user_id} onClick={() => navigate(`/members/${m.user_id}`)} className="h-11 cursor-pointer border-t border-line hover:bg-panel">
                  <td className="px-4 font-extrabold text-navy">{m.name || <span className="font-normal text-muted">이름 없음</span>}</td>
                  <td className="px-4">{m.email}</td>
                  <td className="num px-4 text-muted">{stampKst(m.created_at).split(' ')[0]}</td>
                  <td className="num px-4 text-muted">{m.last_sign_in_at ? stampKst(m.last_sign_in_at) : '-'}</td>
                  <td className="px-4">
                    <span className="inline-flex items-center gap-1.5">
                      <span className="num font-bold">{m.bookings}건</span>
                      {m.upcoming > 0 && <Badge tone="blue">예정 {m.upcoming}</Badge>}
                      {m.cancelled > 0 && <Badge tone="gray">취소 {m.cancelled}</Badge>}
                    </span>
                  </td>
                  <td className="num px-4">{m.requests}건</td>
                  <td className="num px-4 text-muted">{m.last_booking_at ? stampKst(m.last_booking_at) : '-'}</td>
                  <td className="px-4 text-right text-lg text-muted">›</td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </Card>
      {adding && <AddMemberDialog members={all} onClose={() => setAdding(false)} onDone={(r) => { setAdding(false); setResult(r); }} />}
      {result && <PasswordResult {...result} onClose={() => setResult(null)} />}
    </div>
  );
}

function AddMemberDialog({ members, onClose, onDone }: { members: Member[]; onClose: () => void; onDone: (r: { email: string; password: string; title: string }) => void }) {
  const [v, setV] = useState({ name: '', email: '', password: memberPassword() });
  const ops = useOps();
  const toast = useToast();
  const emailOk = EMAIL_RE.test(v.email.trim());
  const taken = emailOk && members.some((m) => m.email.toLowerCase() === v.email.trim().toLowerCase());
  const ok = v.name.trim().length > 0 && emailOk && !taken && v.password.length >= 6;
  async function save() {
    try {
      await ops.createMember.mutateAsync(v);
      onDone({ email: v.email.trim(), password: v.password, title: `${v.name.trim()} 회원을 만들었습니다.` });
    } catch (e) {
      toast(errorText(e), false);
    }
  }
  return (
    <Dialog open title="회원 추가" onClose={onClose}
      footer={<><Button onClick={onClose}>취소</Button><Button variant="primary" disabled={!ok || ops.createMember.isPending} onClick={save}>만들기</Button></>}>
      <div className="grid gap-3">
        <Field label="이름 (탑승객 이름 기본값)"><input className={inputClass} value={v.name} maxLength={40} onChange={(e) => setV({ ...v, name: e.target.value })} placeholder="홍길동" /></Field>
        <Field label="이메일 (고객 앱 로그인 아이디)" hint={taken ? '이미 가입된 이메일입니다.' : v.email && !emailOk ? '이메일 형식을 확인해 주세요.' : undefined}>
          <input className={`${inputClass} ${taken ? 'border-danger' : ''}`} value={v.email} maxLength={80} onChange={(e) => setV({ ...v, email: e.target.value })} placeholder="guest@example.com" />
        </Field>
        <Field label="처음 비밀번호 (6자 이상)">
          <div className="flex gap-2">
            <input className={`${inputClass} num flex-1`} value={v.password} onChange={(e) => setV({ ...v, password: e.target.value })} />
            <Button type="button" onClick={() => setV({ ...v, password: memberPassword() })}>다시 만들기</Button>
          </div>
        </Field>
        <p className="text-xs text-muted">고객 앱의 회원가입과 같은 계정이 만들어집니다. 만든 뒤 비밀번호를 한 번만 보여 줍니다.</p>
      </div>
    </Dialog>
  );
}

function PasswordResult({ title, email, password, onClose }: { title: string; email: string; password: string; onClose: () => void }) {
  const toast = useToast();
  const copy = async () => {
    try {
      await navigator.clipboard.writeText(`이메일 ${email} / 비밀번호 ${password}`);
      toast('복사했습니다.');
    } catch {
      toast('복사하지 못했습니다. 직접 적어 두세요.', false);
    }
  };
  return (
    <Dialog open title={title} onClose={onClose} width={460} footer={<Button variant="primary" onClick={onClose}>확인</Button>}>
      <div className="flex flex-col gap-3">
        <div className="grid grid-cols-[80px_1fr] gap-y-2 rounded-xl bg-panel px-4 py-3 text-sm">
          <span className="font-bold text-muted">이메일</span><span className="font-extrabold break-all text-navy">{email}</span>
          <span className="font-bold text-muted">비밀번호</span><span className="num font-extrabold text-navy select-all">{password}</span>
        </div>
        <Button onClick={copy} className="w-fit">복사</Button>
        <p className="text-xs text-[#A35F00]">이 비밀번호는 다시 볼 수 없습니다. 고객 앱에서 이 이메일·비밀번호로 로그인합니다.</p>
      </div>
    </Dialog>
  );
}

// ---------- 회원 상세 ----------

export function MemberDetailPage() {
  const { id = '' } = useParams();
  const detail = useMemberDetail(id);
  const navigate = useNavigate();
  const ops = useOps();
  const toast = useToast();
  const { confirm, confirmNode } = useConfirm();
  const [tab, setTab] = useState<'bookings' | 'requests'>('bookings');
  const [result, setResult] = useState<{ email: string; password: string; title: string } | null>(null);

  if (detail.isLoading) return <Card><Empty>불러오는 중…</Empty></Card>;
  if (!detail.data) return <Card><Empty>회원을 찾을 수 없습니다. <Link className="font-bold text-blue hover:underline" to="/members">회원 목록으로</Link></Empty></Card>;
  const { member: m, bookings, requests } = detail.data;
  const states = bookings.map((b) => bookingState(b).label);
  const upcoming = states.filter((s) => s === '예정' || s === '운항 중').length;
  const pending = states.filter((s) => s.startsWith('결항')).length;
  const paid = bookings.filter((b) => b.status === 'confirmed').reduce((n, b) => n + b.price, 0);

  async function resetPassword() {
    if (!(await confirm('비밀번호 초기화', `${m.email}의 비밀번호를 새로 만들까요?\n지금 비밀번호로는 더 이상 로그인할 수 없고, 로그인된 기기도 다시 로그인해야 합니다.`, '새로 만들기', true))) return;
    const pw = memberPassword();
    try {
      await ops.setMemberPassword.mutateAsync({ userId: m.user_id, password: pw });
      setResult({ email: m.email, password: pw, title: '비밀번호를 새로 만들었습니다.' });
    } catch (e) {
      toast(errorText(e), false);
    }
  }
  async function remove() {
    const body = `${m.name || m.email} 회원을 삭제할까요? 되돌릴 수 없습니다.\n예약 ${bookings.length}건도 함께 지워집니다(운항편 예약 수·매출에서 빠짐). 기내 요청 기록 ${requests.length}건은 남습니다.`;
    if (!(await confirm('회원 삭제', body, '삭제', true))) return;
    try {
      await ops.deleteMember.mutateAsync(m.user_id);
      toast('회원을 삭제했습니다.');
      navigate('/members');
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  return (
    <div className="flex flex-col gap-4">
      <Card className="flex flex-wrap items-center gap-x-8 gap-y-3 px-5 py-4">
        <div className="flex items-center gap-3">
          <span className="flex h-11 w-11 items-center justify-center rounded-full bg-[#EAF3FA] text-lg font-extrabold text-navy">{(m.name || m.email).slice(0, 1)}</span>
          <div>
            <div className="text-[22px] leading-tight font-extrabold text-navy">{m.name || '이름 없음'}</div>
            <div className="text-sm text-muted">{m.email}</div>
          </div>
        </div>
        <div className="num text-sm"><div className="text-xs font-extrabold text-muted">가입</div>{stampKst(m.created_at)}</div>
        <div className="num text-sm"><div className="text-xs font-extrabold text-muted">최근 로그인</div>{m.last_sign_in_at ? stampKst(m.last_sign_in_at) : '-'}</div>
        <div className="ml-auto flex gap-2">
          <Button onClick={resetPassword}>비밀번호 초기화</Button>
          <Button variant="danger" onClick={remove}>회원 삭제</Button>
        </div>
      </Card>

      <div className="grid grid-cols-2 gap-3 lg:grid-cols-5">
        <Tile label="전체 예약" value={`${bookings.length}건`} />
        <Tile label="예정 티켓" value={`${upcoming}건`} />
        <Tile label="결항 처리 대기" value={`${pending}건`} warn={pending > 0} />
        <Tile label="결제 금액 (확정)" value={won(paid)} />
        <Tile label="기내 요청" value={`${requests.length}건`} />
      </div>

      <Card>
        <div className="flex gap-1 border-b border-line px-3 pt-2" role="tablist">
          {([['bookings', `예약 내역 ${bookings.length}`], ['requests', `기내 요청 ${requests.length}`]] as const).map(([k, l]) => (
            <button key={k} type="button" role="tab" aria-selected={tab === k} onClick={() => setTab(k)}
              className={`-mb-px border-b-2 px-4 py-2.5 text-sm font-extrabold ${tab === k ? 'border-gold text-navy' : 'border-transparent text-muted hover:text-navy'}`}>{l}</button>
          ))}
        </div>
        {tab === 'bookings'
          ? bookings.length === 0 ? <Empty>예약이 없습니다.</Empty> : <div className="flex flex-col gap-2.5 p-4">{bookings.map((b) => <BookingRow key={b.id} b={b} requests={requests.filter((r) => r.pnr === b.pnr).length} onRequests={() => setTab('requests')} />)}</div>
          : requests.length === 0 ? <Empty>기내 요청이 없습니다.</Empty> : <RequestTable requests={requests} />}
      </Card>
      {result && <PasswordResult {...result} onClose={() => setResult(null)} />}
      {confirmNode}
    </div>
  );
}

function Tile({ label, value, warn }: { label: string; value: string; warn?: boolean }) {
  return (
    <Card className="px-4 py-3">
      <div className="text-xs font-extrabold text-muted">{label}</div>
      <div className={`num mt-1 text-xl font-extrabold ${warn ? 'text-[#A35F00]' : 'text-navy'}`}>{value}</div>
    </Card>
  );
}

/** 예약 한 건: 왼쪽 상태 색 막대 + 편·구간·시각, 오른쪽 좌석·예약번호·금액 */
function BookingRow({ b, requests, onRequests }: { b: MemberBooking; requests: number; onRequests: () => void }) {
  const tz = useAirports().data ?? {};
  const st = bookingState(b);
  const zDep = (b.origin && tz[b.origin]) || 'Asia/Seoul';
  const zArr = (b.destination && tz[b.destination]) || 'Asia/Seoul';
  const late = b.flight_status === 'scheduled' ? delayMinutes(b.dep_time, b.sched_dep_time) : 0;
  const bar = { blue: 'bg-blue', green: 'bg-[#2E9A5E]', gray: 'bg-[#C3CDD7]', red: 'bg-danger', orange: 'bg-[#E08A00]', gold: 'bg-gold' }[st.tone];
  return (
    <div className={`flex overflow-hidden rounded-xl border border-line ${st.tone === 'gray' ? 'bg-panel/50' : 'bg-white'}`}>
      <div className={`w-1.5 shrink-0 ${bar}`} />
      <div className="grid flex-1 grid-cols-2 items-center gap-x-6 gap-y-2 px-4 py-3 xl:grid-cols-[minmax(240px,1.5fr)_minmax(170px,1fr)_170px_160px]">
        <div>
          <div className="flex flex-wrap items-center gap-1.5">
            <Link to={`/flights/${b.flight_uid}`} className="font-extrabold text-navy hover:underline">{b.flight_no} {dateLabel(b.flight_date)}</Link>
            <Badge tone={st.tone}>{st.label}</Badge>
            {late > 0 && <Badge tone="orange">지연 {durationLabel(late)}</Badge>}
            {b.hidden_at && <Badge tone="gray">승객이 목록에서 지움</Badge>}
          </div>
          <div className="mt-0.5 text-sm">{b.origin ? `${airportLabel(b.origin)} → ${airportLabel(b.destination)}` : '스케줄 없음'}</div>
        </div>
        <div className="num text-sm">
          {b.dep_time ? <>
            {late > 0 && b.sched_dep_time && <s className="mr-1 text-muted">{localTime(b.sched_dep_time, zDep)}</s>}
            <b className={late > 0 ? 'text-[#A35F00]' : ''}>{localTime(b.dep_time, zDep)}</b>
            {b.arr_time && <span className="text-muted"> → {localTime(b.arr_time, zArr)}</span>}
          </> : '-'}
          {b.rebooked_from && (
            <div className="text-xs text-muted">
              <Link to={`/flights/${b.rebooked_from}`} className="hover:underline">{flightLabel(b.rebooked_from)}</Link>에서 {b.rebook_kind === 'change' ? '승객이 변경' : '결항으로 변경'}
            </div>
          )}
        </div>
        <div className="grid w-fit grid-cols-[auto_auto] gap-x-3 text-sm">
          <span className="text-xs font-extrabold text-muted">좌석</span><span className="num font-bold">{b.seat}</span>
          <span className="text-xs font-extrabold text-muted">예약번호</span><span className="num font-bold tracking-wider">{b.pnr}</span>
          <span className="text-xs font-extrabold text-muted">금액</span><span className="num">{won(b.price)}</span>
        </div>
        <div className="num text-xs text-muted xl:text-right">
          구매 {stampKst(b.created_at)}
          {b.cancelled_at && <div>취소 {stampKst(b.cancelled_at)}</div>}
          {requests > 0 && <button type="button" onClick={onRequests} className="mt-0.5 font-bold text-blue hover:underline">기내 요청 {requests}건 ›</button>}
        </div>
      </div>
    </div>
  );
}

function RequestTable({ requests }: { requests: MemberRequest[] }) {
  return (
    <div className="overflow-x-auto">
      <table className="w-full min-w-[860px] text-sm">
        <thead>
          <tr className="bg-panel text-left text-xs font-extrabold text-muted">
            {['요청 시각', '운항편', '좌석', '내용', '메모', '상태', '담당'].map((h) => <th key={h} className="px-4 py-2.5">{h}</th>)}
          </tr>
        </thead>
        <tbody>
          {requests.map((r) => {
            const s = REQUEST_STATUS[r.status];
            return (
              <tr key={r.id} className="border-t border-line align-top">
                <td className="num px-4 py-2.5 whitespace-nowrap text-muted">{stampKst(r.created_at)}</td>
                <td className="px-4 py-2.5 whitespace-nowrap"><Link to={`/flights/${r.flight_uid}`} className="font-bold text-navy hover:underline">{flightLabel(r.flight_uid)}</Link></td>
                <td className="num px-4 py-2.5 font-bold">{r.seat}</td>
                <td className="px-4 py-2.5">
                  <div className="font-bold">{requestText(r)}</div>
                  {(r.meal || r.items?.some((l) => l.meal)) && <div className="text-xs text-muted">🍽️ {r.meal ?? r.items?.find((l) => l.meal)?.meal}</div>}
                </td>
                <td className="max-w-[220px] px-4 py-2.5 text-xs text-muted">{r.note ?? '-'}</td>
                <td className="px-4 py-2.5"><Badge tone={s.tone}>{s.label}</Badge></td>
                <td className="px-4 py-2.5 whitespace-nowrap">{r.handled_by ?? '-'}</td>
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}
