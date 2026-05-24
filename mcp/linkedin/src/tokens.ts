// Token persistence and refresh.
// Stores in ${PLUGIN_DATA}/tokens.json (fallback to userConfig values on first run).
// LinkedIn token lifetimes (per Microsoft Learn, 2026): 60d access, 365d refresh,
// refresh TTL is anchored to initial auth and does not roll on refresh.

import { readFileSync, writeFileSync, existsSync, chmodSync } from "node:fs";
import { join } from "node:path";
import { PluginEnv, TOKEN_STORE_FILE } from "./config.js";

export interface TokenState {
  access_token: string;
  refresh_token: string;
  expires_at: string; // ISO8601
  person_urn?: string;
  obtained_at: string; // ISO8601
}

export function tokenFilePath(env: PluginEnv): string {
  return join(env.pluginDataDir, TOKEN_STORE_FILE);
}

export function readTokens(env: PluginEnv): TokenState | null {
  const path = tokenFilePath(env);
  if (existsSync(path)) {
    try {
      return JSON.parse(readFileSync(path, "utf-8")) as TokenState;
    } catch {
      // fall through to env bootstrap
    }
  }
  if (env.accessToken && env.refreshToken && env.tokenExpiresAt) {
    return {
      access_token: env.accessToken,
      refresh_token: env.refreshToken,
      expires_at: env.tokenExpiresAt,
      person_urn: env.personUrn,
      obtained_at: new Date().toISOString(),
    };
  }
  return null;
}

export function writeTokens(env: PluginEnv, t: TokenState): void {
  const path = tokenFilePath(env);
  writeFileSync(path, JSON.stringify(t, null, 2));
  chmodSync(path, 0o600);
}

export function isExpiringSoon(t: TokenState, windowDays = 7): boolean {
  const expiresMs = new Date(t.expires_at).getTime();
  const windowMs = windowDays * 24 * 3600 * 1000;
  return expiresMs - Date.now() < windowMs;
}

export async function refreshAccessToken(env: PluginEnv, t: TokenState): Promise<TokenState> {
  const body = new URLSearchParams({
    grant_type: "refresh_token",
    refresh_token: t.refresh_token,
    client_id: env.clientId,
    client_secret: env.clientSecret,
  });
  const res = await fetch("https://www.linkedin.com/oauth/v2/accessToken", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body,
  });
  if (!res.ok) {
    throw new Error(`token refresh failed: ${res.status} ${await res.text()}`);
  }
  const j = (await res.json()) as {
    access_token: string;
    expires_in: number;
    refresh_token?: string;
    refresh_token_expires_in?: number;
  };
  const next: TokenState = {
    access_token: j.access_token,
    // Per LinkedIn: refresh_token may or may not be returned. Reuse old if missing.
    refresh_token: j.refresh_token || t.refresh_token,
    expires_at: new Date(Date.now() + j.expires_in * 1000).toISOString(),
    person_urn: t.person_urn,
    obtained_at: new Date().toISOString(),
  };
  writeTokens(env, next);
  return next;
}

export async function ensureFreshToken(env: PluginEnv): Promise<TokenState> {
  const t = readTokens(env);
  if (!t) {
    throw new Error("no tokens — run /linkedin-growth:init to authenticate");
  }
  if (isExpiringSoon(t)) {
    return await refreshAccessToken(env, t);
  }
  return t;
}
