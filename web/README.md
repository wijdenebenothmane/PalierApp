# Palier on the web, in Angular

The same app as the Flutter one in `../app`, screen for screen, 3D guide included. It uses the same server and the same accounts, and changes nothing about either.

## Run it

`node tools/start.mjs` at the root of the repo serves the built site on http://localhost:5180. To work on it, leave that running, then here:

```
npm install
npm start
```

Open http://localhost:4200. Calls to `/api` and `/mcp` are passed on to the server on port 5180 (`proxy.conf.json`).

## Put it on Vercel

`.github/workflows/web.yml` publishes each push to `main` that changes this folder. Once, before the first time:

1. Here in `web`, run `npx vercel login`, then `npx vercel link`: create a new project named `palier-web`, and do not connect the Git repository.
2. Create a token at https://vercel.com/account/tokens.
3. On GitHub, in Settings > Secrets and variables > Actions, add `VERCEL_TOKEN`, then `VERCEL_ORG_ID` and `VERCEL_PROJECT_ID` (`orgId` and `projectId` in `web/.vercel/project.json`). `PALIER_URL`, the address of the server, is already used by the other workflows; it replaces `RENDER-ADDRESS` in `vercel.json` when publishing.

Vercel passes `/api` and `/mcp` on to the server, so the browser sees a single site: the server needs no CORS setting.

## Where things are

```
src/app/core       server calls, account, offline copy, plan, languages, reminders
src/app/moves      the 3D guide: figure, equipment, movements and their instructions (three.js)
src/app/ui         shared parts: charts, weights, sheets and dialogs, navigation
src/app/features   the screens
src/styles.css     colours, type and every shared style
public/assets      figures, small pictures and font, copied from ../app/assets
```

The movements, texts and rules were carried over by hand from `../app/lib`: a change to one app has to be made in the other too. After making the pictures or figures again, copy them to `public/assets`.

## Not the same as the Flutter app

- Without a graphics chip, the guide shows the small animated picture instead of a simpler 3D mannequin.
- Reminders are Web Push only: there is no phone app here.
