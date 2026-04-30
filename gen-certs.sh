#!/usr/bin/env bash
# gen-certs.sh — etcd + mitmproxy 실습용 자체 서명 인증서 생성
# 사용: ./gen-certs.sh

set -euo pipefail

CERT_DIR="$(dirname "$0")/certs"
mkdir -p "$CERT_DIR"
cd "$CERT_DIR"

echo "[1/4] CA 키와 인증서 생성"
openssl genrsa -out ca.key 4096 2>/dev/null
openssl req -x509 -new -nodes -key ca.key -sha256 -days 365 \
  -subj "/CN=etcd-lab-ca" -out ca.crt

echo "[2/4] 서버 키 생성"
openssl genrsa -out server.key 4096 2>/dev/null

echo "[3/4] SAN 설정 파일 작성 + CSR + 서버 인증서 발급"
cat > openssl-san.cnf <<'EOF'
[req]
distinguished_name = req_distinguished_name
req_extensions     = v3_req
prompt             = no

[req_distinguished_name]
CN = etcd.local

[v3_req]
subjectAltName = @alt_names

[alt_names]
DNS.1 = etcd.local
DNS.2 = localhost
DNS.3 = etcd-lab
DNS.4 = mitmweb
IP.1  = 127.0.0.1
EOF

openssl req -new -key server.key -out server.csr -config openssl-san.cnf
openssl x509 -req -in server.csr \
  -CA ca.crt -CAkey ca.key -CAcreateserial \
  -out server.crt -days 365 -sha256 \
  -extensions v3_req -extfile openssl-san.cnf 2>/dev/null

echo "[4/4] mitmproxy 용 결합 PEM 생성"
cat server.crt server.key > server.pem

# 컨테이너에서 읽을 수 있도록 권한 완화
chmod 644 ca.crt server.crt server.pem
chmod 600 ca.key server.key

# 임시 파일 정리
rm -f server.csr ca.srl openssl-san.cnf

echo
echo "완료. 생성된 파일:"
ls -la
