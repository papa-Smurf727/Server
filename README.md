# PolyRunner

PolyRunner sends Roblox/Rustudio source files to a remote compiler instead of
running mobile device compilers.

## GitHub

1. Push this repository to GitHub.
2. Add the workflow in `.github/workflows/ci.yml` (included).
3. Build and deploy with the Dockerfile.

## Cloud hosting

- **Render / Railway:** deploy from the Dockerfile or repository; use port `5000`.
- **Fly.io:** `fly launch` and configure the exposed HTTP port as `5000`.
- **VPS:** run `docker build -t polyrunner .` and
  `docker run -d --restart unless-stopped -p 5000:5000 polyrunner`.

Set `POLY_API_KEY` to a secret value in your host environment and restart the
service.

## Roblox setup

1. Enable `HttpService` HTTP requests in **Game Settings → Security**.
2. Run `roblox/InstallPolyRunner.server.lua` as a server Script.
3. Set attributes on `ServerScriptService.PolyRunner`:
   - `ServerUrl`: your public HTTPS URL, for example `https://example.com`
   - `ApiKey`: the same value as `POLY_API_KEY` (optional but recommended)
4. Add `StringValue` objects in `ServerStorage` or `workspace` whose names end
   in `.py`, `.rs`, `.cpp`, `.js`, `.html`, `.dart`, `.xml`, or `.snail`.
   Put source text in `Value`.

Output `POLY_PARTS:{...}` to print/create keyed or part-based build data.
Output `POLY_ACTION:{"type":"grow","size":4}` or
`POLY_ACTION:{"type":"scale","factor":2}` for server build actions.
