# Palier

A workout log that tells you when to go heavier. Say what you did to Claude, or type it in the app:

> Lat pull down 60kg 10rep 3 series, long pull 40kg, face pull 10kg

Palier stores the weight, sets and reps of each exercise. After two weeks at the same weight, or sooner if your reps have earned it, it notifies you with the exact weight to load next.

Or let it plan the year: a few questions after signing up, and every session is ready with its exercises, sets and weights. All that is left is to tick them off.

Every exercise in the catalogue moves in the lists as a small animated picture, and opens as a 3D guide: a man, a woman or an anatomical figure, as you choose, shows good form, then the usual mistakes, from any side, with the working muscles lit up.

*Palier* is French for both a plateau and the next step up.

## Run it on your computer

You need .NET 11 and Node 22, and Flutter 3.50 for the phone app. There is no database to install.

```
node tools/start.mjs
```

Open http://localhost:5180 and create an account. The first start takes a few minutes, because it downloads a local PostgreSQL and builds the site. After changing the site's code, add `--build`.

To look around with ten weeks of history, run `node tools/e2e/demo.mjs en`, then sign in as `demo-en@example.com` with the password `demo-palier-1`.

## Connect Claude

In the app, open **Profile, Connect Claude** and create a key. The page then shows the exact address, header and command to paste.

- **claude.ai and the Claude phone app** need Palier to be online (see below), because they cannot reach your computer. Add it once on claude.ai and it works on the phone too, including by voice.
- **Claude Code** also works with the local version.

An **admin** can also ask Claude to add an exercise or a machine for everybody: "add the pendulum squat machine, it works the quads", or a photo of the machine. Claude looks it up among 1,324 exercises of an [open dataset](https://github.com/hasaneyldrm/exercises-dataset), which brings instructions in English and French, and adds nothing if Palier already has it. The dataset's pictures belong to Gym visual and are not free to reuse, so Palier only links to them. For a photo, Claude can offer freely licensed ones from [Openverse](https://openverse.org) (ten searches a day), shown with their author's name, or the admin adds their own from the exercise's page. Anyone else who logs an unknown exercise still gets it, for themselves only.

Each person creates an account and a key of their own. Nobody sees anyone else's workouts, unless the two [link their accounts](#linked-accounts).

## How it decides

Each exercise has a rep range (8 to 12 for a lat pulldown), a step (2.5 kg) and a review period (14 days). All three can be changed per exercise.

| Situation | Advice |
|---|---|
| Every set at the top weight reached the top of the range | Go up now, without waiting |
| Two weeks at the same weight | Go up one step |
| Two weeks, but the last session was under the range | Same weight, one more rep |
| Two weeks, 3 sessions or more, still under the range and not improving | Drop 10% and build back up |
| Not done for a month or more | Pick it up again, 10% lighter after 8 weeks |
| Anything else | Same weight, one more rep |

If you leave out the sets or reps, Palier fills them in from last time and marks them as assumed. Assumed sets never count as a record or as a reason to go up. Numbers that look like a slip ("1 rep") are questioned.

## The training plan

A new account starts with a few questions: the weekly routine (push pull legs, one muscle group a day, upper lower, full body or your own), the days, the sets, reps and rest, the machines and exercises the gym has, and the weights to start from. The answers make a fixed week, repeated for the length of the plan, a year by default.

- **Steps:** the plan is cut into periods of 4 weeks. An exercise completed at least every other time during a period goes up one step on every set, so 8, 10, 12 kg becomes 10, 12, 14 kg. Otherwise the weight stays for another period. Weights shown for later periods assume every step is earned.
- **Starting point:** the first weights are an estimate, so the first session decides. Lift less than planned and the plan goes on from what you lifted.
- **Limits:** a weight never goes past twice where it began. Exercises without weight gain one rep per period instead, 10 at most.
- **Ticking off:** a set ticked in the plan is an ordinary set in the journal, so records, charts and Claude see it too.
- **Another session than planned:** log pull on a push day and Claude makes that day pull, and moves push to where pull was that week. The other weeks stay as they are. "Legs tomorrow instead" and "no training on Friday" work too.
- **Finished without all of it:** tell Claude "I'm done, I skipped the wrist curl" and the day counts as done, with that exercise marked as skipped. It does not count towards its next weight. This also works for this week and last week.
- **One date changed altogether:** "I'm tired, make today 20 minutes of treadmill and abs", or "keep only what I really did". That date gets a session of its own, the plan and the journal stay as they are, and "back to the plan" undoes it.
- **The week itself:** Claude can read the whole plan, add, move or remove a weekday, change its length and rests, and make a new one after showing it.
- **Changes:** exercises can be added, swapped, changed or removed at any time. Sessions already past keep what was planned then.
- **Calories:** estimated from body weight and the time a session takes, rests included. An order of magnitude, not a measurement.

While an exercise is in the plan, the plan decides its next weight, in place of the table above. Claude can read any day of it: "what is my session today?".

## Linked accounts

Two people can look at each other's training: one asks with the email of the other's account, the other accepts. Then the picture at the end of the navigation bar, or a swipe on that bar, switches between the profiles. A yellow band says whose training is on screen.

- **Everybody changes only their own.** The other's profile is read-only, in the apps and on the server. Settings, reminders, Claude's keys and the figure stay private.
- **Either can end the link**, in *My profile and settings*. The copies kept on the other's device go at its next refresh.
- **In the API:** `GET` and `POST /api/links`, `POST /api/links/{id}/accept`, `DELETE /api/links/{id}`. A request with the header `X-Profile: <user id>` reads that person's training. `ProfileView.cs` checks the link, and refuses every endpoint not marked `.Viewable()`.

## Cardio

Ten machines, each with its own settings: speed and incline for a treadmill, resistance and cadence for a bike, damper, strokes and distance for a rower. Distance, power, floors, heart rate and the calories the machine shows can be added.

- **Logging:** from a machine's page, the log, a session or a day of the journal. "15 minutes of treadmill at 5 km/h, incline 4.5" works with Claude too. Without a connection it is kept and sent later.
- **In the plan:** cardio takes its place among the exercises of a weekday and is ticked off like them.
- **Records:** the longest time on each machine first, then distance, speed, incline, level, power and calories.
- **Calories:** worked out from body weight and the settings, with the ACSM equations for walking, running and cycling, those of Concept2 for rowing, and estimates for the rest. The calories typed from the machine win. The formula is in `CardioEnergy.cs`, `core/cardio.ts` and `core/cardio.dart`, so that the apps show it while one types: change the three together.

## Reminders

- **Web app:** sent by the server, so they include what Claude logged a minute ago. On iPhone, add Palier to the Home Screen first.
- **Android and iPhone apps:** scheduled on the phone each time the app opens. If you only log through Claude and never open the app, its reminders fall behind. Use the web app's in that case.

Exercises due together share one notification. None is sent at night, and an exercise is not repeated within a week unless its weight changed.

## Put it online

The server (API and Claude connection) is a Docker image, on Render. The site is on Vercel: see `web/README.md`.

1. **Database:** any PostgreSQL, such as Supabase. Everything goes in its own `palier` schema, so it can share a database with another project. On Supabase, use the **Session pooler** (port 5432): Render cannot reach the direct connection, which is IPv6 only, and the transaction pooler does not support prepared statements.
2. **Server:** on Render or similar, create a Docker service from this repo. Run `node tools/keys.mjs` and paste what it prints into the environment variables. Set `Push__Subject` to the address of your site, then add:
   ```
   ConnectionStrings__Default=Host=...;Port=5432;Database=postgres;Username=...;Password=...;SSL Mode=Require;Maximum Pool Size=5
   ```
   Tables are created on the first start. The pool size stays small because Supabase's free plan allows 15 session connections, shared with every other app on the same database.
   Set `Site__Url` to the address of the site on Vercel: whoever opens a page at the server's address is sent there, and so are the links Claude gives.
3. **Admins:** set `Admin__Emails` to the emails of the accounts that may add exercises for everybody, separated by commas. Palier does not check that an email belongs to whoever registers it, so list one only once its owner has their account.
4. **Reminders on a free host:** the server falls asleep and cannot send anything. In the GitHub repo, add the secrets `PALIER_URL` and `JOB_KEY` (the value of `Jobs__Key`) and the variable `REMINDERS` set to `on`. A workflow then wakes the server every hour.
5. **Android app:** not built on a push for now. To publish it, open **Actions**, **CI**, **Run workflow** on `main`: it builds the app and puts `Palier.apk` under **Releases** on GitHub, always at the same address. It needs the secrets `PALIER_URL`, `ANDROID_KEYSTORE_BASE64` and `ANDROID_KEYSTORE_PASSWORD`.
6. **iPhone app:** `codemagic.yaml` builds an unsigned one. The web app, added to the Home Screen, is simpler.

Give people only the Android app that GitHub builds. One built on your computer is signed with another key, unless you have the shared one, and Android would refuse to install it as an update. If the shared key is lost, everybody has to uninstall the app once.

Keep `Push__PublicKey` and `Push__PrivateKey` once people have turned reminders on. Changing them silently stops their notifications.

## Work on it

```
src/Palier.Domain           entities
src/Palier.Application      parser, exercise matching, progression rules, use cases
src/Palier.Infrastructure   PostgreSQL, tokens, Web Push
src/Palier.Api              REST, MCP tools, scheduled reminders
app                         Flutter app for Android and iOS
app/lib/moves               the 3D guide: figure, equipment, movements and their instructions
web                         the site, in Angular (see web/README.md)
tools                       local database, start script, end-to-end checks, icons, the 3D figure and the small pictures
```

The rules in the table above live in `Progression/ProgressionEngine.cs`, a pure function. Those of the plan are in `Planning`: its sessions are computed, and only the week and the ticks are stored. The exercise list, with French and English names and nicknames, is in `Catalog/ExerciseCatalog.cs`. The choice of machine, cable and Smith machine exercises follows the names in [GymBells](https://github.com/gellyfish-ai/gymbells-exercises) (CC BY-NC 4.0) and in the [open dataset](https://github.com/hasaneyldrm/exercises-dataset) above; their guides, movements and pictures are Palier's own.

```
dotnet test --project tests/Palier.Tests/Palier.Tests.csproj
cd app && flutter test
```

Pushing to `main` puts the change online: Render builds and restarts the server, and Vercel gets the site when `web` changed. The Android app is published by hand, see above.

Pushing to any other branch only runs the checks, including the image that Render will build. When all of them pass, the tag `checked` moves to that commit and the branch can be merged.

With Palier running (and `npm install` done once in `tools/e2e`):

```
node tools/e2e/smoke.mjs    the API and the Claude tools
node tools/e2e/ui.mjs       the phone app in Chrome, from sign-up to sign-out
node tools/e2e/push.mjs     a real notification, through Google's push service
node tools/e2e/guide.mjs    the small pictures and the 3D guide of the phone app (needs the demo account above)
```

`ui.mjs` and `guide.mjs` drive the Flutter app: start Palier with `node tools/start.mjs --app` for them.

### The figure and the exercises

`app/lib/moves/back.dart`, `chest.dart`, `legs.dart` and so on describe each exercise once: how the body and the equipment move, which muscles work, the instructions in both languages, and the mistakes to show. Everything else follows from that:

- `figure.dart` turns a pose into the 82 joints of the figure, and `studio.dart` draws it with [flutter_scene](https://pub.dev/packages/flutter_scene): skin, cloth, steel, rubber, leather, shadows. A browser fetches that part only when a guide is opened.
- Where the graphics chip cannot be used, or is too slow, `stage.dart` draws a simpler mannequin (`assets/moves/body.bin`, sculpted by `tools/mannequin/build_body.py`).
- `python tools/mannequin/make_pictures.py` films the same scenes into `app/assets/moves/<exercise>.webp`. Run it again after changing a movement: `make_pictures.py squat lunge` does only those, and `make_pictures.py woman squat` only as the woman shows them. `make_pictures.py cardio` makes the stills of the cardio machines (`app/assets/cardio`), whose scenes are in `app/tool/cardio.dart`; the apps list them in `core/cardio`, with the settings of each.

The first build after a change of packages compiles the engine's shaders, which takes a few minutes.

To check movements by eye, build the page described at the top of `app/tool/studio_page.dart`. It shows any movement, moment, side or mistake.

**Who shows them.** Three faces to choose from (on the 3D view, in the profile and in the first questions): a man in a white T-shirt and navy shorts, a woman in a pale blue cropped hoodie and black joggers, and the grey figure of the anatomy. All have the same 82 joints, so every movement works for each of them. The choice is kept on the device (`performer.dart`). Their files are in `assets/figure/<who>` and `assets/moves/<who>` (the grey figure's in the folders themselves), and only those of the chosen one are loaded.

The grey figure is made in Blender, from the *Human Base Meshes* of Blender Studio (public domain, CC0). To change it, download [that bundle](https://download.blender.org/demo/asset-bundles/human-base-meshes/), then run in `tools/mannequin`:

```
blender -b human_base_meshes_bundle.blend --factory-startup --disable-autoexec -P model.py -- work
                                                                           skeleton and weights
python fit.py                                                              the app's proportions and joints
python body.py                                                             shorts, shoes, socks
python paint.py                                                            muscles, fibres, cloth: relief and colour
python export.py && python plates.py                                       app/assets/figure
sh look.sh out.png 3 600 squat:1 bench-press:0:60                          the result, drawn by Blender (BLENDER=<path> if it is not on the path)
```

The man and the woman are made from the two realistic bodies of the same bundle, after the steps above, and shaped and coloured after two drawings: character sheets with the head from the front, the side and the back, as `work/ref/man.jpg` and `work/ref/woman.jpg` (Git ignores `work`, so keep your own copy):

```
blender -b human_base_meshes_bundle.blend --factory-startup --disable-autoexec -P people_model.py -- work
python people_head.py                                                          their faces
python fit.py man && python people_body.py man && python people_paint.py man   app/assets/figure/man; the same with woman
python make_pictures.py man woman                                              app/assets/moves/man, .../woman and their round faces
```

They are not built like the others (`build` in `actor.dart`): her shoulders are narrower, and wide clothes need more room behind a bar that hangs in front of the legs (`close` in the movements that have one). So each has poses of their own: `WHO=woman OUT=../tools/mannequin/work/poses_woman.json flutter test tool/poses.dart`, in `app`; the same with `man`. `people_body.py woman` starts Blender itself (`BLENDER=<path>`), to let her hoodie and joggers fall into folds (`people_cloth.py`). `people_logo.py` draws the signs on the clothes.

Before the first of these, `OUT=../tools/mannequin/work/poses.json flutter test tool/poses.dart` (in `app`) writes where the joints are. The muscles are in `muscles.py`, as bundles of fibres on the skin.

**A figure of your own.** The 3D guide can also show a model you bring, as a fourth choice. *Profile, Your own figure* takes a `.palier` file of up to 5 MB and keeps it in that person's account (`GET`, `PUT` and `DELETE /api/me/figure`). It then comes along to every device where they sign in, and the server gives it to nobody else. The small pictures then show the grey figure. To make the file from a `.glb` of a figure standing upright with its arms spread (it needs no skeleton), run in `tools/mannequin`, after the steps above and `python anime_body.py` (the muscles come from a former anime figure, whose scripts are kept):

```
python own_figure.py model.glb                                                 model.palier, beside it
```

In `app`, `OWN_FIGURE=<model.palier> flutter test test/own_figure_test.dart` checks it in every movement.

Read the model's licence first. Many models may be adapted for yourself but not passed on (CC BY-NC-ND, for example), and this repository feeds a public website. Git therefore ignores `3D_Models/` and `*.palier`: keep it that way. The profile shows the author and the licence it finds in the file.

When you add an exercise to the catalogue, `flutter test` fails until it has a movement, a complete guide and its small picture.
