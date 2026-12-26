# syntax=docker/dockerfile:1.7

ARG PYTHON_VERSION=3.14.5
FROM python:${PYTHON_VERSION}-slim AS runtime

ARG TARGETARCH
ARG PYTHON_VERSION

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    VIRTUAL_ENV=/opt/venv \
    PATH="/opt/venv/bin:/usr/local/bin:${PATH}" \
    HOST=0.0.0.0 \
    PORT=8000 \
    DATA_DIR=/data

WORKDIR /app

# 1. Minimal OS tools needed to fetch cloudflared
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
    && rm -rf /var/lib/apt/lists/*

# 2. cloudflared Linux binary (arch-aware)
RUN case "${TARGETARCH}" in \
      amd64) CF_ARCH="amd64" ;; \
      arm64) CF_ARCH="arm64" ;; \
      *) echo "Unsupported TARGETARCH: ${TARGETARCH}" && exit 1 ;; \
    esac \
    && curl -fsSL "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-${CF_ARCH}" -o /usr/local/bin/cloudflared \
    && chmod +x /usr/local/bin/cloudflared

# 3. Create venv, verify exact Python 3.14.5, and install pip requirements
COPY apps/audio-server/requirements.txt ./requirements.txt
RUN python -m venv "${VIRTUAL_ENV}" \
    && "${VIRTUAL_ENV}/bin/python" -c "import sys; assert sys.version_info[:3] == (3, 14, 5), sys.version" \
    && "${VIRTUAL_ENV}/bin/pip" install --upgrade pip \
    && "${VIRTUAL_ENV}/bin/pip" install -r requirements.txt

# 4. Copy backend code (adjust path if building with a different context)
COPY apps/audio-server ./

# 5. Non-root runtime user and persistent data directory
RUN useradd -m -u 10001 appuser \
    && mkdir -p /data \
    && chown -R appuser:appuser /app /data

USER appuser

EXPOSE 8000

# Activate the venv in the shell before exec'ing uvicorn so PID 1 stays uvicorn
CMD ["sh", "-c", ". /opt/venv/bin/activate && exec uvicorn app.main:app --host \"${HOST}\" --port \"${PORT}\""]