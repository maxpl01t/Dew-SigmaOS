// Minimal Chrome DevTools Protocol clients (zero dependencies, Node >= 22 for global WebSocket).
//   connectPipe(child)  — CDP over --remote-debugging-pipe (fds 3/4 of a spawned Chrome/CEF)
//   connectPort(port)   — CDP over ws://127.0.0.1:<port> (--remote-debugging-port)
// Both return {send(method, params, sessionId), on(event, fn), waitFor(event, pred, timeout), close()}.
import {spawn} from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

function makeClient(write) {
  let id = 0;
  const pending = new Map();
  const listeners = new Map();
  const client = {
    send(method, params = {}, sessionId) {
      const i = ++id;
      const msg = {id: i, method, params};
      if (sessionId) msg.sessionId = sessionId;
      write(JSON.stringify(msg));
      return new Promise((resolve, reject) => pending.set(i, {resolve, reject, method}));
    },
    on(event, fn) {
      if (!listeners.has(event)) listeners.set(event, new Set());
      listeners.get(event).add(fn);
      return () => listeners.get(event).delete(fn);
    },
    waitFor(event, pred = () => true, timeout = 10000) {
      return new Promise((resolve, reject) => {
        const t = setTimeout(() => { off(); reject(new Error(`timeout waiting for ${event}`)); }, timeout);
        const off = client.on(event, (params, sessionId) => {
          if (pred(params, sessionId)) { clearTimeout(t); off(); resolve(params); }
        });
      });
    },
    dispatch(raw) {
      let msg;
      try { msg = JSON.parse(raw); } catch { return; }
      if (msg.id && pending.has(msg.id)) {
        const p = pending.get(msg.id);
        pending.delete(msg.id);
        if (msg.error) p.reject(new Error(`${p.method}: ${msg.error.message}${msg.error.data ? ' ' + msg.error.data : ''}`));
        else p.resolve(msg.result);
      } else if (msg.method) {
        for (const fn of listeners.get(msg.method) || []) fn(msg.params, msg.sessionId);
        for (const fn of listeners.get('*') || []) fn(msg);
      }
    },
    failAll(err) { for (const p of pending.values()) p.reject(err); pending.clear(); },
  };
  return client;
}

export function connectPipe(child) {
  const out = child.stdio[3];
  const inp = child.stdio[4];
  const client = makeClient((s) => out.write(s + '\0'));
  let buf = '';
  inp.on('data', (chunk) => {
    buf += chunk.toString('utf8');
    let i;
    while ((i = buf.indexOf('\0')) >= 0) { const m = buf.slice(0, i); buf = buf.slice(i + 1); client.dispatch(m); }
  });
  child.on('exit', () => client.failAll(new Error('browser exited')));
  client.close = () => { try { out.end(); } catch {} };
  return client;
}

export async function connectPort(port, host = '127.0.0.1') {
  const v = await (await fetch(`http://${host}:${port}/json/version`)).json();
  return connectWs(v.webSocketDebuggerUrl);
}

export function connectWs(url) {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(url);
    const client = makeClient((s) => ws.send(s));
    ws.onmessage = (m) => client.dispatch(typeof m.data === 'string' ? m.data : Buffer.from(m.data).toString('utf8'));
    ws.onerror = (e) => reject(e.error || new Error('websocket error'));
    ws.onclose = () => client.failAll(new Error('websocket closed'));
    ws.onopen = () => { client.close = () => ws.close(); resolve(client); };
  });
}

export const CHROME_CANDIDATES = [
  process.env.CHROME_BIN,
  '/Applications/Google Chrome for Testing.app/Contents/MacOS/Google Chrome for Testing',
  '/Applications/Chromium.app/Contents/MacOS/Chromium',
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
].filter(Boolean);

// Launches a throwaway headless Chrome with a private profile, connected over a pipe.
export async function launchChrome({args = [], headless = true, binary} = {}) {
  const bin = binary || CHROME_CANDIDATES.find((p) => fs.existsSync(p));
  if (!bin) throw new Error('no Chrome/Chromium binary found (set CHROME_BIN)');
  const userDataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'dew-e2e-chrome-'));
  const argv = [
    '--remote-debugging-pipe', `--user-data-dir=${userDataDir}`, '--no-first-run', '--no-default-browser-check',
    '--disable-background-networking', '--disable-sync', '--use-mock-keychain', '--password-store=basic',
    '--disable-features=MediaRouter,OptimizationHints', '--enable-unsafe-extension-debugging',
    ...(headless ? ['--headless=new'] : []), ...args, 'about:blank',
  ];
  const child = spawn(bin, argv, {stdio: ['ignore', 'ignore', 'pipe', 'pipe', 'pipe']});
  let stderr = '';
  child.stdio[2].on('data', (d) => { stderr += d; if (stderr.length > 200000) stderr = stderr.slice(-100000); });
  const cdp = connectPipe(child);
  const version = await cdp.send('Browser.getVersion');
  return {
    child, cdp, version, userDataDir, binary: bin, stderr: () => stderr,
    async close() {
      try { await Promise.race([cdp.send('Browser.close'), new Promise((r) => setTimeout(r, 3000))]); } catch {}
      if (child.exitCode === null) child.kill('SIGKILL');
      await new Promise((r) => setTimeout(r, 300));
      try { fs.rmSync(userDataDir, {recursive: true, force: true, maxRetries: 5, retryDelay: 200}); } catch {}
    },
  };
}

// Page helper bound to one flattened target session.
export async function openPage(cdp, url, {newWindow = false} = {}) {
  const {targetId} = await cdp.send('Target.createTarget', {url: 'about:blank', newWindow});
  const {sessionId} = await cdp.send('Target.attachToTarget', {targetId, flatten: true});
  await cdp.send('Page.enable', {}, sessionId);
  await cdp.send('Runtime.enable', {}, sessionId);
  const page = pageAPI(cdp, targetId, sessionId);
  if (url) await page.goto(url);
  return page;
}

export function pageAPI(cdp, targetId, sessionId) {
  const page = {
    targetId, sessionId,
    send: (m, p) => cdp.send(m, p, sessionId),
    async goto(url, {waitReady = true, timeout = 15000} = {}) {
      const r = await cdp.send('Page.navigate', {url}, sessionId);
      if (r.errorText) return r;
      if (waitReady) await page.waitFor('window.__ready === true', timeout).catch(() => {});
      return r;
    },
    async eval(expression, {userGesture = false, awaitPromise = true, timeout = 15000} = {}) {
      const r = await Promise.race([
        cdp.send('Runtime.evaluate', {expression, returnByValue: true, awaitPromise, userGesture}, sessionId),
        new Promise((_, rej) => setTimeout(() => rej(new Error('eval timeout: ' + expression.slice(0, 80))), timeout)),
      ]);
      if (r.exceptionDetails) throw new Error('JS exception: ' + (r.exceptionDetails.exception?.description || r.exceptionDetails.text));
      return r.result.value;
    },
    async waitFor(expression, timeout = 10000, interval = 100) {
      const until = Date.now() + timeout;
      let last;
      while (Date.now() < until) {
        try { last = await page.eval(expression, {timeout: Math.max(1000, until - Date.now())}); if (last) return last; } catch (e) { last = e.message; }
        await new Promise((r) => setTimeout(r, interval));
      }
      throw new Error(`waitFor timeout: ${expression} (last=${JSON.stringify(last)})`);
    },
    result: () => page.eval('window.__result'),
    async click(selector, {modifiers = 0, button = 'left'} = {}) {
      const r = await page.eval(`F.rect(${JSON.stringify(selector)})`);
      if (!r) throw new Error('no element ' + selector);
      const base = {x: r.cx, y: r.cy, modifiers, button, clickCount: 1};
      await cdp.send('Input.dispatchMouseEvent', {type: 'mouseMoved', ...base, button: 'none'}, sessionId);
      await cdp.send('Input.dispatchMouseEvent', {type: 'mousePressed', ...base}, sessionId);
      await cdp.send('Input.dispatchMouseEvent', {type: 'mouseReleased', ...base}, sessionId);
      return r;
    },
    close: () => cdp.send('Target.closeTarget', {targetId}),
  };
  return page;
}

export async function startFixtureServer(repoRoot) {
  const portFile = path.join(os.tmpdir(), `dew-fx-${process.pid}-${Date.now()}.json`);
  const child = spawn(process.execPath, [path.join(repoRoot, 'scripts', 'fixture-server.mjs'), '--port-file', portFile, '--quiet', '--parent-pid', String(process.pid)], {stdio: ['ignore', 'ignore', 'inherit']});
  const until = Date.now() + 10000;
  while (Date.now() < until) {
    if (fs.existsSync(portFile)) {
      const info = JSON.parse(fs.readFileSync(portFile, 'utf8'));
      fs.rmSync(portFile, {force: true});
      return {...info, child, stop: () => child.kill('SIGTERM')};
    }
    await new Promise((r) => setTimeout(r, 50));
  }
  child.kill();
  throw new Error('fixture server did not start');
}
