const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { runInNewContext } = require('node:vm');

const asset = name => readFileSync(join(__dirname, '..', 'html', name), 'utf8');
const open = {
  type: 'showAFK', id: 7, zone: '協會｜掛機區', remaining: 1799, interval: 1800,
  rounds: 0, protected: true, rewards: [{label: '掛機點數', count: 5}]
};

function element() {
  const target = new EventTarget();
  return Object.assign(target, {
    classList: { toggle(name, value) { target[name] = value; } },
    setAttribute(key, value) { target[key] = value; },
    replaceChildren(...nodes) { this.children = nodes; },
    append(...nodes) { this.children = nodes; },
    emit(type, fields) { this.dispatchEvent(Object.assign(new Event(type), fields)); }
  });
}

function setup(reply = () => ({ok: true})) {
  const window = element();
  const document = element();
  const nodes = {};
  for (const [tag, id] of asset('index.html').matchAll(/<[^>]*?\bid="([^"]+)"[^>]*>/g)) {
    nodes[id] = Object.assign(element(), {hidden: /\bhidden\b/.test(tag)});
  }
  document.getElementById = id => nodes[id];
  document.createElement = element;
  const calls = [];
  const bodies = [];
  const timers = new Set();
  runInNewContext(asset('script.js'), {
    window, document,
    GetParentResourceName: () => 'test_afk',
    async fetch(url, options) {
      assert.equal(options.method, 'POST');
      bodies.push(JSON.parse(options.body));
      assert.ok(url.startsWith('https://test_afk/'));
      const action = url.split('/').pop();
      calls.push(action);
      return reply(action);
    },
    setTimeout(fn) { timers.add(fn); return fn; },
    clearTimeout(fn) { timers.delete(fn); }
  });
  return {
    nodes, calls, bodies, send: data => window.emit('message', {data}),
    esc: repeat => document.emit('keydown', {key: 'Escape', repeat}),
    tick() { for (const fn of [...timers]) { timers.delete(fn); fn(); } }
  };
}

test('the zone hint never overlaps the open panel and hides the key in vehicles', () => {
  const {nodes, send} = setup();
  send({type: 'afkHint', state: 'vehicle'});
  assert.equal(nodes.hint.hidden, false);
  assert.equal(nodes.enter.hidden, true);
  send({type: 'afkHint', state: 'enter'});
  assert.equal(nodes.enter.hidden, false);
  send(open);
  assert.equal(nodes.hint.hidden, true);
  send({type: 'afkHint', state: 'enter'});
  assert.equal(nodes.hint.hidden, true);
});

test('only a valid initial snapshot opens the panel', () => {
  const {nodes, send, esc, calls} = setup();
  esc();
  send(null);
  send({...open, rewards: []});
  send({...open, interval: 0});
  send({type: 'updateAFKTime', remaining: 7});
  assert.equal(nodes.panel.hidden, true);
  assert.deepEqual(calls, ['ready']);
  send(open);
  assert.equal(nodes.panel.hidden, false);
  assert.equal(nodes.time.textContent, '29:59');
  assert.equal(nodes.progress.max, 1800);
  assert.equal(nodes.progress.value, 1);
  assert.equal(nodes.needs.hidden, false);
  assert.equal(nodes.zone.textContent, open.zone);
});

test('compact mode stays in sync, zero does not claim or invent a reward', () => {
  const {nodes, send, calls} = setup();
  send(open);
  nodes.toggle.emit('click');
  assert.equal(nodes.details.hidden, true);
  assert.equal(nodes.toggle['aria-expanded'], 'false');
  send({type: 'updateAFKTime', id: 7, remaining: -1, rounds: 0});
  assert.equal(nodes['compact-time'].textContent, '00:00');
  assert.equal(nodes.progress.value, 1800);
  assert.equal(nodes.rounds.textContent, '0 次');
  send({type: 'updateAFKTime', id: 7, remaining: 1800, rounds: 1});
  nodes.toggle.emit('click');
  assert.equal(nodes.time.textContent, '30:00');
  assert.equal(nodes.progress.value, 0);
  assert.equal(nodes.rounds.textContent, '1 次');
  assert.deepEqual(calls, ['ready']);
});

test('custom labels stay text and status changes do not reopen a collapsed panel', () => {
  const {nodes, send} = setup();
  send(open);
  nodes.toggle.emit('click');
  send({...open, protected: false, interval: 90, remaining: 89, rewards: [
    {label: '<i>points</i>', count: 12}, {label: 'bonus', count: 1}
  ]});
  assert.equal(nodes.needs.hidden, true);
  assert.equal(nodes.frequency.textContent, '每 1 分鐘 30 秒');
  assert.equal(nodes.items.children.length, 2);
  assert.equal(nodes.items.children[0].children[0], '<i>points</i>');
  assert.equal(nodes.items.children[1].children[1].textContent, '+1');
  assert.equal(nodes.details.hidden, true);
  assert.equal(nodes['compact-time'].textContent, '01:29');
});

test('close is idempotent and a new session starts expanded', () => {
  const {nodes, calls, send, esc, tick} = setup();
  send(open);
  nodes.toggle.emit('click');
  esc(true);
  assert.deepEqual(calls, ['ready']);
  esc(false);
  nodes.stop.emit('click');
  esc(false);
  assert.equal(nodes.stop.disabled, true);
  send({type: 'hideAFK', id: 7});
  esc(false);
  assert.deepEqual(calls, ['ready', 'stopAFK']);
  assert.equal(nodes.panel.hidden, true);
  send(open);
  tick();
  assert.equal(nodes.stop.disabled, false);
  assert.equal(nodes.details.hidden, false);
  assert.equal(nodes.error.hidden, true);
});

test('a lost close reply allows retry and a late failure cannot disturb a new session', async () => {
  let fail;
  const {nodes, send, calls, tick} = setup(action => action === 'ready' ? {ok:true}
    : new Promise(resolve => { fail = () => resolve({ok:false}); }));
  send(open);
  nodes.stop.emit('click');
  tick();
  assert.equal(nodes.error.hidden, false);
  assert.equal(nodes.stop.disabled, false);
  const lateReply = fail;
  nodes.stop.emit('click');
  lateReply();
  await new Promise(setImmediate);
  assert.equal(nodes.error.hidden, true);
  assert.equal(nodes.stop.disabled, true);
  send({type:'hideAFK', id:7});
  send(open);
  fail();
  await new Promise(setImmediate);
  assert.equal(nodes.error.hidden, true);
  assert.deepEqual(calls, ['ready', 'stopAFK', 'stopAFK']);
});

test('late ticks and closes cannot interrupt another session or change its stop ticket', () => {
  const {nodes, bodies, send, esc} = setup();
  send(open);
  esc(false);
  send({...open, id: 8, remaining: 60});
  send({type:'updateAFKTime', id:7, remaining:0});
  send({type:'hideAFK', id:7});
  assert.equal(nodes.panel.hidden, false);
  assert.equal(nodes.stop.disabled, false);
  assert.equal(nodes.time.textContent, '01:00');
  esc(false);
  assert.deepEqual(bodies, [{}, {id:7}, {id:8}]);
});
