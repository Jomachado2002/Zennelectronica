const WorkerSettings = require('../models/workerSettingsModel');

let cancelFlag = false;
let cancelPollTimer = null;

async function pollCancelFromMongo() {
  try {
    const doc = await WorkerSettings.findOne({ key: 'vision-worker' })
      .select('cancelRequested')
      .lean();
    if (doc && doc.cancelRequested) cancelFlag = true;
  } catch {
    /* no cortar el scrape si Mongo falla un poll */
  }
}

function startCancelPoll() {
  stopCancelPoll();
  cancelPollTimer = setInterval(() => {
    pollCancelFromMongo().catch(() => {});
  }, 1500);
  pollCancelFromMongo().catch(() => {});
}

function stopCancelPoll() {
  if (cancelPollTimer) {
    clearInterval(cancelPollTimer);
    cancelPollTimer = null;
  }
}

function setActiveLog(id) {
  cancelFlag = false;
  if (id) startCancelPoll();
  else stopCancelPoll();
}

function requestLocalCancel() {
  cancelFlag = true;
}

function isCancelled() {
  return cancelFlag;
}

function throwIfCancelled() {
  if (!cancelFlag) return;
  stopCancelPoll();
  const err = new Error('Corrida cancelada desde el admin');
  err.code = 'WORKER_CANCELLED';
  throw err;
}

module.exports = {
  setActiveLog,
  requestLocalCancel,
  isCancelled,
  throwIfCancelled,
  stopCancelPoll,
};
