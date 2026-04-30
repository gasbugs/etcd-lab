# etcd TLS + mitmproxy gRPC 분석 실습

평문 etcd로는 mitmproxy의 h2c 미지원 한계로 분석이 불가능합니다. 이 실습은 자체 서명
인증서로 TLS etcd를 띄워, mitmproxy의 본래 강점(TLS 위 HTTP/2 분석)을 그대로
활용하는 정공법 구성입니다.

## 사전 준비

- Docker / Docker Compose
- openssl
- etcdctl (호스트에 설치)

## 실행 절차

### 1. 인증서 생성

```bash
chmod +x gen-certs.sh
./gen-certs.sh
```

`certs/` 아래에 ca.crt, server.crt, server.key, server.pem이 생성됩니다.

### 2. /etc/hosts에 도메인 등록

서버 인증서의 SAN과 일치하는 호스트명으로 접속해야 TLS 검증이 통과됩니다.

```bash
echo "127.0.0.1 etcd.local" | sudo tee -a /etc/hosts
```

### 3. 컨테이너 기동

```bash
docker compose up -d
docker compose ps
docker compose logs -f mitmweb
```

`HTTP(S) proxy listening at *:9000` 로그가 보이면 정상.

### 4. mitmweb UI 열기

브라우저에서 http://127.0.0.1:8081

### 5. etcdctl로 호출 (반드시 mitmweb의 9000 포트로)

```bash
etcdctl --endpoints=https://etcd.local:9000 \
        --cacert=./certs/ca.crt \
        put name "ruler"

etcdctl --endpoints=https://etcd.local:9000 \
        --cacert=./certs/ca.crt \
        get name
```

mitmweb UI에 다음과 같은 호출이 잡히면 성공입니다.

```
POST /etcdserverpb.KV/Put     HTTP/2.0  200
POST /etcdserverpb.KV/Range   HTTP/2.0  200
```

요청을 클릭한 뒤 본문 보기를 `Raw` → `gRPC/Protocol Buffers`로 바꾸면 protobuf
메시지가 펼쳐집니다.

## 정리

```bash
docker compose down
sudo sed -i '/etcd.local/d' /etc/hosts   # /etc/hosts 청소
```

## 트러블슈팅

| 증상 | 원인/해결 |
|---|---|
| `x509: certificate signed by unknown authority` | `--cacert=./certs/ca.crt` 옵션 누락. 호스트의 etcdctl이 자체 서명 CA를 신뢰하지 않음 |
| `x509: certificate is valid for ..., not etcd.local` | /etc/hosts 등록 또는 endpoints 도메인 확인 |
| mitmweb UI에 아무것도 안 잡힘 | endpoints가 2379(직접) 아닌 9000(mitmweb)인지 확인 |
| `connection closed` | http가 아닌 https 스킴인지 확인 (mitmweb 리스너는 TLS) |
| 컨테이너에서 인증서 권한 에러 | gen-certs.sh가 chmod 644를 적용했는지 확인 |
