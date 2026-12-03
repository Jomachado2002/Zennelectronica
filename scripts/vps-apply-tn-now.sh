#!/usr/bin/env bash
# Pegar en el VPS como root. Aplica TN post-Visão YA (sin depender de /deploy).
set -euo pipefail
ZENN_ROOT="${ZENN_ROOT:-/root/zenn}"
JOBS_DIR="${JOBS_DIR:-$ZENN_ROOT/jobs-api}"
OVERLAY="$ZENN_ROOT/scripts/jobs-api-overlays"

cd "$ZENN_ROOT"
git fetch origin
git pull --ff-only origin main || git pull --ff-only origin master

mkdir -p "$JOBS_DIR/services"
cp -f "$OVERLAY/server.js" "$JOBS_DIR/server.js"
cp -f "$OVERLAY/services/workerReportService.js" "$JOBS_DIR/services/workerReportService.js"

echo "Markers:"
grep -n "tn-post-visao-1\|ensureTnAfterMirror\|TN post-Visão" "$JOBS_DIR/server.js" | head -10

pm2 stop zenn-jobs --force || true
fuser -k 8787/tcp 2>/dev/null || true
pkill -f 'node.*jobs-api/server.js' 2>/dev/null || true
sleep 2
pm2 start zenn-jobs --update-env || pm2 restart zenn-jobs --update-env --force
sleep 5
echo "health:"
curl -sS http://127.0.0.1:8787/health || true
echo
echo "root:"
curl -sS http://127.0.0.1:8787/ || true
echo
