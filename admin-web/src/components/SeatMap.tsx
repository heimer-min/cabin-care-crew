import cabin from '../shared/cabin.json';

// 예매 현황 좌석 배치도 — 고객 앱과 같은 배치(공용 패키지에서 내보낸 cabin.json). 예약된 좌석은 navy

export function SeatMap({ taken, names }: { taken: Set<string>; names?: Record<string, string> }) {
  return (
    <div className="flex flex-col items-center gap-1 overflow-x-auto py-2">
      <div className="mb-2 text-xs font-extrabold tracking-wider text-muted">▲ 앞쪽 (기수)</div>
      {cabin.sections.map((s) => {
        const rows: number[] = [];
        for (let r = s.firstRow; r <= s.lastRow; r++) if (!s.skipRows.includes(r)) rows.push(r);
        return (
          <div key={s.name} className="flex flex-col items-center gap-1">
            <div className="mt-2 mb-1 text-xs font-bold text-blue">{s.name}</div>
            {rows.map((r) => (
              <div key={r} className="flex items-center gap-3">
                <span className="num w-6 text-right text-[11px] text-muted">{r}</span>
                {s.blocks.map((b, bi) => (
                  <div key={bi} className="flex gap-1">
                    {b.map((c) => {
                      const seat = `${r}${c}`;
                      const sold = taken.has(seat);
                      const who = names?.[seat];
                      return (
                        <span key={c} title={who ? `${seat} · ${who}` : seat} aria-label={`${seat} ${sold ? '예약됨' : '빈 좌석'}`}
                          className={`flex h-6 w-6 items-center justify-center rounded-t-lg rounded-b-sm border text-[9px] font-bold ${sold ? 'border-navy bg-navy text-white' : 'border-line bg-white text-muted'}`}>
                          {c}
                        </span>
                      );
                    })}
                  </div>
                ))}
                <span className="num w-6 text-[11px] text-muted">{r}</span>
              </div>
            ))}
          </div>
        );
      })}
    </div>
  );
}
