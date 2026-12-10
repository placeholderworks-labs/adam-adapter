# Adam Vacations install of the PlaceholderWorks platform.
#
# Build context must be the folder that holds all five repos (the parent of
# adam-adapter), because the adapter installs pw-sdk, pw-llm, pw-tools and
# pw-channel from sibling paths:
#
#   docker build -f adam-adapter/Dockerfile -t adam-vacations .
#
# One image runs every role; pick it with the command:
#   adam-vacations migrate | llm | channel | worker | check

# ---- dashboard (React) -------------------------------------------------------
FROM node:20.18-alpine AS dashboard
WORKDIR /ui
COPY pw-channel/ui/package.json pw-channel/ui/package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY pw-channel/ui/ ./
# vite.config.js writes to ../static/dashboard, but pw_channel serves
# pw_channel/static/dashboard, so set the output folder here.
RUN npx vite build --outDir /dashboard --emptyOutDir

# ---- python runtime ----------------------------------------------------------
FROM python:3.12-slim AS runtime

COPY --from=ghcr.io/astral-sh/uv:0.11.24 /uv /usr/local/bin/uv

# libgomp1: onnxruntime (silero VAD) needs it on slim images
RUN apt-get update \
 && apt-get install -y --no-install-recommends libgomp1 ca-certificates \
 && rm -rf /var/lib/apt/lists/*

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never

# Same sibling layout as on disk, matching the paths in uv.lock.
WORKDIR /src

COPY pw-sdk/          /src/pw-sdk/
COPY pw-tools/        /src/tool-ecosystem/
COPY pw-llm/          /src/llm-layer/
COPY pw-channel/      /src/channel/
COPY adam-adapter/    /src/adam-adapter/

COPY --from=dashboard /dashboard /src/channel/pw_channel/static/dashboard

WORKDIR /src/adam-adapter
RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --frozen --no-dev --python /usr/local/bin/python3.12

RUN useradd --system --uid 10001 --home /src pw \
 && chown -R pw /src/adam-adapter
USER pw

ENV PATH="/src/adam-adapter/.venv/bin:$PATH" \
    PW_CONFIG=/src/adam-adapter/pw.toml

EXPOSE 8010 8420
ENTRYPOINT ["adam-vacations"]
CMD ["channel"]
