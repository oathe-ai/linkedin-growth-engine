// Post creation against /rest/posts (current endpoint, NOT legacy /v2/ugcPosts).
// Text, single-image, multi-image variants supported.
// References:
// - https://learn.microsoft.com/en-us/linkedin/marketing/community-management/shares/posts-api
// - https://learn.microsoft.com/en-us/linkedin/marketing/community-management/shares/images-api

import { readFileSync } from "node:fs";
import { PluginEnv } from "./config.js";
import { ensureFreshToken } from "./tokens.js";
import { assertHeadroom, recordRequest } from "./rate-limit.js";

const LI_VERSION = "202504";
const COMMON_HEADERS = {
  "LinkedIn-Version": LI_VERSION,
  "X-Restli-Protocol-Version": "2.0.0",
};

export interface PostResult {
  post_urn: string;
  post_url: string;
  http_status: number;
}

async function authedFetch(env: PluginEnv, url: string, init: RequestInit): Promise<Response> {
  assertHeadroom(env);
  const t = await ensureFreshToken(env);
  const headers = {
    ...COMMON_HEADERS,
    Authorization: `Bearer ${t.access_token}`,
    ...(init.headers || {}),
  };
  const res = await fetch(url, { ...init, headers });
  recordRequest(env);
  return res;
}

function postUrlFromUrn(urn: string): string {
  // urn:li:share:XXXXXXXX -> https://www.linkedin.com/feed/update/urn%3Ali%3Ashare%3AXXXXXXXX/
  return `https://www.linkedin.com/feed/update/${encodeURIComponent(urn)}/`;
}

export async function whoami(env: PluginEnv): Promise<{
  person_urn: string;
  name: string;
  email?: string;
}> {
  const t = await ensureFreshToken(env);
  const res = await fetch("https://api.linkedin.com/v2/userinfo", {
    headers: { Authorization: `Bearer ${t.access_token}` },
  });
  if (!res.ok) {
    throw new Error(`whoami failed: ${res.status} ${await res.text()}`);
  }
  const j = (await res.json()) as { sub: string; name: string; email?: string };
  return { person_urn: `urn:li:person:${j.sub}`, name: j.name, email: j.email };
}

export async function postText(
  env: PluginEnv,
  args: { text: string; visibility?: "PUBLIC" | "CONNECTIONS" }
): Promise<PostResult> {
  const t = await ensureFreshToken(env);
  if (!t.person_urn) {
    const me = await whoami(env);
    t.person_urn = me.person_urn;
  }
  const body = {
    author: t.person_urn,
    commentary: args.text,
    visibility: args.visibility || "PUBLIC",
    distribution: {
      feedDistribution: "MAIN_FEED",
      targetEntities: [],
      thirdPartyDistributionChannels: [],
    },
    lifecycleState: "PUBLISHED",
    isReshareDisabledByAuthor: false,
  };
  const res = await authedFetch(env, "https://api.linkedin.com/rest/posts", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  if (res.status !== 201) {
    throw new Error(`post failed: ${res.status} ${await res.text()}`);
  }
  const urn = res.headers.get("x-restli-id") || res.headers.get("x-linkedin-id") || "";
  return { post_urn: urn, post_url: postUrlFromUrn(urn), http_status: res.status };
}

interface ImageUploadResult {
  imageUrn: string;
}

async function uploadImage(env: PluginEnv, filePath: string): Promise<ImageUploadResult> {
  const t = await ensureFreshToken(env);
  if (!t.person_urn) {
    const me = await whoami(env);
    t.person_urn = me.person_urn;
  }
  // 1. initializeUpload
  const initRes = await authedFetch(
    env,
    "https://api.linkedin.com/rest/images?action=initializeUpload",
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ initializeUploadRequest: { owner: t.person_urn } }),
    }
  );
  if (!initRes.ok) {
    throw new Error(`image init failed: ${initRes.status} ${await initRes.text()}`);
  }
  const init = (await initRes.json()) as {
    value: { uploadUrl: string; image: string };
  };
  // 2. PUT binary
  const file = readFileSync(filePath);
  const putRes = await fetch(init.value.uploadUrl, {
    method: "PUT",
    headers: {
      "Content-Type": "application/octet-stream",
      Authorization: `Bearer ${t.access_token}`,
    },
    body: file,
  });
  if (!putRes.ok) {
    throw new Error(`image upload failed: ${putRes.status} ${await putRes.text()}`);
  }
  return { imageUrn: init.value.image };
}

export async function postSingleImage(
  env: PluginEnv,
  args: {
    text: string;
    image_path: string;
    image_alt_text?: string;
    visibility?: "PUBLIC" | "CONNECTIONS";
  }
): Promise<PostResult> {
  const t = await ensureFreshToken(env);
  if (!t.person_urn) {
    const me = await whoami(env);
    t.person_urn = me.person_urn;
  }
  const { imageUrn } = await uploadImage(env, args.image_path);
  const body = {
    author: t.person_urn,
    commentary: args.text,
    visibility: args.visibility || "PUBLIC",
    distribution: {
      feedDistribution: "MAIN_FEED",
      targetEntities: [],
      thirdPartyDistributionChannels: [],
    },
    content: {
      media: { id: imageUrn, altText: args.image_alt_text || "" },
    },
    lifecycleState: "PUBLISHED",
    isReshareDisabledByAuthor: false,
  };
  const res = await authedFetch(env, "https://api.linkedin.com/rest/posts", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  if (res.status !== 201) {
    throw new Error(`post failed: ${res.status} ${await res.text()}`);
  }
  const urn = res.headers.get("x-restli-id") || "";
  return { post_urn: urn, post_url: postUrlFromUrn(urn), http_status: res.status };
}

export async function postMultiImage(
  env: PluginEnv,
  args: {
    text: string;
    images: { path: string; alt_text?: string }[];
    visibility?: "PUBLIC" | "CONNECTIONS";
  }
): Promise<PostResult> {
  if (args.images.length < 2 || args.images.length > 9) {
    throw new Error("multi-image post requires 2–9 images");
  }
  const t = await ensureFreshToken(env);
  if (!t.person_urn) {
    const me = await whoami(env);
    t.person_urn = me.person_urn;
  }
  const uploads = await Promise.all(args.images.map((img) => uploadImage(env, img.path)));
  const body = {
    author: t.person_urn,
    commentary: args.text,
    visibility: args.visibility || "PUBLIC",
    distribution: {
      feedDistribution: "MAIN_FEED",
      targetEntities: [],
      thirdPartyDistributionChannels: [],
    },
    content: {
      multiImage: {
        images: uploads.map((u, i) => ({
          id: u.imageUrn,
          altText: args.images[i].alt_text || "",
        })),
      },
    },
    lifecycleState: "PUBLISHED",
    isReshareDisabledByAuthor: false,
  };
  const res = await authedFetch(env, "https://api.linkedin.com/rest/posts", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  if (res.status !== 201) {
    throw new Error(`post failed: ${res.status} ${await res.text()}`);
  }
  const urn = res.headers.get("x-restli-id") || "";
  return { post_urn: urn, post_url: postUrlFromUrn(urn), http_status: res.status };
}
