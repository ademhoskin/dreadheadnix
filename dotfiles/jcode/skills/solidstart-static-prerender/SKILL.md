---
name: solidstart-static-prerender
description: Use when configuring SolidStart v1 static prerendering or fixing a vinxi Invalid URL build.
version: 1
created: '2026-10-20'
updated: '2026-10-20'
---
## When to Use
Use when moving a Vite+Solid app onto SolidStart for static output, when adding/changing prerendered routes, or when `vinxi build` fails at the prerender step with `TypeError: Invalid URL` for every route.

## Procedure
1. Install `@solidjs/start@1.x` + `vinxi@0.5.x` as devDependencies (v1 = vinxi/nitro; v2 needs vite 8 and router 0.16+).
2. Create app.config.ts with `server: { preset: "static", prerender: { routes, crawlLinks: false, failOnError: true } }`. Build the route list from the real URL inventory (sitemap) and assert its length, so a shrunken list fails the build instead of silently dropping pages.
3. Put the app under `src/`: `app.tsx` (Router + MetaProvider + Layout + Suspense around FileRoutes), `entry-server.tsx` (createHandler + StartServer document with `<div id="app">`), `entry-client.tsx` (mount at module scope AND a default export — vinxi imports default and never calls it).
4. Move pages into `src/routes`: `index.tsx`, `[...path].tsx`, plus nested dirs for other prefixes. Add a dedicated route for the not-found document (e.g. `/404.html`) and for any client-only shell so both get their own HTML file.
5. Run `vinxi build`, then check `.output/public`: route `/` -> index.html, `/foo/` -> foo/index.html, `/foo.html` -> foo.html, `/admin` -> admin/index.html. Point the production server's static root at `.output/public` and its 404 handler at the emitted not-found file.
6. Keep server-only data (fs reads) out of the client graph: expose a `@body`-style alias via the `vite: ({ router }) => ...` callback (or a different id per router), and type the alias with tsconfig `paths`. Read prerendered content back out of the DOM on the client instead of shipping it twice.
7. Re-run typecheck, unit/parity tests and the browser suite; assert the prerendered HTML still contains real copy, the canonical and `data-hk` markers.

## Pitfalls
- Prerender `Invalid URL` (h3 getRequestURL) on every route: h3@2 got hoisted to node_modules root by an unrelated dev dep (e.g. unocss -> @unocss/inspector -> devframe) while vinxi needs h3@1. Pin `h3@1.15.11` as a direct devDependency; a blanket override can break the v2 consumer.
- `crawlLinks` is not a substitute for a route list: pages reachable only from a sitemap disappear from the build without an error.
- A static import of `node:fs` in a route-imported module leaks into the client bundle; use a per-router alias or keep the read in the server entry.
- Solid skips DOM writes for `innerHTML`/text during hydration (`isHydrating`), which is what keeps prerendered copy on screen — verify it by counting surviving `data-hk` nodes with JS on.
- @solidjs/meta adds `data-sm` to tags it owns; assertions must match on tag content, not `<title>...` literally.
- Chromium/Playwright and Node 24 are fine, but `vinxi dev` binds 3000 by default — pass `--port` and add `server.devProxy` to reach a separate API server.
- Snapshot tests of `dist/client` break: emit to `.output/public` and update every path that reads the build output (tests, Dockerfile, static root, ignore files).

## Verification
1. `npm run typecheck` passes with the SolidStart entries and `*.config.ts` included.
2. `npm run build` reports one prerendered route per URL in the route list, and each expected file exists under `.output/public`.
3. The production server serves a `.html` route with its copy, canonical and `data-hk` markers in the response body.
4. With JavaScript disabled the browser shows the same body text and word count as with JavaScript enabled, and there are no console errors.