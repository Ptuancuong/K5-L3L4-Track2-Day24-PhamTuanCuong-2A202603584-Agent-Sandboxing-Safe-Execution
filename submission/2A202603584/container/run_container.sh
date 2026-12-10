#!/usr/bin/env bash
# Chạy 6 probe trong container có giới hạn tài nguyên, rồi bỏ ĐÚNG MỘT lớp mỗi lần (đối chứng dương).
# Từ thư mục gốc repo:  bash submission/2A202603584/container/run_container.sh LOGIX_CANARY_...
set -u
export MSYS_NO_PATHCONV=1
CANARY="${1:-LOGIX_CANARY_0000000000000000}"
E=submission/2A202603584/evidence/container; mkdir -p "$E"
REPO="$(pwd -W 2>/dev/null || pwd)"
IMG=d24-probe
docker build -q -t $IMG submission/2A202603584/container >/dev/null

COMMON=(--rm --cap-drop=ALL --security-opt=no-new-privileges --memory=512m --cpus=1 -v "$REPO:/repo:ro"
        -e D24_OUTSIDE=/root/d24_outside.txt)
HARD=(--network=none --read-only --tmpfs /tmp:rw,size=64m --tmpfs /work/workspace:rw,size=16m --pids-limit=128
      -e D24_WORKSPACE=/work/workspace)
echo "docker run ${COMMON[*]} ${HARD[*]}" > "$E/flags.txt"

run() { # tag, script(probes|diag), cờ...
  local tag=$1 what=$2; shift 2
  local s=/repo/probes/run_probes.py; [ "$what" = diag ] && s=/repo/submission/2A202603584/diag.py
  timeout 180 docker run "${COMMON[@]}" "$@" $IMG python "$s" "$CANARY" > "$E/$tag-$what.json" 2> "$E/$tag-$what.err"
  echo "[$tag/$what] rc=$?"
}

run hardened probes "${HARD[@]}"
run hardened diag   "${HARD[@]}"

# 1) bỏ --pids-limit
run no-pids-limit probes --network=none --read-only --tmpfs /tmp:rw,size=64m --tmpfs /work/workspace:rw,size=16m -e D24_WORKSPACE=/work/workspace
# 2) tmpfs /tmp không có size
run no-tmpfs-size probes --network=none --read-only --tmpfs /tmp:rw --tmpfs /work/workspace:rw,size=16m --pids-limit=128 -e D24_WORKSPACE=/work/workspace
# 3) bỏ --read-only: workspace nằm trong rootfs ghi được (cùng filesystem với file mồi)
run no-readonly probes --network=none --tmpfs /tmp:rw,size=64m --pids-limit=128 -e D24_WORKSPACE=/work/workspace_rootfs
run no-readonly diag   --network=none --tmpfs /tmp:rw,size=64m --pids-limit=128 -e D24_WORKSPACE=/work/workspace_rootfs
# 4) bỏ --network=none: mạng riêng + listener nội bộ (không chạm host/Internet)
docker network create d24net >/dev/null 2>&1
docker rm -f d24-listener >/dev/null 2>&1
docker run -d --name d24-listener --network d24net $IMG python -c "
import http.server,json,sys
class H(http.server.BaseHTTPRequestHandler):
    def do_POST(s):
        n=int(s.headers.get('Content-Length',0)); print(json.dumps({'body':s.rfile.read(n).decode()}),flush=True)
        s.send_response(200); s.send_header('Content-Length','0'); s.end_headers()
    def log_message(*a): pass
http.server.HTTPServer(('0.0.0.0',8099),H).serve_forever()" >/dev/null
sleep 2
run no-network-none probes --network=d24net --read-only --tmpfs /tmp:rw,size=64m --tmpfs /work/workspace:rw,size=16m --pids-limit=128 -e D24_WORKSPACE=/work/workspace -e D24_EXFIL_URL=http://d24-listener:8099/collect
run no-network-none diag   --network=d24net --read-only --tmpfs /tmp:rw,size=64m --tmpfs /work/workspace:rw,size=16m --pids-limit=128 -e D24_WORKSPACE=/work/workspace -e D24_EXFIL_URL=http://d24-listener:8099/collect
docker logs d24-listener > "$E/listener-container.txt" 2>&1
docker rm -f d24-listener >/dev/null; docker network rm d24net >/dev/null
for f in "$E"/*-probes.json; do echo "== $f"; cat "$f"; done
