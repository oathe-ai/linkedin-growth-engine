// Rate-limit accounting against LinkedIn's w_member_social per-member quota.
// Per Microsoft Learn (2026): 150 req/member/day, 100k req/app/day.
// We cap at 100/member/day to leave headroom for retries + small writes.

import { readFileSync, writeFileSync, existsSync } from "node:fs";
import { join } from "node:path";
import { PluginEnv } from "./config.js";

const DEFAULT_DAILY_CAP = 100;

interface RateLimitState {
  date: string; // YYYY-MM-DD UTC
  count: number;
}

function rateLimitPath(env: PluginEnv): string {
  return join(env.pluginDataDir, "rate-limits.json");
}

function todayUTC(): string {
  return new Date().toISOString().slice(0, 10);
}

function readState(env: PluginEnv): RateLimitState {
  const p = rateLimitPath(env);
  if (existsSync(p)) {
    try {
      const s = JSON.parse(readFileSync(p, "utf-8")) as RateLimitState;
      if (s.date === todayUTC()) return s;
    } catch {}
  }
  return { date: todayUTC(), count: 0 };
}

function writeState(env: PluginEnv, s: RateLimitState): void {
  writeFileSync(rateLimitPath(env), JSON.stringify(s, null, 2));
}

export function checkRateLimit(env: PluginEnv): { count: number; cap: number; ok: boolean } {
  const s = readState(env);
  return { count: s.count, cap: DEFAULT_DAILY_CAP, ok: s.count < DEFAULT_DAILY_CAP };
}

export function recordRequest(env: PluginEnv): void {
  const s = readState(env);
  s.count += 1;
  writeState(env, s);
}

export function assertHeadroom(env: PluginEnv): void {
  const { ok, count, cap } = checkRateLimit(env);
  if (!ok) {
    throw new Error(`rate limit reached for today (${count}/${cap}). Resets at 00:00 UTC.`);
  }
}
