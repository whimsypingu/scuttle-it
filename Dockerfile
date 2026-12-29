# syntax=docker/dockerfile:1.7

ARG NODE_VERSION=22.17.0
ARG PYTHON_VERSION=3.14.5

# Build web-client
FROM node:${NODE_VERSION}-slim AS web-builder

WORKDIR /src/web-client

COPY apps/web-client/package*.json ./
RUN npm ci

COPY apps/web-client/ ./
RUN npm run build

# Python runtime
FROM python:${PYTHON_VERSION}-slim AS runtime

ARG TARGETARCH

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    VIRTUAL_ENV=/opt/venv \
    PATH="/opt/venv/bin:/usr/local/bin:${PATH}" \
    \
    PYTHONPATH=/apps/audio-server \
    HOST=0.0.0.0 \
    PORT=8000 \
    DATA_DIR=/data \
    DIST_DIR=/apps/web-client/dist \
    \
    BIN_DIR=/usr/local/bin \
    ASSETS_DIR=/apps/audio-server/assets \
    SQL_DIR=/apps/audio-server/database/sql \
    PYTHON_BIN_PATH=/opt/venv/bin/python \
    JS_RUNTIME_BIN_PATH=/usr/local/bin/deno \
    FFMPEG_BIN_PATH=/usr/bin/ffmpeg \
    FFPROBE_BIN_PATH=/usr/bin/ffprobe \
    QR_GEN_BIN_PATH=/usr/local/bin/qr

WORKDIR /apps

# OS and media tools
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        ffmpeg \
        unzip \
    && rm -rf /var/lib/apt/lists/*

# Cloudflared
RUN case "${TARGETARCH}" in \
      amd64) CF_ARCH="amd64" ;; \
      arm64) CF_ARCH="arm64" ;; \
      *) echo "Unsupported TARGETARCH: ${TARGETARCH}" && exit 1 ;; \
    esac \
    && curl -fsSL "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-${CF_ARCH}" -o /usr/local/bin/cloudflared \
    && chmod +x /usr/local/bin/cloudflared

# Deno
RUN case "${TARGETARCH}" in \
      amd64) DENO_ARCH="x86_64-unknown-linux-gnu" ;; \
      arm64) DENO_ARCH="aarch64-unknown-linux-gnu" ;; \
      *) echo "Unsupported TARGETARCH: ${TARGETARCH}" && exit 1 ;; \
    esac \
    && curl -fsSL "https://github.com/denoland/deno/releases/latest/download/deno-${DENO_ARCH}.zip" -o /tmp/deno.zip \
    && unzip -q /tmp/deno.zip -d /usr/local/bin \
    && chmod +x /usr/local/bin/deno \
    && rm -f /tmp/deno.zip

# QR binary
RUN case "${TARGETARCH}" in \
      amd64) QR_ARCH="x86_64" ;; \
      arm64) QR_ARCH="arm64" ;; \
      *) echo "Unsupported TARGETARCH: ${TARGETARCH}" && exit 1 ;; \
    esac \
    && curl -fsSL "https://github.com/whimsypingu/qr-codes/releases/latest/download/qr-linux-${QR_ARCH}" -o /usr/local/bin/qr \
    && chmod +x /usr/local/bin/qr


# Python
COPY apps/audio-server/requirements.txt /tmp/audio-server/requirements.txt
RUN python -m venv "${VIRTUAL_ENV}" \
    && "${VIRTUAL_ENV}/bin/python" -c "import sys; assert sys.version_info[:3] == (3, 14, 5), sys.version" \
    && "${VIRTUAL_ENV}/bin/pip" install --upgrade pip \
    && "${VIRTUAL_ENV}/bin/pip" install -r /tmp/audio-server/requirements.txt \
    && rm -f /tmp/audio-server/requirements.txt

# Copy source code
COPY apps/audio-server /apps/audio-server/
COPY --from=web-builder /src/web-client/dist/ /apps/web-client/dist/


# Data directory -- this should be overwritten by a persistent data directory in docker-compose.yml
RUN useradd -m -u 10001 appuser \
    && mkdir -p /data \
    && chown -R appuser:appuser /apps /data

USER appuser
WORKDIR /apps/audio-server

EXPOSE 8000

# Activate the venv in the shell before exec'ing uvicorn so PID 1 stays uvicorn
CMD ["sh", "-c", "exec uvicorn main:app --app-dir /apps/audio-server --host \"${HOST}\" --port \"${PORT}\""]