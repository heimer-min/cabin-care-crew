import { useAudit } from '../lib/api';
import { actionLabel, detailText } from '../lib/audit';
import { stampKst } from '../lib/time';
import { Card, Empty } from '../components/ui';

// UI_SPEC 6.6 변경 기록

export function AuditPage() {
  const audit = useAudit();
  return (
    <Card className="overflow-x-auto">
      <table className="w-full min-w-[860px] text-sm">
        <thead>
          <tr className="bg-panel text-left text-xs font-extrabold text-muted">
            {['시각', '누가', '무엇을', '대상', '내용'].map((h) => <th key={h} className="px-4 py-2.5">{h}</th>)}
          </tr>
        </thead>
        <tbody>
          {(audit.data ?? []).map((r) => (
            <tr key={r.id} className="border-t border-line align-top hover:bg-panel">
              <td className="num px-4 py-2.5 whitespace-nowrap">{stampKst(r.at)}</td>
              <td className="px-4 py-2.5 whitespace-nowrap">{r.actor_label ?? '-'}</td>
              <td className="px-4 py-2.5 font-bold whitespace-nowrap text-navy">{actionLabel(r)}</td>
              <td className="num px-4 py-2.5 whitespace-nowrap">{r.target}</td>
              <td className="px-4 py-2.5 text-muted">{detailText(r)}</td>
            </tr>
          ))}
        </tbody>
      </table>
      {audit.isLoading && <Empty>불러오는 중…</Empty>}
      {!audit.isLoading && (audit.data ?? []).length === 0 && <Empty>아직 기록이 없습니다.</Empty>}
    </Card>
  );
}
