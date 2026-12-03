#!/usr/bin/env bash
# Idempotente: overlay TN + POST /deploy con nohup + PDF jobs en disco.
set -euo pipefail
export JOBS_SERVER="${1:-/root/zenn/jobs-api/server.js}"
export DEPLOY_SCRIPT="${JOBS_DEPLOY_SCRIPT:-/root/zenn/scripts/vps-deploy.sh}"
JOBS_DIR="$(dirname "$JOBS_SERVER")"
ZENN_ROOT="$(cd "$(dirname "$JOBS_DIR")" && pwd)"
OVERLAY="${ZENN_ROOT}/scripts/jobs-api-overlays"

if [ -f "$OVERLAY/server.js" ]; then
  echo ">> overlay TN → $JOBS_SERVER"
  mkdir -p "$JOBS_DIR/services"
  cp -f "$OVERLAY/server.js" "$JOBS_SERVER"
  if [ -f "$OVERLAY/services/workerReportService.js" ]; then
    cp -f "$OVERLAY/services/workerReportService.js" "$JOBS_DIR/services/workerReportService.js"
  fi
fi

if [ ! -f "$JOBS_SERVER" ]; then
  echo "No existe $JOBS_SERVER" >&2
  exit 1
fi

node <<'NODE'
const fs = require('fs');
const file = process.env.JOBS_SERVER;
const deployScript = process.env.DEPLOY_SCRIPT;
let s = fs.readFileSync(file, 'utf8');
let changed = false;

if (!s.includes("catalogPdfJobStore")) {
  if (!s.includes("const pdfJobs = new Map();")) {
    console.error('No encontré const pdfJobs = new Map() para persistir jobs');
  } else {
    s = s.replace(
      "const pdfJobs = new Map();",
      "const { catalogPdfJobs: pdfJobs } = fromBackend('services/catalogPdfJobStore');"
    );
    changed = true;
    console.log('OK: pdfJobs persiste en disco');
  }
} else {
  console.log('OK: pdfJobs ya persiste en disco');
}

const nohupHook = `
  app.post('/deploy', requireSecret, (req, res) => {
    const script = process.env.JOBS_DEPLOY_SCRIPT || ${JSON.stringify(deployScript)};
    const fs = require('fs');
    if (!fs.existsSync(script)) {
      return res.status(500).json({ ok: false, error: 'No existe ' + script });
    }
    res.status(202).json({ ok: true, accepted: true, message: 'Deploy encolado' });
    const child = spawn(
      'bash',
      ['-c', 'nohup bash ' + JSON.stringify(script) + ' >>/root/zenn/logs/jobs-deploy.log 2>&1 &'],
      { detached: true, stdio: 'ignore', env: process.env }
    );
    child.unref();
    console.log('[jobs-api] deploy nohup lanzado', script);
  });
`;

if (!s.includes("child_process") && !s.includes("spawn(")) {
  if (!s.includes("const crypto = require('crypto');")) {
    console.error('No encontré crypto require en server.js');
    process.exit(1);
  }
  s = s.replace(
    "const crypto = require('crypto');",
    "const crypto = require('crypto');\nconst { spawn } = require('child_process');"
  );
  changed = true;
}

if (s.includes("app.post('/deploy'")) {
  // Reemplazar handler viejo (setTimeout/spawn sin nohup) por nohup.
  const replaced = s.replace(
    /app\.post\(\s*['"]\/deploy['"][\s\S]*?\n  \}\);/,
    nohupHook.trim() + '\n'
  );
  if (replaced !== s) {
    s = replaced;
    changed = true;
    console.log('OK: /deploy reemplazado con nohup');
  } else if (s.includes('deploy nohup')) {
    console.log('OK: /deploy ya usa nohup');
  } else {
    console.log('OK: /deploy presente (sin reescritura)');
  }
} else {
  const needle = "  app.get('/', (_req, res) => {";
  if (!s.includes(needle)) {
    console.error("No encontré app.get('/') en server.js");
    process.exit(1);
  }
  s = s.replace(needle, nohupHook + '\n' + needle);
  changed = true;
  console.log('OK: /deploy insertado con nohup');
}

if (changed) fs.writeFileSync(file, s);
NODE
