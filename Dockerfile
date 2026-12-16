# syntax=docker/dockerfile:1.7
FROM python:3.12-slim AS builder

WORKDIR /app

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    UV_PROJECT_ENVIRONMENT=/opt/venv \
    UV_CACHE_DIR=/tmp/uv-cache

RUN pip install --no-cache-dir uv

# uv를 사용하여 의존성 설치. /app은 런타임 bind mount 대상이므로 venv는 /opt에 둔다.
COPY pyproject.toml uv.lock .python-version ./
RUN uv sync --frozen --no-cache --no-dev

ARG INSTALL_SSH_LIBRARY=0
RUN --mount=from=ssh_library,target=/tmp/ssh-library \
    if [ "$INSTALL_SSH_LIBRARY" = "1" ]; then \
      uv pip install --no-cache --python /opt/venv/bin/python /tmp/ssh-library; \
    else \
      echo "Skipping ssh-library install"; \
    fi && \
    find /opt/venv -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null || true

FROM python:3.12-slim

WORKDIR /app

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    HOME=/tmp \
    PATH="/opt/venv/bin:$PATH"

RUN apt-get update \
    && apt-get install -y --no-install-recommends rclone \
    && rm -rf /var/lib/apt/lists/*

COPY --from=builder /opt/venv /opt/venv

# 소스 코드 복사
COPY . .

# uv run 대신 가상환경 내의 uvicorn을 직접 실행 (uv 캐시 이슈 원천 차단)
CMD ["/opt/venv/bin/uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
