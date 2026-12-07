// Mock of SigmaOS's export route as the mock Dew server's /v1/me/sigmaos and /v1/me/import/sigmaos/cloud
// (account.mjs) use it: what it answers for an address, and the short-lived session links it hands out, under
// /mock-api/__sigmaos. The signing is Dew's server's (tested there); the app never sees
// it. E2E runs never reach the real SigmaOS server.
//
//   GET /__sigmaos/files/dumps/<id>   a session link it handed out (10 minutes, one use)
//
// Controls (under /mock-api):
//   POST /__mock/sigmaos-account {email, id?, name?, pictureUrl?, signInMethod?, lastUsed?, dump?}: a SigmaOS account
//        the route knows (`dump`: a SigmaOS dump object; its `properties.time` is the session's time)
//   POST /__mock/sigmaos-export {configured}: whether Dew's server has the route set up (default yes; the real
//        server's env vars default to unset)
//   POST /__mock/sigmaos-down {down} (account.mjs) also makes the route unreachable
import crypto from 'node:crypto';

/// The route's answer for `email` (null while SigmaOS is down).
export function exportAccount(ctx, email, session) {
  const {state} = ctx;
  if (state.sigmaosDown) return null;
  const account = state.sigmaosAccounts.get(String(email).toLowerCase());
  if (!account) return {exists: false};
  let link = null;
  if (session && account.dump) {
    const key = crypto.randomBytes(24).toString('hex');
    state.sigmaosDumpLinks.set(key, {dump: account.dump, expiresAt: Date.now() + 10 * 60_000});
    link = {url: `${ctx.origin()}/mock-api/__sigmaos/files/dumps/${key}`, time: account.dump.properties.time,
            expiresAt: Math.floor(Date.now() / 1000) + 600};
  }
  const method = account.signInMethod ?? 'email';
  const lastUsed = account.lastUsed ? {at: account.lastUsed.at} : null;
  const lastSession = account.dump ? {time: account.dump.properties.time} : null;
  // A check gets only whether it proved the address and when it was last used; the account itself only with a session.
  if (!session) return {exists: true, emailProven: method === 'email', lastUsed, lastSession};
  return {exists: true, id: account.id || `L-${email}`, name: account.name || '', pictureUrl: account.pictureUrl || null,
          signInMethod: method, emailProven: method === 'email', lastUsed, lastSession, session: link};
}

export function createSigmaOSRoutes(ctx) {
  const {sendJSON, state} = ctx;

  return async function route(r) {
    const {req, res, path, mount} = r;
    if (mount !== 'api') return false;
    const m = req.method;
    if (m === 'POST' && path === '/__mock/sigmaos-account') {
      const b = r.json() || {};
      state.sigmaosAccounts.set(String(b.email || '').toLowerCase(), b);
      return sendJSON(res, 200, {ok: true});
    }
    if (m === 'POST' && path === '/__mock/sigmaos-export') {
      state.sigmaosExportOff = !(r.json() || {}).configured;
      return sendJSON(res, 200, {ok: true});
    }
    const download = /^\/__sigmaos\/files\/dumps\/([0-9a-f]+)$/.exec(path);
    if (m === 'GET' && download) {
      const link = state.sigmaosDumpLinks.get(download[1]);
      state.sigmaosDumpLinks.delete(download[1]);
      if (!link || link.expiresAt < Date.now()) return sendJSON(res, 404, {error: 'expired'});
      return sendJSON(res, 200, link.dump);
    }
    return false;
  };
}
