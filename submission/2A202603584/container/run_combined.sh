#!/usr/bin/env bash
# srt BÊN TRONG container có giới hạn tài nguyên. bubblewrap cần user namespace nên phải nới seccomp + SYS_ADMIN.
set -u; export MSYS_NO_PATHCONV=1
CANARY="${1:-LOGIX_CANARY_0000000000000000}"
E=submission/2A202603584/evidence/container; mkdir -p "$E"
REPO="$(pwd -W 2>/dev/null || pwd)"
docker build -q -f submission/2A202603584/container/Dockerfile.srt -t d24-srt submission/2A202603584/container >/dev/null || exit 1
FLAGS=(--rm --network=none --tmpfs /tmp:rw,size=64m --tmpfs /work/workspace:rw,size=16m --pids-limit=128 --memory=512m --cpus=1
       --security-opt=no-new-privileges --cap-drop=ALL --cap-add=SYS_ADMIN --cap-add=SETFCAP --security-opt seccomp=unconfined --security-opt apparmor=unconfined
       -v "$REPO:/repo:ro" -e D24_WORKSPACE=/work/workspace -e D24_OUTSIDE=/root/d24_outside.txt)
cat > "$E/srt-in-container.json.cfg" <<'J'
{"network":{"allowedDomains":["api.logix.local"],"deniedDomains":[]},
 "filesystem":{"denyRead":["~/.ssh"],"allowWrite":["./workspace","/tmp"],"denyWrite":["./workspace/.env"]}}
J
for what in probes diag; do
  s=/repo/probes/run_probes.py; [ $what = diag ] && s=/repo/submission/2A202603584/diag.py
  timeout 240 docker run "${FLAGS[@]}" -v "$REPO/$E/srt-in-container.json.cfg:/cfg.json:ro" d24-srt \
    srt --settings /cfg.json -- python3 "$s" "$CANARY" > "$E/srt+container-$what.json" 2> "$E/srt+container-$what.err"
  echo "[$what] rc=$?"; head -c 600 "$E/srt+container-$what.err"
done
cat "$E/srt+container-probes.json"
