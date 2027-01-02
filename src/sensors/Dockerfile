# Gorev 5: sensor imaji. iproute2 (tc) ve ping, Gorev 7'deki netem.sh icin gerekir.
# Sorumlu: meltem_can
FROM python:3.12.8-slim-bookworm@sha256:2199a62885a12290dc9c5be3ca0681d367576ab7bf037da120e564723292a2f0

RUN apt-get update && apt-get install -y --no-install-recommends iproute2 iputils-ping \
    && rm -rf /var/lib/apt/lists/*
COPY requirements.txt /tmp/requirements.txt
RUN pip install --no-cache-dir --require-hashes -r /tmp/requirements.txt

WORKDIR /app
CMD ["sleep", "infinity"]
