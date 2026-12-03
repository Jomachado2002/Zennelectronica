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

  # Overlay desde Zennelectronica: no depende del remote de jobs-api.
  OVERLAY="$ZENN_ROOT/scripts/jobs-api-overlays"
  if [ -f "$OVERLAY/server.js" ]; then
    echo ">> copiando overlay server.js → $JOBS_DIR/server.js"
    mkdir -p "$JOBS_DIR/services"
    cp -f "$OVERLAY/server.js" "$JOBS_DIR/server.js"
    if [ -f "$OVERLAY/services/workerReportService.js" ]; then
      cp -f "$OVERLAY/services/workerReportService.js" "$JOBS_DIR/services/workerReportService.js"
      echo ">> overlay workerReportService.js OK"
    fi
  else
    echo ">> sin overlay en $OVERLAY"
  fi

  if [ -x "$ZENN_ROOT/scripts/install-jobs-deploy.sh" ]; then
    echo ">> asegurar POST /deploy en jobs-api"
    bash "$ZENN_ROOT/scripts/install-jobs-deploy.sh" || true
  fi

  if [ -f "$JOBS_DIR/server.js" ]; then
    echo ">> server.js markers:"
    grep -n "TN post-Visão\|ensureTnAfterMirror\|POST /deploy\|startTnBackupSchedule" "$JOBS_DIR/server.js" | head -15 || true
  fi

  if [ -f "${TMPDIR:-/tmp}/zenn-catalog-pdf.lock" ]; then
    echo ">> aviso: había PDF lock; reinicio igual"
    rm -f "${TMPDIR:-/tmp}/zenn-catalog-pdf.lock" || true
  fi

  echo ">> matar proceso en :8787 y reiniciar zenn-jobs"
  pm2 stop zenn-jobs --force || true
  sleep 1
  fuser -k 8787/tcp 2>/dev/null || true
  pkill -f 'node.*jobs-api/server.js' 2>/dev/null || true
  pkill -f 'chrome.*visao|puppeteer|chromium' 2>/dev/null || true
  sleep 2
  pm2 start zenn-jobs --update-env || pm2 restart zenn-jobs --update-env --force || pm2 restart all --update-env || true
  sleep 10
  pm2 list || true
  echo ">> health:"
  curl -sS --max-time 10 http://127.0.0.1:8787/health || true
  echo ""
  echo ">> root:"
  curl -sS --max-time 10 http://127.0.0.1:8787/ || true
  echo ""
  echo "========== fin $(date -Iseconds) =========="
} >>"$LOG" 2>&1

# kick 20261203011152

# force-kick 20261203011336

# kill-kick 20261203011532

# apply 011757

# force-tn 20261203012606

# restore-weight-deploy 20261203013225

# kick2 013334
