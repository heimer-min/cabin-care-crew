import { useState } from 'react';
import { niceMax } from '../lib/dashboard';
import { dateLabel } from '../lib/time';

// 대시보드 막대그래프 (UI_SPEC 6.11) — 한 색, 막대 폭 최대 24px, 데이터 쪽 끝 4px 둥글게, 축선은 옅은 회색 1px

/** 날짜별 세로 막대 + 마우스를 올리면 값 + 표로 보기 */
export function DailyColumns({ data, fmt = (n) => `${n}건`, axis = (n) => String(n), color = 'bg-chart' }: {
  data: { date: string; count: number }[]; fmt?: (n: number) => string; axis?: (n: number) => string; color?: string;
}) {
  const [hover, setHover] = useState<number | null>(null);
  const [asTable, setAsTable] = useState(false);
  const max = Math.max(1, ...data.map((d) => d.count));
  const top = niceMax(max);
  const every = data.length > 10 ? Math.ceil(data.length / 7) : 1; // 날짜 글자가 겹치지 않게
  return (
    <div>
      <div className="relative flex h-44 items-end gap-0.5 border-b border-line pl-8">
        <span className="num absolute top-0 left-0 text-[11px] text-muted">{axis(top)}</span>
        <span className="num absolute bottom-0 left-0 text-[11px] text-muted">0</span>
        <div className="pointer-events-none absolute top-1.5 right-0 left-8 border-t border-line" />
        {data.map((d, i) => (
          <button key={d.date} type="button" aria-label={`${dateLabel(d.date)} ${fmt(d.count)}`}
            onMouseEnter={() => setHover(i)} onMouseLeave={() => setHover(null)} onFocus={() => setHover(i)} onBlur={() => setHover(null)}
            className="relative flex h-full flex-1 items-end justify-center">
            <span className={`w-full max-w-6 rounded-t ${hover === i ? 'bg-navy' : color}`} style={{ height: `${(d.count / top) * 100}%`, minHeight: d.count ? 2 : 0 }} />
            {hover === i && (
              <span className="num absolute bottom-full z-10 mb-1 rounded-lg bg-ink px-2 py-1 text-xs font-bold whitespace-nowrap text-white shadow">
                {dateLabel(d.date)} · {fmt(d.count)}
              </span>
            )}
          </button>
        ))}
      </div>
      <div className="flex gap-0.5 pl-8">
        {data.map((d, i) => (
          <span key={d.date} className="num flex-1 text-center text-[10px] text-muted">{i % every === 0 ? d.date.slice(5).replace('-', '/') : ''}</span>
        ))}
      </div>
      <button type="button" className="mt-2 text-xs font-bold text-blue hover:underline" onClick={() => setAsTable((v) => !v)}>
        {asTable ? '표 닫기' : '표로 보기'}
      </button>
      {asTable && (
        <table className="mt-1 text-xs">
          <tbody>
            {data.map((d) => (
              <tr key={d.date}><td className="pr-4 text-muted">{dateLabel(d.date)}</td><td className="num text-right font-bold">{fmt(d.count)}</td></tr>
            ))}
          </tbody>
        </table>
      )}
    </div>
  );
}

/** 가로 막대 (품목 순위) — 막대 끝에 숫자 */
export function HBars({ data }: { data: { label: string; value: number }[] }) {
  const max = Math.max(1, ...data.map((d) => d.value));
  return (
    <div className="flex flex-col gap-2">
      {data.map((d) => (
        <div key={d.label} className="grid grid-cols-[6.5rem_1fr] items-center gap-2 text-sm">
          <span className="truncate text-ink" title={d.label}>{d.label}</span>
          <span className="flex items-center gap-2">
            <span className="h-3.5 rounded-r bg-chart" style={{ width: `${(d.value / max) * 85}%`, minWidth: 2 }} />
            <span className="num text-xs font-bold text-ink">{d.value}</span>
          </span>
        </div>
      ))}
    </div>
  );
}
