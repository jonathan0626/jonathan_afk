'use strict';

const byId = id => document.getElementById(id);
const panel = byId('panel');
const toggle = byId('toggle');
const stopButton = byId('stop');
const progress = byId('progress');
let pendingStop;
let sessionId;
let readyAttempts = 0;

async function post(action, body = {}) {
  const response = await fetch('https://' + GetParentResourceName() + '/' + action, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body)
  });
  if (!response.ok) throw new Error('NUI callback failed');
}

function setCompact(compact) {
  byId('details').hidden = compact;
  panel.classList.toggle('compact', compact);
  toggle.setAttribute('aria-expanded', String(!compact));
  toggle.title = compact ? '展開面板' : '收合面板';
  toggle.setAttribute('aria-label', toggle.title);
}

function resetButton() {
  clearTimeout(pendingStop);
  pendingStop = undefined;
  stopButton.disabled = false;
  byId('error').hidden = true;
}

function requestStop() {
  if (panel.hidden || stopButton.disabled) return;
  stopButton.disabled = true;
  byId('error').hidden = true;
  // Acknowledgement closes the panel via hideAFK. Never leave a dead button.
  const retry = () => {
    if (pendingStop !== timer) return;
    resetButton();
    byId('error').hidden = false;
  };
  const timer = setTimeout(retry, 3000);
  pendingStop = timer;
  post('stopAFK', {id: sessionId}).catch(retry);
}

function clock(seconds) {
  return [Math.floor(seconds / 60), seconds % 60].map(n => String(n).padStart(2, '0')).join(':');
}

function tick({id, remaining, rounds}) {
  if (panel.hidden || id !== sessionId || !Number.isInteger(remaining)) return;
  const left = Math.max(0, Math.min(progress.max, remaining));
  progress.value = progress.max - left;
  byId('time').textContent = byId('compact-time').textContent = clock(left);
  if (Number.isInteger(rounds) && rounds >= 0) {
    const text = rounds.toLocaleString('zh-TW') + ' 次';
    if (byId('rounds').textContent !== text) byId('rounds').textContent = text;
  }
}

function show(data) {
  if (!Number.isSafeInteger(data.id) || data.id <= 0 ||
      !Number.isInteger(data.interval) || data.interval <= 0 ||
      !Number.isInteger(data.remaining) || !Array.isArray(data.rewards)) return;
  const items = data.rewards.filter(r => r && typeof r.label === 'string' &&
    Number.isInteger(r.count) && r.count > 0);
  if (!items.length) return;
  byId('hint').hidden = true;
  byId('items').replaceChildren(...items.map(item => {
    const row = document.createElement('li');
    const amount = document.createElement('strong');
    amount.textContent = '+' + item.count.toLocaleString('zh-TW');
    row.append(item.label, amount);
    return row;
  }));
  progress.max = data.interval;
  const minutes = Math.floor(data.interval / 60);
  const seconds = data.interval % 60;
  byId('frequency').textContent = '每' + (minutes ? ' ' + minutes + ' 分鐘' : '') +
    (seconds ? ' ' + seconds + ' 秒' : '');
  byId('zone').textContent = typeof data.zone === 'string' ? data.zone : '';
  byId('needs').hidden = data.protected !== true;
  if (panel.hidden || sessionId !== data.id) {
    sessionId = data.id;
    resetButton();
    setCompact(false);
    panel.hidden = false;
  }
  tick(data);
}

toggle.addEventListener('click', () => setCompact(!byId('details').hidden));
stopButton.addEventListener('click', requestStop);
document.addEventListener('keydown', event => {
  if (event.key === 'Escape' && !event.repeat) requestStop();
});
window.addEventListener('message', ({data}) => {
  switch (data?.type) {
    case 'afkHint': {
      const inVehicle = data.state === 'vehicle';
      byId('hint').hidden = !panel.hidden || !(inVehicle || data.state === 'enter');
      byId('enter').hidden = inVehicle;
      byId('instruction').textContent = inVehicle ? '請先下車再開始掛機' : '開始掛機';
      break;
    }
    case 'showAFK': show(data); break;
    case 'updateAFKTime': tick(data); break;
    case 'hideAFK':
      if (data.id !== sessionId) return;
      sessionId = undefined;
      panel.hidden = true;
      resetButton();
      break;
  }
});

// FiveM can load the web view before the client registers its callbacks.
function ready() {
  post('ready').catch(() => {
    if (++readyAttempts < 4) setTimeout(ready, 500);
  });
}
if (typeof GetParentResourceName === 'function') ready();
