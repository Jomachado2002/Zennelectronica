#!/usr/bin/env bash
# Actualiza /root/zenn (repo Zennelectronica) + jobs-api y reinicia zenn-jobs.
set -euo pipefail

ZENN_ROOT="${ZENN_ROOT:-/root/zenn}"
JOBS_DIR="${JOBS_DIR:-$ZENN_ROOT/jobs-api}"
LOG="${JOBS_DEPLOY_LOG:-$ZENN_ROOT/logs/jobs-deploy.log}"
mkdir -p "$(dirname "$LOG")"

{
  echo "========== $(date -Iseconds) deploy =========="
  cd "$ZENN_ROOT"
  git fetch origin
  git pull --ff-only origin main || git pull --ff-only origin master
  echo ">> zenn HEAD $(git rev-parse --short HEAD 2>/dev/null || echo '?')"

  # jobs-api es repo aparte (TN post-Visão + correo viven ahí). Siempre alinear a origin.
  if [ -d "$JOBS_DIR/.git" ] && [ "${JOBS_API_PULL:-1}" != "0" ]; then
    echo ">> sync jobs-api → origin/main"
    cd "$JOBS_DIR"
    git fetch origin
    git checkout main 2>/dev/null || git checkout master 2>/dev/null || true
    git reset --hard origin/main 2>/dev/null || git reset --hard origin/master
    echo ">> jobs-api HEAD $(git rev-parse --short HEAD 2>/dev/null || echo '?')"
    cd "$ZENN_ROOT"
  else
    echo ">> skip pull jobs-api"
  fi

  if [ -x "$ZENN_ROOT/scripts/install-jobs-deploy.sh" ]; then
    echo ">> asegurar POST /deploy en jobs-api"
    bash "$ZENN_ROOT/scripts/install-jobs-deploy.sh" || true
  fi

  LOCK="${TMPDIR:-/tmp}/zenn-catalog-pdf.lock"
  if [ -f "$LOCK" ] && [ "${FORCE_JOBS_RESTART:-0}" != "1" ]; then
    echo ">> skip pm2 restart: hay un PDF en curso (FORCE_JOBS_RESTART=1 para forzar)"
  else
    echo ">> pm2 restart zenn-jobs"
    pm2 restart zenn-jobs --update-env
  fi
  sleep 6
  curl -sS --max-time 10 http://127.0.0.1:8787/health || true
  echo ""
  curl -sS --max-time 10 http://127.0.0.1:8787/ || true
  echo ""
  echo "========== fin $(date -Iseconds) =========="
} >>"$LOG" 2>&1

# redeploy 2026-12-03T01:08:17Z
