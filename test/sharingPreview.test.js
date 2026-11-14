import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { once } from "node:events";
import { readFile } from "node:fs/promises";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import express from "express";

const root = fileURLToPath(new URL("../", import.meta.url));
const publicUrl = "https://hermancoach.hermanscience.com/";
const title = "Prompt Challenge: How Strong Is Your AI Prompt?";
const description = "Score your original AI prompt and get feedback on role, task, context, and output clarity with the HermanScience Prompt Challenge.";
const imagePath = "/assets/HermanScience-Prompt-Challenge-v1.png";

function checkMetadata(html) {
  const head = html.match(/<head>([\s\S]*?)<\/head>/i)?.[1];
  assert.ok(head, "crawler must receive an HTML head without executing JavaScript");
  assert.ok(head.includes(`<title>${title}</title>`));
  assert.ok(head.includes(`<link rel="canonical" href="${publicUrl}" />`));
  const tags = new Map();
  for (const match of head.matchAll(/<meta (?:name|property)="([^"]+)" content="([^"]*)"\s*\/>/g)) {
    assert.ok(!tags.has(match[1]), `duplicate metadata: ${match[1]}`);
    tags.set(match[1], match[2]);
  }
  for (const key of ["description", "og:description", "twitter:description"]) {
    assert.equal(tags.get(key), description);
  }
  for (const key of ["og:title", "twitter:title"]) assert.equal(tags.get(key), title);
  for (const key of ["og:image", "twitter:image"]) {
    assert.equal(tags.get(key), new URL(imagePath, publicUrl).href);
  }
  assert.equal(tags.get("og:url"), publicUrl);
  assert.equal(tags.get("og:type"), "website");
  assert.equal(tags.get("twitter:card"), "summary_large_image");
  assert.equal(tags.get("og:image:type"), "image/png");
  assert.equal(tags.get("og:image:width"), "1200");
  assert.equal(tags.get("og:image:height"), "627");
  assert.ok(tags.get("og:image:alt"));
  assert.equal(tags.get("og:image:alt"), tags.get("twitter:image:alt"));
}

test("sharing metadata is stable in the initial HTML", async () => {
  checkMetadata(await readFile(path.join(root, "index.html"), "utf8"));
});

test("approved PNG retains its dimensions, size, and original bytes", async () => {
  const png = await readFile(path.join(root, imagePath));
  const provenance = JSON.parse(await readFile(path.join(root, "docs/sharing-preview-provenance.json"), "utf8"));
  assert.equal(png.subarray(0, 8).toString("hex"), "89504e470d0a1a0a");
  assert.equal(png.readUInt32BE(16), 1200);
  assert.equal(png.readUInt32BE(20), 627);
  assert.equal(png.length, 62950);
  assert.ok(png.length < 5 * 1024 * 1024);
  assert.equal(createHash("sha256").update(png).digest("hex"), provenance.pngSha256);
});

test("static preview serves crawler HTML and its PNG without authentication", async (t) => {
  // Mirror the unchanged production static routes, without starting the DB-backed app.
  // This verifies the proposed local assets, not public deployment or LinkedIn's cache.
  const app = express();
  app.use("/assets", express.static(path.join(root, "assets"), { index: false }));
  app.get(["/", "/u/:token"], (_request, response) => response.sendFile(path.join(root, "index.html")));
  const server = app.listen(0, "127.0.0.1");
  t.after(() => new Promise((resolve, reject) => {
    server.close((error) => error ? reject(error) : resolve());
    server.closeAllConnections();
  }));
  await once(server, "listening");
  const localUrl = `http://127.0.0.1:${server.address().port}`;
  for (const route of ["/", "/u/synthetic-private-token"]) {
    const response = await fetch(`${localUrl}${route}`, { headers: { "User-Agent": "LinkedInBot/1.0" } });
    assert.equal(response.status, 200);
    checkMetadata(await response.text());
  }
  // Map the production image URL's path to the local preview; do not fetch production.
  const response = await fetch(`${localUrl}${imagePath}`);
  assert.equal(response.status, 200);
  assert.match(response.headers.get("content-type"), /^image\/png/);
  assert.deepEqual(Buffer.from(await response.arrayBuffer()), await readFile(path.join(root, imagePath)));
});
