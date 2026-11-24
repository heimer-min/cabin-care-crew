import { useEffect, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  AI_SERVERS, API_INFO, AiError, apiLabel, fetchHealth, fetchUsage, kst, level, limitToast, pct, saveLimit, series,
  type AiServerId, type UsageApi,
} from '../lib/aiUsage';
import { DailyColumns } from '../components/Charts';
import { niceMax } from '../lib/dashboard';
import { Badge, Button, Card, Empty, NumberInput, inputClass, useToast } from '../components/ui';

// UI_SPEC 6.15 AI 사용량 (v4.14)

const BAR = { ok: 'bg-chart', warn: 'bg-warn', full: 'bg-danger' };

function Meter({ used, cap }: { used: number; cap: number | null }) {
  return (
    <div className="mt-1 h-1.5 w-full max-w-40 rounded-full bg-panel">
      <div className={`h-1.5 rounded-full ${BAR[level(used, cap)]}`} style={{ width: `${cap ? pct(used, cap) : 0}%` }} />
    </div>
  );
}

function LimitCell({ server, api }: { server: string; api: UsageApi }) {
  const [v, setV] = useState(api.limit ?? 0);
  useEffect(() => setV(api.limit ?? 0), [api.limit]);
  const toast = useToast();
  const qc = useQueryClient();
  const save = useMutation({
    mutationFn: () => saveLimit(server, api.id, v),
    onSuccess: (r) => {
      toast(limitToast(api.id, r.old, r.new));
      void qc.invalidateQueries({ queryKey: ['ai-usage', server] });
    },
    onError: (e) => toast(e instanceof Error ? e.message : '저장하지 못했습니다.', false),
  });
  if (api.limit == null) return <span className="text-muted">—</span>;
  return (
    <div className="flex items-center gap-1.5">
      <NumberInput value={v} onChange={setV} min={0} max={10000} comma className="w-24 text-right" aria-label={`${apiLabel(api.id)} 하루 상한`} />
      <Button onClick={() => save.mutate()} disabled={v === api.limit || save.isPending}>저장</Button>
    </div>
  );
}

function HourColumns({ data }: { data: number[] }) {
  const [hover, setHover] = useState<number | null>(null);
  const top = niceMax(Math.max(1, ...data));
  return (
    <div>
      <div className="relative flex h-44 items-end gap-0.5 border-b border-line pl-8">
        <span className="num absolute top-0 left-0 text-[11px] text-muted">{top}</span>
        <span className="num absolute bottom-0 left-0 text-[11px] text-muted">0</span>
        <div className="pointer-events-none absolute top-1.5 right-0 left-8 border-t border-line" />
        {data.map((n, h) => (
          <button key={h} type="button" aria-label={`${h}시 ${n}회`} onMouseEnter={() => setHover(h)} onMouseLeave={() => setHover(null)}
            onFocus={() => setHover(h)} onBlur={() => setHover(null)} className="relative flex h-full flex-1 items-end justify-center">
            <span className={`w-full max-w-6 rounded-t ${hover === h ? 'bg-navy' : 'bg-chart'}`} style={{ height: `${(n / top) * 100}%`, minHeight: n ? 2 : 0 }} />
            {hover === h && (
              <span className="num absolute bottom-full z-10 mb-1 rounded-lg bg-ink px-2 py-1 text-xs font-bold whitespace-nowrap text-white shadow">{h}시 · {n}회</span>
            )}
          </button>
        ))}
      </div>
      <div className="flex gap-0.5 pl-8">
        {data.map((_, h) => <span key={h} className="num flex-1 text-center text-[10px] text-muted">{h % 3 === 0 ? h : ''}</span>)}
      </div>
    </div>
  );
}

const STATUS = { ok: <Badge tone="green">성공</Badge>, error: <Badge tone="red">실패</Badge>, limit: <Badge tone="orange">상한 초과</Badge> };

function ServerView({ server }: { server: (typeof AI_SERVERS)[number] }) {
  const [chartApi, setChartApi] = useState('all');
  const usage = useQuery({ queryKey: ['ai-usage', server.url], queryFn: () => fetchUsage(server.url), refetchInterval: 30_000, retry: 0 });
  const health = useQuery({ queryKey: ['ai-health', server.url], queryFn: () => fetchHealth(server.url), refetchInterval: 30_000 });
  const h = health.data;
  const err = usage.error instanceof AiError ? usage.error.message : usage.error ? '불러오지 못했습니다.' : null;
  const u = usage.data;
  return (
    <div className="flex flex-col gap-4">
      <div className="flex flex-wrap items-center gap-3 text-sm">
        <span className="flex items-center gap-1.5 font-bold">
          <span className={`inline-block h-2.5 w-2.5 rounded-full ${health.isLoading ? 'bg-line' : h?.ok ? 'bg-[#2E8B57]' : 'bg-danger'}`} />
          {health.isLoading ? '확인 중…' : h?.ok ? `정상 · ${h.model}` : '응답 없음'}
        </span>
        {h?.supabase && <span className="text-xs text-muted">이 서버가 보는 DB: <span className="num">{h.supabase}</span></span>}
        <span className="num text-xs text-muted">{server.url.replace('https://', '')}</span>
        <Button className="ml-auto" onClick={() => { void usage.refetch(); void health.refetch(); }} aria-label="새로고침">↻</Button>
      </div>

      {err && <Card><Empty>{err}</Empty></Card>}
      {usage.isLoading && <Card><Empty>불러오는 중…</Empty></Card>}

      {u && (
        <>
          <Card className="overflow-x-auto">
            <table className="w-full min-w-[900px] text-sm">
              <thead>
                <tr className="bg-panel text-left text-xs font-extrabold text-muted">
                  {['API', '오늘', '이번 달', '하루 상한', '마지막 사용'].map((x) => <th key={x} className="px-4 py-2.5">{x}</th>)}
                </tr>
              </thead>
              <tbody>
                {u.apis.map((a) => {
                  const lv = level(a.today, a.limit);
                  const over = a.free_month != null && a.month > a.free_month;
                  return (
                    <tr key={a.id} className="border-t border-line align-top">
                      <td className="px-4 py-3">
                        <div className="font-bold text-ink">{apiLabel(a.id)}</div>
                        <div className="text-xs text-muted">{API_INFO[a.id]?.desc} · {API_INFO[a.id]?.free}</div>
                      </td>
                      <td className="px-4 py-3">
                        <div className="num">
                          <b>{a.today.toLocaleString('ko-KR')}회</b>
                          {a.limit != null && <span className="text-muted"> / {a.limit.toLocaleString('ko-KR')}회</span>}
                          {a.today_errors > 0 && <span className="ml-1 text-xs text-danger">실패 {a.today_errors}</span>}
                        </div>
                        {a.limit != null && <Meter used={a.today} cap={a.limit} />}
                        {a.limit != null && lv === 'full' && <div className="mt-1 text-xs font-bold text-danger">오늘은 더 부르지 않음{a.today_blocked ? ` (막은 요청 ${a.today_blocked})` : ''}</div>}
                      </td>
                      <td className="px-4 py-3">
                        <div className="num">
                          <b>{a.month.toLocaleString('ko-KR')}회</b>
                          {a.free_month != null && <span className="text-muted"> / 무료 {a.free_month.toLocaleString('ko-KR')}회 · {pct(a.month, a.free_month)}%</span>}
                        </div>
                        {a.free_month != null && <Meter used={a.month} cap={a.free_month} />}
                        {over && <div className="mt-1 text-xs font-bold text-danger">무료 사용량 초과 — 요금 발생</div>}
                      </td>
                      <td className="px-4 py-3"><LimitCell server={server.url} api={a} /></td>
                      <td className="num px-4 py-3 whitespace-nowrap text-muted">{kst(a.last)}</td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </Card>

          <div className="flex items-center gap-2 text-sm">
            <span className="text-xs font-extrabold text-muted">그래프</span>
            <select className={inputClass} value={chartApi} onChange={(e) => setChartApi(e.target.value)} aria-label="그래프 API">
              <option value="all">전체</option>
              {u.apis.map((a) => <option key={a.id} value={a.id}>{apiLabel(a.id)}</option>)}
            </select>
          </div>
          <div className="grid gap-4 lg:grid-cols-2">
            <Card className="p-5">
              <div className="mb-3 text-sm font-extrabold text-ink">오늘 시간대별 <span className="text-xs font-bold text-muted">(한국 시간)</span></div>
              <HourColumns data={series(u.hourly, chartApi, 24)} />
            </Card>
            <Card className="p-5">
              <div className="mb-3 text-sm font-extrabold text-ink">최근 30일</div>
              <DailyColumns data={u.dates.map((date, i) => ({ date, count: series(u.daily, chartApi, 30)[i] }))} fmt={(n) => `${n}회`} />
            </Card>
          </div>

          <div className="grid gap-4 lg:grid-cols-2">
            <Card className="overflow-x-auto">
              <div className="px-4 pt-4 pb-2 text-sm font-extrabold text-ink">최근 호출 <span className="text-xs font-bold text-muted">(50건)</span></div>
              <table className="w-full text-sm">
                <thead>
                  <tr className="bg-panel text-left text-xs font-extrabold text-muted">
                    {['시각', 'API', '결과', '걸린 시간'].map((x) => <th key={x} className="px-4 py-2">{x}</th>)}
                  </tr>
                </thead>
                <tbody>
                  {u.recent.map((r, i) => (
                    <tr key={`${r.ts}-${i}`} className="border-t border-line">
                      <td className="num px-4 py-2 whitespace-nowrap">{kst(r.ts, true)}</td>
                      <td className="px-4 py-2 whitespace-nowrap">{apiLabel(r.api)}</td>
                      <td className="px-4 py-2">{STATUS[r.status]}</td>
                      <td className="num px-4 py-2 text-right whitespace-nowrap">{r.status === 'limit' ? '—' : `${r.ms.toLocaleString('ko-KR')}ms`}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
              {u.recent.length === 0 && <Empty>아직 기록이 없습니다.</Empty>}
            </Card>
            <Card className="overflow-x-auto self-start">
              <div className="px-4 pt-4 pb-2 text-sm font-extrabold text-ink">상한 변경 기록 <span className="text-xs font-bold text-muted">(20건)</span></div>
              <table className="w-full text-sm">
                <thead>
                  <tr className="bg-panel text-left text-xs font-extrabold text-muted">
                    {['시각', '누가', 'API', '이전 → 새 값'].map((x) => <th key={x} className="px-4 py-2">{x}</th>)}
                  </tr>
                </thead>
                <tbody>
                  {u.changes.map((c, i) => (
                    <tr key={`${c.ts}-${i}`} className="border-t border-line">
                      <td className="num px-4 py-2 whitespace-nowrap">{kst(c.ts)}</td>
                      <td className="px-4 py-2 whitespace-nowrap">{c.who.split('@')[0]}</td>
                      <td className="px-4 py-2 whitespace-nowrap">{apiLabel(c.api)}</td>
                      <td className="num px-4 py-2 whitespace-nowrap">{c.old ?? '—'} → <b>{c.new}</b></td>
                    </tr>
                  ))}
                </tbody>
              </table>
              {u.changes.length === 0 && <Empty>바꾼 적이 없습니다(기본값 사용 중).</Empty>}
            </Card>
          </div>
        </>
      )}

      <p className="text-xs leading-relaxed text-muted">
        외부 API를 실제로 부른 것만 셉니다(같은 질문을 1시간 안에 다시 받아 기억해 둔 답을 쓴 것은 빼고). 공식 사용량·요금은 Google Cloud 콘솔과 카카오 디벨로퍼스에서 확인하세요.
        질문 내용·승객 정보는 남기지 않습니다.
      </p>
    </div>
  );
}

export function AiUsagePage() {
  const [tab, setTab] = useState<AiServerId>('demo');
  const server = AI_SERVERS.find((s) => s.id === tab)!;
  return (
    <div className="flex flex-col gap-4">
      <div className="flex gap-1 border-b border-line" role="tablist">
        {AI_SERVERS.map((s) => (
          <button key={s.id} type="button" role="tab" aria-selected={tab === s.id} onClick={() => setTab(s.id)}
            className={`-mb-px border-b-2 px-4 py-2.5 text-sm font-bold ${tab === s.id ? 'border-navy text-navy' : 'border-transparent text-muted hover:text-ink'}`}>
            {s.label}
          </button>
        ))}
      </div>
      <ServerView key={server.id} server={server} />
    </div>
  );
}
