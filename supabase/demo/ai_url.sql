-- CABIN CARE · 시연용 Supabase에 AI 서버 주소 등록 (v4.13)
-- ⚠️ 시연용 Supabase 프로젝트의 SQL Editor에서만 실행한다 (포트폴리오 DB는 :8443 없는 주소를 이미 씀).
-- 젯슨의 시연용 AI 서버(cabin-ai-demo, :8788)는 Tailscale Funnel 8443 포트로 공개됨 → 이 서버는 시연 DB를 본다.
-- 앱·QR 웹은 이 값을 읽어 AI 서버를 부르므로 다시 빌드할 필요 없음. AI를 끄려면 value를 '' 로.
update public.app_config
   set value = 'https://hi-xavier.taild87456.ts.net:8443', updated_at = now()
 where key = 'ai_url';

-- 확인: 주소 한 줄이 나오면 완료
select key, value from public.app_config where key = 'ai_url';
