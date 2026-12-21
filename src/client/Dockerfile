# Gorev 1-2-3-7: Deney ve ag inceleme istemcisi (sabit surum etiketi, latest kullanilmaz)
# Sorumlu: evin_yilmaz
FROM python:3.12.8-slim-bookworm

ENV DEBIAN_FRONTEND=noninteractive \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    dnsutils \
    iproute2 \
    iputils-ping \
    netcat-openbsd \
    openssl \
    tcpdump \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /workspace
CMD ["sleep", "infinity"]
