#!/usr/bin/env bash
# Actualiza /root/zenn (repo Zennelectronica) + jobs-api y reinicia zenn-jobs.
# Siempre intenta pm2 restart al final (aunque git falle).
set -uo pipefail

ZENN_ROOT="${ZENN_ROOT:-/root/zenn}"
JOBS_DIR="${JOBS_DIR:-$ZENN_ROOT/jobs-api}"
LOG="${JOBS_DEPLOY_LOG:-$ZENN_ROOT/logs/jobs-deploy.log}"
mkdir -p "$(dirname "$LOG")"

{
  echo "========== $(date -Iseconds) deploy =========="
  cd "$ZENN_ROOT" || true
  git fetch origin || true
  git pull --ff-only origin main || git pull --ff-only origin master || true
  echo ">> zenn HEAD $(git rev-parse --short HEAD 2>/dev/null || echo '?')"

  if [ -d "$JOBS_DIR/.git" ] && [ "${JOBS_API_PULL:-1}" != "0" ]; then
    echo ">> sync jobs-api → origin/main"
    cd "$JOBS_DIR" || true
    git fetch origin || true
    git checkout main 2>/dev/null || git checkout master 2>/dev/null || true
    git reset --hard origin/main 2>/dev/null || git reset --hard origin/master 2>/dev/null || {
      echo ">> jobs-api reset falló; intento pull"
      git pull --ff-only origin main || git pull --ff-only origin master || true
    }
    echo ">> jobs-api HEAD $(git rev-parse --short HEAD 2>/dev/null || echo '?')"
    echo ">> jobs-api log -1: $(git log -1 --oneline 2>/dev/null || echo '?')"
    cd "$ZENN_ROOT" || true
  else
    echo ">> skip pull jobs-api (no .git o JOBS_API_PULL=0)"
    ls -la "$JOBS_DIR" 2>/dev/null | head -5 || true
  fi

  if [ -x "$ZENN_ROOT/scripts/install-jobs-deploy.sh" ]; then
    echo ">> asegurar POST /deploy en jobs-api"
    bash "$ZENN_ROOT/scripts/install-jobs-deploy.sh" || true
  fi

  # Copiar server/report desde el repo jobs-api al path de ejecución si existen
  if [ -f "$JOBS_DIR/server.js" ]; then
    echo ">> server.js mtime $(stat -c %y "$JOBS_DIR/server.js" 2>/dev/null || stat -f %Sm "$JOBS_DIR/server.js" 2>/dev/null || echo '?')"
    grep -n "TN post-Visão\|ensureTnAfterMirror\|POST /deploy" "$JOBS_DIR/server.js" | head -10 || true
  fi

  if [ -f "${TMPDIR:-/tmp}/zenn-catalog-pdf.lock" ]; then
    echo ">> aviso: había PDF lock; reinicio igual"
    rm -f "${TMPDIR:-/tmp}/zenn-catalog-pdf.lock" || true
  fi

  echo ">> pm2 restart zenn-jobs"
  pm2 restart zenn-jobs --update-env || pm2 restart all --update-env || true
  sleep 8
  pm2 list || true
  echo ">> health:"
  curl -sS --max-time 10 http://127.0.0.1:8787/health || true
  echo ""
  echo ">> root:"
  curl -sS --max-time 10 http://127.0.0.1:8787/ || true
  echo ""
  echo "========== fin $(date -Iseconds) =========="
} >>"$LOG" 2>&1
