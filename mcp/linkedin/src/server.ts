// LinkedIn MCP server. Exposes typed tools for OAuth, posting, and rate-limit info.
// Started by Claude Code when the linkedin-growth plugin is enabled (.mcp.json).

import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { z } from "zod";
import { loadEnv } from "./config.js";
import { oauthBegin, awaitOAuthCompletion } from "./oauth.js";
import { ensureFreshToken, refreshAccessToken, readTokens } from "./tokens.js";
import { checkRateLimit } from "./rate-limit.js";
import { whoami, postText, postSingleImage, postMultiImage } from "./posts.js";

const env = loadEnv();

const server = new McpServer(
  { name: "linkedin-growth-mcp", version: "0.1.0" },
  { capabilities: { tools: {} } }
);

// The MCP SDK's registerTool generics are too deep to be inferred from our
// Zod schemas (well-known TS2589 with @modelcontextprotocol/sdk ≥1.20).
// Casting to a permissive call signature keeps the runtime behavior identical
// while sidestepping the type-system blowup. Args remain Zod-validated at runtime.
type ToolReg = (
  name: string,
  config: {
    title?: string;
    description?: string;
    inputSchema?: Record<string, z.ZodTypeAny>;
  },
  handler: (args: Record<string, unknown>) => Promise<{
    isError?: boolean;
    content: { type: "text"; text: string }[];
  }>
) => unknown;
const registerTool = server.registerTool.bind(server) as unknown as ToolReg;

const ok = (obj: unknown) => ({
  content: [{ type: "text" as const, text: JSON.stringify(obj, null, 2) }],
});
const fail = (msg: string) => ({
  isError: true,
  content: [{ type: "text" as const, text: msg }],
});

registerTool(
  "linkedin_oauth_begin",
  {
    description:
      "Start LinkedIn OAuth. Returns an authorization URL the user opens in their browser AND starts a one-shot localhost listener on the configured redirect_uri to capture the callback automatically. After the user approves, call linkedin_oauth_complete to wait for token exchange. Use during /linkedin-growth:init.",
    inputSchema: {},
  },
  async () => {
    try {
      return ok(oauthBegin(env));
    } catch (e) {
      return fail((e as Error).message);
    }
  }
);

const OAuthCompleteArgs = z.object({ timeout_ms: z.number().int().positive().optional() });
registerTool(
  "linkedin_oauth_complete",
  {
    description:
      "Wait for the OAuth callback after linkedin_oauth_begin. Resolves when the user finishes the browser approval, or rejects on timeout (default 5 min). Returns the new token state.",
    inputSchema: { timeout_ms: z.number().int().positive().optional() },
  },
  async (raw) => {
    try {
      const { timeout_ms } = OAuthCompleteArgs.parse(raw);
      const t = await awaitOAuthCompletion(timeout_ms ?? 5 * 60 * 1000);
      return ok({ ok: true, expires_at: t.expires_at });
    } catch (e) {
      return fail((e as Error).message);
    }
  }
);

registerTool(
  "linkedin_refresh_token",
  {
    description:
      "Force a token refresh now (normally fires preemptively when expiry < 7 days). Useful after long idle periods or if a 401 is observed.",
    inputSchema: {},
  },
  async () => {
    try {
      const existing = readTokens(env);
      if (!existing) return fail("no tokens — run /linkedin-growth:init first");
      const next = await refreshAccessToken(env, existing);
      return ok({ ok: true, expires_at: next.expires_at });
    } catch (e) {
      return fail((e as Error).message);
    }
  }
);

registerTool(
  "linkedin_whoami",
  {
    description:
      "GET /v2/userinfo. Returns the authenticated user's person_urn (urn:li:person:...), display name, and email if available.",
    inputSchema: {},
  },
  async () => {
    try {
      return ok(await whoami(env));
    } catch (e) {
      return fail((e as Error).message);
    }
  }
);

// Metadata fields (topic, hashtags, draft_id, eval_results_json) are accepted
// as opaque strings so the post-publish hook can log them, but they are NOT
// sent to LinkedIn. eval_results travels as a JSON-encoded string to keep the
// inputSchema simple (Zod record types tickle a SDK deep-instantiation bug).
const PostTextArgs = z.object({
  text: z.string().min(1),
  topic: z.string().optional(),
  topic_family: z.string().optional(),
  hashtags_json: z.string().optional(),
  draft_id: z.string().optional(),
  eval_results_json: z.string().optional(),
  visibility: z.enum(["PUBLIC", "CONNECTIONS"]).optional(),
});
registerTool(
  "linkedin_post_text",
  {
    description:
      "Publish a text-only post to the authenticated user's LinkedIn feed via /rest/posts. Returns post_urn and post_url on success (201). Metadata fields (topic, topic_family, hashtags_json, draft_id, eval_results_json) are recorded by the post-publish hook into learnings.db; they are not transmitted to LinkedIn.",
    inputSchema: PostTextArgs.shape,
  },
  async (raw) => {
    try {
      const args = PostTextArgs.parse(raw);
      await ensureFreshToken(env);
      return ok(await postText(env, { text: args.text, visibility: args.visibility }));
    } catch (e) {
      return fail((e as Error).message);
    }
  }
);

const PostImageArgs = z.object({
  text: z.string().min(1),
  image_path: z.string().min(1),
  image_alt_text: z.string().optional(),
  topic: z.string().optional(),
  topic_family: z.string().optional(),
  hashtags_json: z.string().optional(),
  draft_id: z.string().optional(),
  eval_results_json: z.string().optional(),
  visibility: z.enum(["PUBLIC", "CONNECTIONS"]).optional(),
});
registerTool(
  "linkedin_post_image",
  {
    description:
      "Publish a post with one attached image. The image at image_path is uploaded via /rest/images?action=initializeUpload then referenced in the post body.",
    inputSchema: PostImageArgs.shape,
  },
  async (raw) => {
    try {
      const args = PostImageArgs.parse(raw);
      await ensureFreshToken(env);
      return ok(
        await postSingleImage(env, {
          text: args.text,
          image_path: args.image_path,
          image_alt_text: args.image_alt_text,
          visibility: args.visibility,
        })
      );
    } catch (e) {
      return fail((e as Error).message);
    }
  }
);

const PostMultiImageArgs = z.object({
  text: z.string().min(1),
  images_json: z
    .string()
    .describe(
      'JSON-encoded array of {path: string, alt_text?: string}, length 2-9. Example: [{"path":"/abs/1.png","alt_text":"chart"},{"path":"/abs/2.png"}]'
    ),
  topic: z.string().optional(),
  topic_family: z.string().optional(),
  hashtags_json: z.string().optional(),
  draft_id: z.string().optional(),
  eval_results_json: z.string().optional(),
  visibility: z.enum(["PUBLIC", "CONNECTIONS"]).optional(),
});
registerTool(
  "linkedin_post_multi_image",
  {
    description:
      "Publish a multi-image post (2–9 images). Each image is uploaded then referenced in a multiImage content block. Pass `images_json` as a JSON-encoded array.",
    inputSchema: PostMultiImageArgs.shape,
  },
  async (raw) => {
    try {
      const args = PostMultiImageArgs.parse(raw);
      await ensureFreshToken(env);
      const images = JSON.parse(args.images_json) as { path: string; alt_text?: string }[];
      return ok(
        await postMultiImage(env, {
          text: args.text,
          images,
          visibility: args.visibility,
        })
      );
    } catch (e) {
      return fail((e as Error).message);
    }
  }
);

registerTool(
  "linkedin_check_rate_limit",
  {
    description:
      "Report today's request count against the per-member daily cap. We cap at 100/day, LinkedIn allows 150.",
    inputSchema: {},
  },
  async () => ok(checkRateLimit(env))
);

const transport = new StdioServerTransport();
await server.connect(transport);
