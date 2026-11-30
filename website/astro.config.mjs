import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { defineConfig } from "astro/config";
import sitemap from "@astrojs/sitemap";

// The canonical origin is a build input, never hardcoded into pages. It may
// include a base path (a GitHub Pages project site lives under /<repo>).
// SITE_ORIGIN=https://example.com or https://owner.github.io/repo
const siteOrigin = (process.env.SITE_ORIGIN || "https://codeboy2012.github.io/AniOS").replace(/\/$/, "");
const parsed = new URL(siteOrigin);
const base = parsed.pathname.replace(/\/$/, "");
const origin = parsed.origin;

/**
 * GitHub Pages project sites serve the build from a subpath. Astro emits
 * root-relative links, so prefix them once, after the build, together with the
 * sitemap entries. A root-domain deployment (base === "") is untouched.
 */
function basePathIntegration() {
  return {
    name: "anios-base-path",
    hooks: {
      "astro:build:done": ({ dir, logger }) => {
        if (!base) return;
        const root = fileURLToPath(dir);
        let htmlFiles = 0;

        const walk = (directory) => {
          for (const entry of fs.readdirSync(directory, { withFileTypes: true })) {
            const full = path.join(directory, entry.name);
            if (entry.isDirectory()) {
              walk(full);
            } else if (entry.name.endsWith(".html")) {
              const html = fs.readFileSync(full, "utf8");
              fs.writeFileSync(
                full,
                html.replace(/(\b(?:href|src|poster))="\/(?!\/)/g, `$1="${base}/`),
              );
              htmlFiles += 1;
            } else if (/^sitemap.*\.xml$/.test(entry.name)) {
              const xml = fs.readFileSync(full, "utf8");
              fs.writeFileSync(full, xml.replaceAll(`<loc>${origin}/`, `<loc>${origin}${base}/`));
            }
          }
        };

        walk(root);
        logger.info(`Prefixed ${htmlFiles} pages and sitemap entries with ${base}`);
      },
    },
  };
}

export default defineConfig({
  site: origin,
  output: "static",
  trailingSlash: "always",
  build: {
    format: "directory",
    inlineStylesheets: "auto",
  },
  integrations: [sitemap(), basePathIntegration()],
  compressHTML: true,
});
