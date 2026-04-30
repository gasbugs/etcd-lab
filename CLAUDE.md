# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Purpose

Hands-on lab for inspecting etcd's gRPC traffic with mitmproxy. mitmproxy does not support h2c (cleartext HTTP/2), so plaintext etcd cannot be analyzed; this lab puts etcd behind TLS and a TLS-terminating mitmweb reverse proxy so the gRPC frames are visible. The `readme.md` is in Korean — preserve Korean prose when editing it.

## Traffic Flow

```
etcdctl ──https://etcd.local:9000──▶ mitmweb ──https://etcd-lab:2379──▶ etcd
              (TLS, ca.crt)         (reverse proxy,        (TLS server)
                                     --ssl-insecure)
```

The endpoint hostname `etcd.local` must resolve to the host running mitmweb (loopback in this lab) because the server certificate's SAN binds to it. mitmweb re-presents the same `server.pem` to the client and uses `--ssl-insecure` to ignore the backend's self-signed cert.

## Common Commands

```bash
# Generate CA + server cert (writes to ./certs)
./gen-certs.sh

# /etc/hosts mapping required for TLS SAN match
echo "127.0.0.1 etcd.local" | sudo tee -a /etc/hosts

# Bring the stack up / inspect / tear down
docker compose up -d
docker compose ps
docker compose logs -f mitmweb
docker compose down

# Exercise the proxy (must hit :9000, NOT :2379)
etcdctl --endpoints=https://etcd.local:9000 --cacert=./certs/ca.crt put name ruler
etcdctl --endpoints=https://etcd.local:9000 --cacert=./certs/ca.crt get name

# mitmweb UI
# http://127.0.0.1:8081
```

## Things That Trip People Up

- **Endpoint port**: clients must use `:9000` (mitmweb). Hitting `:2379` bypasses the proxy and nothing shows up in the UI.
- **Scheme**: must be `https://` — the mitmweb listener is TLS, plain `http://` yields `connection closed`.
- **CA trust**: `etcdctl` is on the host and does not trust the lab CA system-wide; always pass `--cacert=./certs/ca.crt`.
- **SAN names**: the server cert is valid for `etcd.local`, `localhost`, `etcd-lab`, `mitmweb`, and `127.0.0.1` (see the `[alt_names]` block in `gen-certs.sh`). New hostnames require regenerating certs.
- **Cert file permissions**: `gen-certs.sh` ends with `chmod 644` on the public/PEM files so the containers can read the bind mount; do not tighten these without testing.
- **Cert lifetime**: CA and server certs are issued for 365 days. Re-run `./gen-certs.sh` after expiry.
- **Do not add `--trusted-ca-file` to etcd**: even with `--client-cert-auth=false`, setting `--trusted-ca-file` puts etcd into `VerifyClientCertIfGiven` and makes it send a `CertificateRequest` during the TLS handshake. mitmweb has no client cert, the backend handshake breaks, and clients see `502 Bad Gateway` from mitmweb while etcd logs `rejected connection ... tls: client didn't provide a certificate`. This lab does not use mTLS, so the flag must stay out.

## Viewing gRPC in mitmweb

In the request detail pane, switch the body view from `Raw` to `gRPC/Protocol Buffers` to decode the protobuf payload. Expected captured calls include `POST /etcdserverpb.KV/Put` and `POST /etcdserverpb.KV/Range` over HTTP/2.
