// Reads plugin env (set by Claude Code from userConfig substitutions in .mcp.json).
// Never writes to env directly — token persistence is a TODO documented inline.

import { existsSync, mkdirSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

export interface PluginEnv {
  clientId: string;
  clientSecret: string;
  redirectUri: string;
  accessToken?: string;
  refreshToken?: string;
  tokenExpiresAt?: string;
  personUrn?: string;
  pluginDataDir: string;
}

export function loadEnv(): PluginEnv {
  const required = (key: string): string => {
    const v = process.env[key];
    if (!v) throw new Error(`missing required env: ${key} (declared in plugin.json userConfig)`);
    return v;
  };
  const optional = (key: string): string | undefined => process.env[key] || undefined;

  const pluginDataDir =
    process.env.PLUGIN_DATA ||
    join(homedir(), ".claude", "plugins", "data", "linkedin-growth");

  if (!existsSync(pluginDataDir)) mkdirSync(pluginDataDir, { recursive: true });

  return {
    clientId: required("LINKEDIN_CLIENT_ID"),
    clientSecret: required("LINKEDIN_CLIENT_SECRET"),
    redirectUri: required("LINKEDIN_REDIRECT_URI"),
    accessToken: optional("LINKEDIN_ACCESS_TOKEN"),
    refreshToken: optional("LINKEDIN_REFRESH_TOKEN"),
    tokenExpiresAt: optional("LINKEDIN_TOKEN_EXPIRES_AT"),
    personUrn: optional("LINKEDIN_PERSON_URN"),
    pluginDataDir,
  };
}

// Token state writeback — Claude Code does not currently support writing back to
// userConfig from an MCP server. Until that lands, the MCP server persists tokens
// to a local file inside pluginDataDir and reads from there on next start.
// Plugin.json env still substitutes from userConfig for initial bootstrap.
export const TOKEN_STORE_FILE = "tokens.json";
