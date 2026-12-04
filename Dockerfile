FROM debian:bookworm-slim

LABEL org.opencontainers.image.source="https://github.com/Luxxy-GF/pterodactyl-fivem"

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    build-essential \
    curl \
    git \
    libssl-dev \
    pkg-config \
    tar \
    xz-utils \
    jq \
    procps \
    liblua5.3-0 \
    libz-dev \
    tzdata \
    && curl -fsSL https://deb.nodesource.com/setup_22.x | bash - \
    && apt-get install -y --no-install-recommends nodejs \
    && rm -rf /var/lib/apt/lists/*

RUN useradd -m -d /home/container container

ARG DEFAULT_FIVEM_EDITION=legacy
ENV DEFAULT_FIVEM_EDITION=${DEFAULT_FIVEM_EDITION} \
    USER=container \
    HOME=/home/container
USER container
WORKDIR /home/container

COPY --chmod=755 start.sh /start.sh
COPY --chmod=755 entrypoint.sh /entrypoint.sh
CMD ["/entrypoint.sh"]
