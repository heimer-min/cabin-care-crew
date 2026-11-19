import { useState } from 'react';
import catalog from '../shared/catalog.json';
import { useCatalogStatus, useOps } from '../lib/api';
import { errorText } from '../lib/errors';
import { stampKst } from '../lib/time';
import type { CatalogStatus } from '../lib/types';
import { Badge, Button, Card, inputClass, useToast } from '../components/ui';

// UI_SPEC 6.12 서비스 품목 현황 — 품절·제공 중단만 DB(catalog_status), 목록·번역은 코드(공용 패키지)

type Key = { kind: 'item' | 'meal'; category: string; name: string };

export function ServiceItemsPage() {
  const status = useCatalogStatus();
  const find = (k: Key) => status.data?.find((s) => s.kind === k.kind && s.category === k.category && s.name === k.name);
  const rows = status.data ?? [];
  const nItems = catalog.services.reduce((n, s) => n + s.items.length, 0) + catalog.meals.length;
  const soldOut = rows.filter((r) => r.kind === 'item').length;
  const notServed = rows.filter((r) => r.kind === 'meal').length;
  return (
    <div className="flex flex-col gap-4">
      <div className="flex flex-wrap gap-2 text-sm font-bold">
        <Badge tone="green">제공 중 {nItems - soldOut - notServed}</Badge>
        <Badge tone={soldOut ? 'orange' : 'gray'}>품절 {soldOut}</Badge>
        <Badge tone={notServed ? 'orange' : 'gray'}>제공 안 함 {notServed}</Badge>
      </div>
      <p className="text-sm text-muted">
        품절·제공 중단을 켜면 고객 앱과 승객 웹에서 바로 고를 수 없게 됩니다. 항목을 새로 추가하거나 이름·번역을 바꾸려면 코드(<code className="rounded bg-white px-1.5 py-0.5">packages/cabin_core</code>) 수정이 필요합니다.
      </p>
      <div className="grid gap-4 lg:grid-cols-2">
        <Card className="px-4 py-3">
          <div className="mb-2 text-sm font-extrabold text-navy">음료·편의용품</div>
          {catalog.services.map((s) => (
            <div key={s.id} className="mb-3">
              <div className="mb-1 text-xs font-extrabold text-muted">{s.emoji} {s.label}</div>
              {s.items.map((it) => {
                const k: Key = { kind: 'item', category: s.id, name: it };
                return <Row key={it} k={k} label={it} offLabel="품절" row={find(k)} />;
              })}
            </div>
          ))}
        </Card>
        <Card className="px-4 py-3">
          <div className="mb-2 text-sm font-extrabold text-navy">기내식</div>
          {catalog.meals.map((m) => {
            const k: Key = { kind: 'meal', category: '', name: m.value };
            return <Row key={m.value} k={k} label={m.name} sub={`${m.course} · ${m.kind}`} offLabel="제공 안 함" row={find(k)} />;
          })}
        </Card>
      </div>
    </div>
  );
}

function Row({ k, label, sub, offLabel, row }: { k: Key; label: string; sub?: string; offLabel: string; row?: CatalogStatus }) {
  const ops = useOps();
  const toast = useToast();
  const off = !!row;
  const [note, setNote] = useState(row?.note ?? '');
  const busy = ops.markUnavailable.isPending || ops.markAvailable.isPending;

  async function toggle() {
    try {
      if (off) {
        await ops.markAvailable.mutateAsync(k);
        toast(`${label}: 다시 제공합니다.`);
      } else {
        await ops.markUnavailable.mutateAsync({ ...k, note: null });
        toast(`${label}: ${offLabel}(으)로 표시했습니다.`);
      }
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  async function saveNote() {
    try {
      await ops.markUnavailable.mutateAsync({ ...k, note: note.trim() || null, exists: true });
      toast('메모를 저장했습니다.');
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  return (
    <div className={`flex flex-wrap items-center gap-2 rounded-xl px-3 py-2 ${off ? 'bg-[#FFF4E2]' : ''}`}>
      <div className="min-w-32 flex-1">
        {sub && <div className="text-[11px] text-muted">{sub}</div>}
        <div className="text-sm font-bold text-ink">{label}</div>
        {off && row?.updated_by && <div className="text-[11px] text-muted">{stampKst(row.updated_at).slice(0, -3)} {row.updated_by.replace(/ \(.*\)$/, '')}</div>}
      </div>
      {off && (
        <span className="flex items-center gap-1">
          <input className={`${inputClass} h-8 w-44 text-xs`} maxLength={30} value={note} placeholder="예: 오늘 탑재 안 됨" onChange={(e) => setNote(e.target.value)} aria-label={`${label} 메모`} />
          {(note.trim() || null) !== (row?.note ?? null) && <Button className="h-8" onClick={saveNote}>저장</Button>}
        </span>
      )}
      <button type="button" role="switch" aria-checked={!off} aria-label={`${label} 제공`} disabled={busy} onClick={toggle} className="flex items-center gap-2">
        {off ? <Badge tone="orange">{offLabel}</Badge> : <Badge tone="green">제공 중</Badge>}
        <span className={`relative h-6 w-11 rounded-full transition ${off ? 'bg-line' : 'bg-navy'}`}>
          <span className={`absolute top-0.5 h-5 w-5 rounded-full bg-white shadow transition ${off ? 'left-0.5' : 'left-[22px]'}`} />
        </span>
      </button>
    </div>
  );
}
