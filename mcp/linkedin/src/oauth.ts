// OAuth begin/complete using a localhost listener.
// linkedin_oauth_begin: returns auth URL + starts a one-shot HTTP server on
// the redirect_uri's port. The handler captures ?code= and exchanges for tokens.
// linkedin_oauth_complete: explicit cancel/cleanup; in normal flow the listener
// auto-closes after exchanging the code.

import { createServer, Server } from "node:http";
import { randomBytes } from "node:crypto";
import { URL } from "node:url";
import { PluginEnv } from "./config.js";
import { writeTokens, TokenState } from "./tokens.js";

const SCOPES = ["openid", "profile", "email", "w_member_social"];

let pendingServer: Server | null = null;
let pendingState: string | null = null;
let pendingResolve: ((t: TokenState) => void) | null = null;
let pendingReject: ((e: Error) => void) | null = null;

export function buildAuthUrl(env: PluginEnv, state: string): string {
  const u = new URL("https://www.linkedin.com/oauth/v2/authorization");
  u.searchParams.set("response_type", "code");
  u.searchParams.set("client_id", env.clientId);
  u.searchParams.set("redirect_uri", env.redirectUri);
  u.searchParams.set("scope", SCOPES.join(" "));
  u.searchParams.set("state", state);
  return u.toString();
}

async function exchangeCodeForTokens(env: PluginEnv, code: string): Promise<TokenState> {
  const body = new URLSearchParams({
    grant_type: "authorization_code",
    code,
    redirect_uri: env.redirectUri,
    client_id: env.clientId,
    client_secret: env.clientSecret,
  });
  const res = await fetch("https://www.linkedin.com/oauth/v2/accessToken", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body,
  });
  if (!res.ok) {
    throw new Error(`token exchange failed: ${res.status} ${await res.text()}`);
  }
  const j = (await res.json()) as {
    access_token: string;
    expires_in: number;
    refresh_token: string;
    refresh_token_expires_in: number;
  };
  const tokens: TokenState = {
    access_token: j.access_token,
    refresh_token: j.refresh_token,
    expires_at: new Date(Date.now() + j.expires_in * 1000).toISOString(),
    obtained_at: new Date().toISOString(),
  };
  writeTokens(env, tokens);
  return tokens;
}

export interface OAuthBeginResult {
  auth_url: string;
  redirect_uri: string;
  state: string;
  message: string;
}

export function oauthBegin(env: PluginEnv): OAuthBeginResult {
  if (pendingServer) {
    cleanupListener();
  }
  pendingState = randomBytes(16).toString("hex");
  const port = new URL(env.redirectUri).port || "8765";
  const callbackPath = new URL(env.redirectUri).pathname || "/callback";

  pendingServer = createServer(async (req: import("node:http").IncomingMessage, res: import("node:http").ServerResponse) => {
    if (!req.url) return;
    const reqUrl = new URL(req.url, env.redirectUri);
    if (reqUrl.pathname !== callbackPath) {
      res.statusCode = 404;
      res.end("not found");
      return;
    }
    const code = reqUrl.searchParams.get("code");
    const state = reqUrl.searchParams.get("state");
    const error = reqUrl.searchParams.get("error");

    if (error) {
      res.statusCode = 400;
      res.end(`LinkedIn returned error: ${error}. Close this tab and retry /linkedin-growth:init.`);
      pendingReject?.(new Error(`oauth error: ${error}`));
      cleanupListener();
      return;
    }
    if (!code || state !== pendingState) {
      res.statusCode = 400;
      res.end("invalid state or missing code");
      pendingReject?.(new Error("invalid oauth callback"));
      cleanupListener();
      return;
    }
    try {
      const tokens = await exchangeCodeForTokens(env, code);
      res.setHeader("Content-Type", "text/html");
      res.end(`<html><body style="font-family:system-ui;padding:48px">
        <h2>LinkedIn connected.</h2>
        <p>You can close this tab and return to Claude Code.</p>
        </body></html>`);
      pendingResolve?.(tokens);
    } catch (e) {
      res.statusCode = 500;
      res.end(`token exchange failed: ${(e as Error).message}`);
      pendingReject?.(e as Error);
    } finally {
      cleanupListener();
    }
  });
  pendingServer.listen(parseInt(port, 10));

  return {
    auth_url: buildAuthUrl(env, pendingState),
    redirect_uri: env.redirectUri,
    state: pendingState,
    message: `Open the auth URL in your browser. After approving, you will be redirected to ${env.redirectUri}; the local listener will exchange the code and save your tokens. Listener is live until callback or 5 min timeout.`,
  };
}

export function awaitOAuthCompletion(timeoutMs = 5 * 60 * 1000): Promise<TokenState> {
  return new Promise<TokenState>((resolve, reject) => {
    pendingResolve = resolve;
    pendingReject = reject;
    const timer = setTimeout(() => {
      if (pendingServer) {
        const r = pendingReject;
        cleanupListener();
        r?.(new Error("oauth timeout (5 min)"));
      }
    }, timeoutMs);
    // Best-effort: don't keep event loop alive solely for the timer.
    if (typeof timer === "object" && timer !== null && "unref" in timer) {
      (timer as { unref: () => void }).unref();
    }
  });
}

function cleanupListener(): void {
  pendingServer?.close();
  pendingServer = null;
  pendingState = null;
  pendingResolve = null;
  pendingReject = null;
}
