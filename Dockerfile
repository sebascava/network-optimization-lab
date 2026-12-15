# Multi-stage Dockerfile for Network Optimization Lab (Phoenix LiveView, no database).
# Based on official hexpm/elixir and debian images matching `.tool-versions`.

ARG ELIXIR_VERSION=1.17.3
ARG OTP_VERSION=26.2.5.21
ARG DEBIAN_VERSION=trixie-20261123-slim

ARG BUILDER_IMAGE="docker.io/hexpm/elixir:${ELIXIR_VERSION}-erlang-${OTP_VERSION}-debian-${DEBIAN_VERSION}"
ARG RUNNER_IMAGE="docker.io/debian:${DEBIAN_VERSION}"

FROM ${BUILDER_IMAGE} AS builder

# Install build dependencies: C toolchain, git, Node/npm (KaTeX + CodeMirror 6),
# and Python 3 with PyYAML + nbformat (for downloadable Code Lab notebooks).
RUN apt-get update \
  && apt-get install -y --no-install-recommends \
    build-essential \
    git \
    nodejs \
    npm \
    python3 \
    python3-yaml \
    python3-nbformat \
  && rm -rf /var/lib/apt/lists/*

# Prepare build directory
WORKDIR /app

# Install Hex + Rebar
RUN mix local.hex --force \
  && mix local.rebar --force

# Set build environment
ENV MIX_ENV="prod"

# Install and compile Mix dependencies
COPY mix.exs mix.lock ./
RUN mix deps.get --only $MIX_ENV
RUN mkdir config

# Copy compile-time config files before compiling dependencies
COPY config/config.exs config/${MIX_ENV}.exs config/
RUN mix deps.compile

# Install JS dependencies (KaTeX, CodeMirror 6) in a cached layer
COPY assets/package.json assets/package-lock.json assets/
RUN npm ci --prefix assets

# Copy compile-time content, scripts, priv, lib, and assets
COPY content content
COPY scripts scripts
COPY priv priv
COPY lib lib
COPY assets assets

# Compile application (loads `content/` at compile time)
RUN mix compile

# Install Tailwind/esbuild binaries, build minified assets + KaTeX fonts + .ipynb notebooks, and digest
RUN mix tailwind.install --if-missing \
  && mix esbuild.install --if-missing \
  && mix assets.deploy

# Runtime config changes do not require recompiling application code
COPY config/runtime.exs config/

COPY rel rel
RUN sed -i 's/\r$//' rel/overlays/bin/server \
  && chmod +x rel/overlays/bin/server \
  && mix release

# Start a minimal runtime stage containing only the compiled release
FROM ${RUNNER_IMAGE} AS final

RUN apt-get update \
  && apt-get install -y --no-install-recommends \
    libstdc++6 \
    openssl \
    libncurses6 \
    locales \
    ca-certificates \
  && rm -rf /var/lib/apt/lists/*

# Set UTF-8 locale
RUN sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen \
  && locale-gen

ENV LANG=en_US.UTF-8
ENV LANGUAGE=en_US:en
ENV LC_ALL=en_US.UTF-8

WORKDIR "/app"
RUN chown nobody /app

ENV MIX_ENV="prod"
ENV PORT="4000"
ENV PHX_SERVER="true"

# Copy only the compiled release from the builder stage
COPY --from=builder --chown=nobody:root /app/_build/${MIX_ENV}/rel/network_optimization_lab ./

USER nobody

EXPOSE 4000

CMD ["/app/bin/server"]
