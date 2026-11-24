# CABIN CARE AI API 서버 — 젯슨(arm64)에서 실행. GPU는 Ollama(호스트)가 쓰고 이 컨테이너는 CPU만 씀
FROM python:3.11-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY assistant.py general.py usage.py app.py catalog.json catalog_demo.json faq_aviation.json ./
# 호스트 네트워크로 실행(docker run --network host) → Ollama(127.0.0.1:11434)에 바로 접근
# 포트는 PORT(고객 앱용 8787, 시연용 8788 — deploy.sh가 정함)
ENV PORT=8787
# 외부 API 사용 기록·하루 상한 (v4.14) — deploy.sh가 젯슨 ~/cabin-ai/data/<컨테이너 이름>을 /data로 붙여 재배포해도 남게
ENV USAGE_DB=/data/usage.db
CMD ["sh", "-c", "exec uvicorn app:app --host 0.0.0.0 --port $PORT --workers 1"]
