# CABIN CARE AI API 서버 — 젯슨(arm64)에서 실행. GPU는 Ollama(호스트)가 쓰고 이 컨테이너는 CPU만 씀
FROM python:3.11-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY assistant.py app.py catalog.json ./
# 호스트 네트워크로 실행(docker run --network host) → Ollama(127.0.0.1:11434)에 바로 접근, 포트 8787
CMD ["uvicorn", "app:app", "--host", "0.0.0.0", "--port", "8787", "--workers", "1"]
