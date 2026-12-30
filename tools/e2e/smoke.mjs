// End-to-end check against a running API: node tools/e2e/smoke.mjs
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { API, day, http, mcp, must, tool } from './client.mjs';

const ORIGINAL =
  'Lat pull down 60kg 10rep b 3 seriesLong pull b 40kg 3 series 1 repLat pullover b 10kgFace pull b 10kg';

let passed = 0, failed = 0;
async function check(name, run) {
  try { await run(); passed++; console.log(`  ok    ${name}`); }
  catch (e) { failed++; console.log(`  FAIL  ${name}\n        ${String(e.message).split('\n').slice(0, 12).join('\n        ')}`); }
}

const email = `smoke-${Date.now()}@example.com`;
const password = 'smoke-test-1';
const session = await must('POST', '/api/auth/register', { email, password, displayName: 'Smoke', language: 'en' });
let token = session.accessToken;
const key = (await must('POST', '/api/api-keys', { name: 'smoke' }, token)).secret;
console.log(`Testing ${API}`);

await check('MCP refuses calls without a valid key', async () => {
  assert.equal((await mcp('pl_wrong', 'tools/list')).httpStatus, 401);
});
await check('a key cannot be used outside /mcp', async () => {
  assert.equal((await http('GET', '/api/board', undefined, key)).status, 401);
  assert.equal((await http('POST', '/api/api-keys', { name: 'x' }, key)).status, 401);
});
await check('MCP lists its tools with descriptions', async () => {
  const { result } = await mcp(key, 'tools/list');
  assert.ok(result.tools.length >= 12);
  for (const t of result.tools) assert.ok(t.description?.length > 20, t.name);
});

await check('Claude logs the original message as raw text', async () => {
  const r = await tool(key, 'log_workout_text', { text: ORIGINAL });
  assert.equal(r.error, undefined);
  assert.deepEqual(r.exercises.map((e) => [e.savedAs, e.sets]), [
    ['Lat pulldown', '3 x 10 @ 60 kg'],
    ['Seated cable row', '3 x 1 @ 40 kg'],
    ['Lat pullover', '3 x 10 @ 10 kg (assumed)'],
    ['Face pull', '3 x 12 @ 10 kg (assumed)'],
  ]);
  assert.match(r.exercises[1].warnings[0], /Was it 10\?/);
  assert.match(r.exercises[2].assumptions[0], /not given/);
});
await check('sending it again does not duplicate anything', async () => {
  await tool(key, 'log_workout_text', { text: ORIGINAL });
  const w = await must('GET', `/api/workouts/${day(0)}`, undefined, token);
  assert.equal(w.exercises.length, 4);
  assert.equal(w.setCount, 12);
});
await check('Claude corrects "1 rep" to 10', async () => {
  const r = await tool(key, 'fix_sets', { exercise: 'long pull', sets: [{ weightKg: 40, reps: 10, count: 3 }] });
  assert.match(JSON.stringify(r.workout), /Seated cable row","sets":"3 x 10 @ 40 kg/);
});
await check('structured log with gaps, a warm-up and different sets', async () => {
  const r = await tool(key, 'log_workout', {
    date: day(-15), title: 'Push',
    exercises: [
      { name: 'bench', sets: [{ weightKg: 40, reps: 10, warmup: true }, { weightKg: 60, reps: 8, count: 3 }] },
      { name: 'dumbbell curl', sets: [{ weightKg: 12, reps: 12 }, { weightKg: 12, reps: 10 }] },
    ],
  });
  assert.equal(r.exercises[0].sets, '1 x 10 @ 40 kg (warm-up), 3 x 8 @ 60 kg');
  assert.equal(r.exercises[1].sets, '1 x 12 @ 12 kg, 1 x 10 @ 12 kg');
  assert.equal(r.exercises[1].assumptions, undefined);
});
await check('after two weeks at a weight, whats_next says go heavier', async () => {
  const r = await tool(key, 'whats_next');
  const curl = r.goHeavier.find((p) => p.exercise === 'Dumbbell curl');
  assert.equal(curl.targetKg, 13);
  assert.equal(curl.daysAtThisWeight, 15);
  assert.ok(r.goHeavier.some((p) => p.exercise === 'Bench press' && p.targetKg === 62.5));
  assert.ok(r.keepGoing.some((p) => p.exercise === 'Lat pulldown'));
});
await check('going heavier is a record and restarts the clock', async () => {
  const r = await tool(key, 'log_workout', { exercises: [{ name: 'Bench press', sets: [{ weightKg: 62.5, reps: 7, count: 3 }] }] });
  assert.equal(r.exercises[0].record, 'Heaviest ever: 62.5 kg');
  assert.equal(r.exercises[0].nextTime.daysAtThisWeight, 0);
});
await check('gaps are filled from the previous session', async () => {
  const r = await tool(key, 'log_workout', { exercises: [{ name: 'dumbbell curls', sets: [{ weightKg: 13 }] }] });
  assert.equal(r.exercises[0].sets, '1 x 12 @ 13 kg (assumed), 1 x 10 @ 13 kg (assumed)');
});
await check('unknown exercises are created, then merged', async () => {
  const r = await tool(key, 'log_workout', { date: day(-3), exercises: [{ name: 'Zorglub twister', sets: [{ weightKg: 20, reps: 12, count: 2 }] }] });
  assert.equal(r.exercises[0].newExercise, true);
  const merged = await tool(key, 'merge_exercise', { duplicate: 'zorglub twister', into: 'cable crunch' });
  assert.equal(merged.error, undefined);
  const w = await must('GET', `/api/workouts/${day(-3)}`, undefined, token);
  assert.equal(w.exercises[0].name, 'Cable crunch');
  const again = await tool(key, 'get_exercise', { exercise: 'zorglub twister' });
  assert.equal(again.name, 'Cable crunch');
});
// Adding for everybody takes an admin: this account is one in appsettings.Development.json.
const boss = { email: 'admin-e2e@example.com', password, displayName: 'Admin', language: 'en' };
await http('POST', '/api/auth/register', boss); // refused when it exists already
const admin = (await must('POST', '/api/auth/login', boss)).accessToken;
for (const old of await must('GET', '/api/api-keys', undefined, admin)) await must('DELETE', `/api/api-keys/${old.id}`, undefined, admin);
const adminKey = (await must('POST', '/api/api-keys', { name: 'smoke' }, admin)).secret;
const shared = async (as = token) => (await must('GET', '/api/exercises', undefined, as)).filter((e) => e.shared);
const ours = ['Zorglub press', 'Seated leg curl machine', 'Leg curl Zorglub'];
const clean = async () => {
  for (const e of await shared(admin)) if (ours.includes(e.nameEn)) await must('DELETE', `/api/exercises/${e.id}`, undefined, admin);
};
await clean();

await check('only an admin adds exercises, and then everybody has them', async () => {
  const { result } = await mcp(key, 'tools/list');
  const { inputSchema } = result.tools.find((t) => t.name === 'add_exercise');
  assert.deepEqual(inputSchema.required, ['name', 'muscle', 'equipment']);
  assert.match(JSON.stringify(inputSchema), /"Quads".*"Machine"/);
  assert.deepEqual([(await must('GET', '/api/me', undefined, token)).isAdmin, (await must('GET', '/api/me', undefined, admin)).isAdmin], [false, true]);

  const machine = { name: 'Zorglub press', otherName: 'Presse Zorglub', muscle: 'quads', equipment: 'machine', alsoWorks: ['glutes'], alsoCalled: ['the zorg', null], note: 'Pad on 3', howToEn: ['Push.'], howToFr: ['Poussez.'] };
  assert.match((await tool(key, 'add_exercise', machine)).error, /Only an admin/);
  assert.equal((await http('POST', '/api/exercises', { name: 'Zorglub press', muscle: 'quads', equipment: 'machine' }, token)).status, 403);

  const r = await tool(adminKey, 'add_exercise', machine);
  assert.deepEqual([r.added, r.exercise.nameFr, r.exercise.repRange, r.exercise.stepKg, r.exercise.note, r.exercise.howTo], [true, 'Presse Zorglub', '8-12', 5, 'Pad on 3', ['Push.']]);
  assert.equal((await tool(adminKey, 'add_exercise', machine)).added, false);

  const seen = (await shared()).find((e) => e.nameEn === 'Zorglub press');
  assert.deepEqual([seen.custom, seen.note], [false, undefined]);
  const logged = (await tool(key, 'log_workout', { date: day(-4), exercises: [{ name: 'the zorg', sets: [{ weightKg: 60, reps: 10, count: 3 }] }] })).exercises[0];
  assert.deepEqual([logged.savedAs, logged.newExercise], ['Zorglub press', undefined]);
  assert.match((await tool(adminKey, 'remove_exercise', { exercise: 'zorglub press' })).error, /training log/);
  assert.match((await tool(key, 'update_exercise', { exercise: 'zorglub press', name: 'Mine' })).error, /Only an admin/);
  await must('DELETE', `/api/workouts/${day(-4)}`, undefined, token);
});
await check('a photo from an admin is seen by everybody, and by nobody without an account', async () => {
  const { id } = (await shared()).find((e) => e.nameEn === 'Zorglub press');
  const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==', 'base64');
  const send = (body, as) => fetch(`${API}/api/exercises/${id}/picture`, { method: 'PUT', body, headers: { 'Content-Type': 'application/octet-stream', Authorization: `Bearer ${as}` } });
  assert.equal((await send(png, token)).status, 403);
  assert.equal((await send(Buffer.from('<svg/>'), admin)).status, 400);
  assert.equal((await send(png, admin)).status, 200);
  assert.ok((await shared()).find((e) => e.id === id).picture);
  const got = await fetch(`${API}/api/exercises/${id}/picture`, { headers: { Authorization: `Bearer ${token}` } });
  assert.deepEqual(Buffer.from(await got.arrayBuffer()), png);
  assert.equal((await fetch(`${API}/api/exercises/${id}/picture`)).status, 401);
  await must('DELETE', `/api/exercises/${id}/picture`, undefined, admin);
});
await check('Claude finds an exercise in the library, adds nothing twice, and can correct it', async () => {
  const found = await tool(adminKey, 'search_library', { words: 'seated leg curl machine' });
  assert.equal(found[0].name, 'lever seated leg curl');
  assert.match(found[0].animation, /^https:\/\/github\.com\//);

  const known = await tool(adminKey, 'add_exercise', { name: 'Presse à cuisses', muscle: 'quads', equipment: 'machine' });
  assert.deepEqual([known.added, known.exercise.name], [false, 'Leg press']);
  const close = { name: 'Seated leg curl machine', muscle: 'back', equipment: 'cable', libraryId: found[0].libraryId };
  const asked = await tool(adminKey, 'add_exercise', close);
  assert.deepEqual([asked.added, asked.exercise.name], [false, 'Seated leg curl']);
  const added = await tool(adminKey, 'add_exercise', { ...close, confirmedDifferent: true });
  assert.ok(added.added && added.similar.includes('Seated leg curl') && added.exercise.howTo.length > 2);
  const corrected = await tool(adminKey, 'update_exercise', { exercise: 'seated leg curl machine', name: 'Leg curl Zorglub', muscle: 'hamstrings', equipment: 'machine' });
  assert.deepEqual([corrected.name, corrected.muscle, corrected.equipment], ['Leg curl Zorglub', 'Hamstrings', 'Machine']);
  assert.match((await tool(adminKey, 'update_exercise', { exercise: 'bench press', muscle: 'back' })).error, /Only an added exercise/);
  assert.match((await tool(adminKey, 'add_exercise', { name: '???', muscle: 'back', equipment: 'cable' })).error, /Latin letters/);
  assert.equal((await tool(adminKey, 'remove_exercise', { exercise: 'leg curl zorglub' })).removed, 'Leg curl Zorglub');
});
await clean();
await check('errors come back as readable messages', async () => {
  assert.match((await tool(key, 'get_exercise', { exercise: 'xyzzy' })).error, /No exercise called/);
  assert.match((await tool(key, 'log_workout_text', { text: 'hello' , date: '2999-01-01' })).error, /future/);
});
await check('answers follow the account language', async () => {
  await must('PUT', '/api/me', { language: 'fr' }, token);
  const r = await tool(key, 'whats_next', { only: ['lat pulldown'] });
  assert.equal(r.keepGoing[0].exercise, 'Tirage vertical');
  await must('PUT', '/api/me', { language: 'en' }, token);
});

await check('preview saves nothing', async () => {
  const before = (await must('GET', '/api/board', undefined, token)).exercises.length;
  const p = await must('POST', '/api/workouts/preview', { text: 'Squat 100kg 5x5, brand new thing 10kg 3x10' }, token);
  assert.equal(p.saved, false);
  assert.deepEqual(p.exercises.map((e) => e.isNew), [false, true]);
  assert.equal((await must('GET', '/api/board', undefined, token)).exercises.length, before);
});
await check('choosing another exercise teaches the word', async () => {
  const hack = (await must('GET', '/api/exercises?search=hack%20squat', undefined, token))[0];
  await must('POST', '/api/workouts/log', { date: day(-1), items: [{ name: 'the big sled', exerciseId: hack.id, sets: [{ weightKg: 80, reps: 10, count: 3 }] }] }, token);
  const p = await must('POST', '/api/workouts/preview', { text: 'the big sled 85kg 3x8' }, token);
  assert.equal(p.exercises[0].exercise.name, 'Hack squat');
});
await check('exercise page: sessions, steps, records, settings, snooze', async () => {
  const bench = (await must('GET', '/api/exercises?search=bench%20press', undefined, token))[0];
  const d = await must('GET', `/api/exercises/${bench.id}`, undefined, token);
  assert.deepEqual(d.steps.map((s) => s.weightKg), [60, 62.5]);
  assert.equal(d.records.length, 1);
  const u = await must('PUT', `/api/exercises/${bench.id}`, { stepKg: 1.25, repMax: 10, note: 'Pin 4' }, token);
  assert.deepEqual([u.stepKg, u.repMax, u.note], [1.25, 10, 'Pin 4']);
  await must('POST', `/api/exercises/${bench.id}/snooze`, { days: 7 }, token);
  const p = (await must('GET', '/api/board', undefined, token)).exercises.find((e) => e.exerciseId === bench.id);
  assert.equal(p.needsAttention, false);
  assert.ok(p.snoozedUntil);
});
await check('editing and deleting a day', async () => {
  const w = await must('GET', `/api/workouts/${day(-15)}`, undefined, token);
  const kept = w.exercises.slice(0, 1).map((e) => ({ exerciseId: e.exerciseId, sets: [...e.sets, { weightKg: 60, reps: 6 }] }));
  const saved = await must('PUT', `/api/workouts/${day(-15)}`, { title: 'Edited', exercises: kept }, token);
  assert.equal(saved.exercises.length, 1);
  assert.equal(saved.exercises[0].sets.length, 5);
  await must('DELETE', `/api/workouts/${day(-1)}`, undefined, token);
  assert.equal((await http('GET', `/api/workouts/${day(-1)}`, undefined, token)).status, 404);
});
await check('stats and export', async () => {
  const s = await must('GET', '/api/stats?weeks=8', undefined, token);
  assert.equal(s.weeks.length, 8);
  assert.ok(s.muscles.find((m) => m.muscle === 'back').setsThisWeek >= 6);
  assert.ok(s.climbs.some((c) => c.name === 'Bench press' && c.toKg === 62.5));
  const csv = await http('GET', '/api/me/export.csv', undefined, token);
  assert.match(csv.data, /Lat pulldown,1,60,10/);
});
await check('validation: bad numbers, unknown push host, weak password', async () => {
  assert.equal((await http('PUT', '/api/me', { reviewDays: 500 }, token)).status, 400);
  assert.equal((await http('POST', '/api/push/subscribe', { endpoint: 'http://169.254.169.254/x', p256dh: 'a', auth: 'b' }, token)).status, 400);
  assert.equal((await http('POST', '/api/auth/register', { email: 'a@b.co', password: 'short', displayName: 'x' })).status, 400);
  assert.equal((await http('POST', '/api/workouts/log', { items: [{ name: 'bench', sets: [{ weightKg: -5, reps: 5 }] }] }, token)).status, 400);
});
await check('another account sees none of it', async () => {
  const other = await must('POST', '/api/auth/register', { email: `other-${email}`, password, displayName: 'Other' });
  assert.equal((await must('GET', '/api/board', undefined, other.accessToken)).exercises.length, 0);
  assert.equal((await http('GET', `/api/workouts/${day(0)}`, undefined, other.accessToken)).status, 404);
});
await check('a 3D figure follows its owner, and nobody else gets it', async () => {
  const other = await must('POST', '/api/auth/login', { email: `other-${email}`, password });
  const figure = async (method, body, as = token) => {
    const headers = { ...(as && { Authorization: `Bearer ${as}` }), ...(body && { 'Content-Type': 'application/octet-stream' }) };
    const r = await fetch(`${API}/api/me/figure`, { method, body, headers });
    return { status: r.status, caching: r.headers.get('cache-control'), bytes: Buffer.from(await r.arrayBuffer()) };
  };
  const version = async (as = token) => (await must('GET', '/api/me', undefined, as)).figure ?? null;
  const head = Buffer.alloc(8);
  head.write('PLOF');
  head.writeUInt32LE(2, 4);
  const file = Buffer.concat([head, Buffer.from('{}'), randomBytes(1_200_000)]);
  assert.deepEqual([(await figure('GET')).status, await version()], [404, null]);

  const kept = await figure('PUT', file), first = await version();
  assert.ok(first && JSON.parse(kept.bytes).figure === first);
  const back = await figure('GET');
  assert.ok(back.status === 200 && back.bytes.equals(file) && back.caching === 'no-store');
  assert.deepEqual([(await figure('GET', undefined, other.accessToken)).status, await version(other.accessToken)], [404, null]);
  for (const as of [key, null]) for (const method of ['GET', 'DELETE']) assert.equal((await figure(method, undefined, as)).status, 401);

  // Another file takes its place; what is not a figure, or too large, does not.
  const next = Buffer.concat([file, Buffer.from('!')]);
  assert.equal((await figure('PUT', next)).status, 200);
  const second = await version();
  assert.notEqual(second, first);
  for (const bad of [Buffer.from('RIFF1234WEBPVP8 '), Buffer.concat([file, Buffer.alloc(5 << 20)])]) assert.equal((await figure('PUT', bad)).status, 400);
  assert.ok(await version() === second && (await figure('GET')).bytes.equals(next));

  assert.equal((await figure('DELETE')).status, 200);
  assert.deepEqual([(await figure('GET')).status, await version()], [404, null]);
});
await check('a training plan is drafted, started, ticked off, changed and replaced', async () => {
  const account = await must('POST', '/api/auth/register', { email: `plan-${email}`, password, displayName: 'Plan', language: 'en' });
  const as = account.accessToken, planKey = (await must('POST', '/api/api-keys', { name: 'smoke' }, as)).secret;
  assert.equal((await http('GET', '/api/plan', undefined, as)).status, 204);

  const all = await must('GET', '/api/exercises', undefined, as);
  const id = (slug) => all.find((e) => e.slug === slug).id;
  // The server is on Paris time for this account; a session every day leaves no doubt about today.
  const days = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];
  const request = {
    routine: 'custom', days: days.map((weekday) => ({ weekday, focus: 'arms', muscles: ['biceps', 'triceps'] })), sets: 3, reps: 10, restSeconds: 90,
    repPauseSeconds: 1, ramp: true, level: 'beginner', bodyWeightKg: 80, stepWeeks: 4, weeks: 52, exerciseIds: [id('dumbbell-curl'), id('triceps-pushdown')],
  };
  const draft = await must('POST', '/api/plan/draft', request, as);
  assert.deepEqual(draft.days[0].exercises.map((e) => [e.name, e.weightsKg]), [['Dumbbell curl', [6, 8, 10]], ['Triceps pushdown', [12.5, 15, 17.5]]]);
  assert.equal((await http('POST', '/api/plan', { ...request, days: [] }, as)).status, 400);

  const curl = { exerciseId: id('dumbbell-curl'), weightsKg: [8, 10, 12], reps: 10, stepKg: 2 };
  const plan = await must('POST', '/api/plan', { ...request, days: request.days.map((d) => ({ ...d, exercises: [curl] })) }, as);
  const today = plan.today, dates = (from) => must('GET', `/api/plan/dates?from=${from}&to=${from}`, undefined, as);
  assert.deepEqual(plan.days[0].exercises[0].weightsKg, [8, 10, 12]);
  const [later] = await dates(plan.nextStepOn);
  assert.deepEqual(later.exercises[0].sets.map((s) => s.weightKg), [10, 12, 14]);

  // One set through the app, the others said to Claude.
  const set = (weightKg, done) => ({ weightKg, reps: 10, done });
  const tick = (sets, date = today) => http('PUT', `/api/plan/dates/${date}`, { exercises: [{ exerciseId: curl.exerciseId, sets }] }, as);
  assert.equal((await tick([set(8, false), set(10, true), set(12, false)])).status, 200);
  assert.deepEqual((await dates(today))[0].exercises[0].sets.map((s) => s.done), [false, true, false]);
  assert.equal((await tick([set(8, true)], plan.sessions.at(-1).date)).status, 400);
  await tool(planKey, 'log_workout', { exercises: [{ name: 'dumbbell curl', sets: [{ weightKg: 8, reps: 10 }, { weightKg: 12, reps: 10 }] }] });
  const claude = await tool(planKey, 'get_plan_day');
  assert.equal(claude.session.status, 'Done');
  assert.ok(claude.session.kcalBurned > 0 && claude.session.kcalBurned === claude.session.kcalPlanned);
  assert.equal((await must('GET', '/api/plan', undefined, as)).sessionsDone, 1);
  assert.equal((await tick([set(8, false), set(10, false), set(12, false)])).status, 200);
  assert.equal((await must('GET', `/api/workouts?from=${today}&to=${today}`, undefined, as)).length, 0);

  // A machine of one's own gym takes no admin, and stays while a plan needs it.
  const own = await must('POST', '/api/exercises/own', { name: 'Zorglub curl', muscle: 'biceps', equipment: 'machine' }, as);
  assert.deepEqual([own.custom, own.shared], [true, false]);
  await must('PUT', '/api/plan/days/wednesday', { exercises: [{ ...curl, exerciseId: own.id }] }, as);
  assert.equal((await http('DELETE', `/api/exercises/${own.id}`, undefined, as)).status, 409);

  const pushdown = { exerciseId: id('triceps-pushdown'), weightsKg: [20, 20], reps: 12, stepKg: 2.5 };
  const changed = await must('PUT', '/api/plan/days/monday', { exercises: [pushdown, { ...curl, weightsKg: [9, 11, 13] }] }, as);
  assert.deepEqual(changed.days[0].exercises.map((e) => e.weightsKg), [[20, 20], [9, 11, 13]]);
  assert.deepEqual(changed.days[1].exercises.map((e) => e.weightsKg), [[9, 11, 13]]);
  assert.equal((await http('PUT', '/api/plan/days/monday', { exercises: [] }, as)).status, 400);

  // Pull on a push day: the two change places this week, and Claude is told to see to it. Sunday has no day left to change with.
  const split = days.map((weekday, i) => i % 2 ? { weekday, focus: 'pull', muscles: ['back'], exercises: [{ ...curl, exerciseId: id('lat-pulldown') }] }
    : { weekday, focus: 'push', muscles: ['chest'], exercises: [{ ...curl, exerciseId: id('bench-press') }] });
  await must('POST', '/api/plan', { ...request, days: split }, as);
  const now = (await dates(today))[0], [did, other] = now.focus === 'push' ? ['lat pulldown', 'Pull'] : ['bench press', 'Push'];
  const said = await tool(planKey, 'log_workout', { exercises: [{ name: did, sets: [{ weightKg: 60, reps: 10, count: 3 }] }] });
  assert.equal(said.planMismatch.looksLike, other);
  const moved = await tool(planKey, 'adjust_plan');
  assert.deepEqual([moved.changed, moved.week.find((s) => s.date === today).session], [true, other]);
  assert.equal((await tool(planKey, 'get_plan_day')).session.status, 'Done');
  assert.equal((await tool(planKey, 'adjust_plan')).changed, false);
  // The same date twice over: rest, then back by what was logged.
  assert.equal((await tool(planKey, 'adjust_plan', { rest: true })).week.some((s) => s.date === today), false);
  assert.equal((await tool(planKey, 'adjust_plan')).week.find((s) => s.date === today).session, other);
  assert.equal((await tool(planKey, 'log_workout', { exercises: [{ name: did, sets: [{ weightKg: 60, reps: 10, count: 3 }] }] })).planMismatch, undefined);
  const swapped = await tool(planKey, 'change_plan_exercises', { planDay: 'Tuesday', put: [{ name: 'barbell row', weightsKg: [50, 50] }], remove: ['lat pulldown'] });
  assert.deepEqual(swapped.exercises.map((e) => [e.name, e.sets]), [['Barbell row', '2 x 10 @ 50 kg']]);
  assert.match((await tool(planKey, 'change_plan_exercises', { planDay: 'Tuesday', remove: ['barbell row'] })).error, /at least one exercise/);

  // Finished without all of it: the day counts as done, what was left out does not.
  await must('POST', '/api/plan', { ...request, days: days.map((weekday) => ({ weekday, focus: 'custom', muscles: ['chest', 'back', 'biceps'], exercises: ['bench-press', 'lat-pulldown', 'wrist-curl'].map((slug) => ({ ...curl, exerciseId: id(slug) })) })) }, as);
  assert.equal((await tool(planKey, 'get_plan_day')).session.status, 'Today');
  const closed = await tool(planKey, 'close_session');
  assert.deepEqual([closed.status, closed.stillOpen, closed.skipped.length], ['Done', [], 2]);
  const [shut] = await dates(today);
  assert.deepEqual([shut.status, shut.exercises.filter((e) => e.skipped).length], ['done', 2]);
  assert.deepEqual((await tool(planKey, 'close_session', { reopen: true, skipped: ['wrist curl'] })).stillOpen, ['Wrist curl']);
  assert.equal((await tool(planKey, 'close_session', { skipped: ['wrist curl'] })).status, 'Done');

  // One date changed altogether: the week, the other dates and the journal stay as they are.
  const logged = did === 'lat pulldown' ? 'Lat pulldown' : 'Bench press';
  const week = (await must('GET', '/api/plan', undefined, as)).days.map((d) => d.exercises.map((e) => e.name));
  const tired = await tool(planKey, 'edit_session', { startFrom: 'Empty', cardio: [{ machine: 'tapis', minutes: 20, speedKmh: 5 }], put: [{ name: 'cable crunch' }] });
  assert.deepEqual([tired.onlyThisDate, tired.exercises.map((e) => e.name), tired.cardio.map((c) => c.effort.minutes), tired.stillLogged], [true, ['Cable crunch'], [20], [logged]]);
  const ordered = await tool(planKey, 'edit_session', { order: ['treadmill'], replace: [{ out: 'cable crunch', in: 'wrist curl', weightsKg: [5, 5] }] });
  assert.deepEqual([ordered.cardio[0].place, ordered.exercises.map((e) => e.sets)], [1, ['2 x 10 @ 5 kg']]);
  assert.match((await tool(planKey, 'edit_session', { startFrom: 'Empty' })).error, /rest day/);
  const did2 = await tool(planKey, 'edit_session', { startFrom: 'Logged' });
  assert.deepEqual([did2.status, did2.exercises.map((e) => e.name), did2.stillLogged], ['Done', [logged], undefined]);
  assert.deepEqual((await tool(planKey, 'get_plan')).fixedWeek.map((d) => d.exercises.map((e) => e.name)), week);
  const back = await tool(planKey, 'reset_session');
  assert.deepEqual([back.onlyThisDate, back.exercises.length], [undefined, 3]);
  const session = `/api/plan/dates/${today}/session`;
  const byApp = await must('PUT', session, { focus: 'arms', exercises: [curl], cardio: [{ machine: 'treadmill', effort: { minutes: 15 }, at: 0 }] }, as);
  assert.deepEqual([byApp.session.own, byApp.session.focus, byApp.session.cardio[0].at], [true, 'arms', 0]);
  assert.equal((await http('PUT', session, { exercises: [] }, as)).status, 400);
  assert.equal((await must('DELETE', session, undefined, as)).session.own, false);

  // The fixed week: a proposal, a new plan, then days moved, taken out and added.
  const spec = { weeks: 20, days: [{ weekday: 'Monday', session: 'Push', exercises: ['bench press'] }, { weekday: 'Wednesday', session: 'Pull', exercises: ['lat pulldown'], cardio: [{ machine: 'rower', minutes: 10 }] }] };
  const proposal = await tool(planKey, 'create_plan', spec);
  assert.deepEqual([proposal.saved, proposal.fixedWeek.length, (await tool(planKey, 'get_plan')).fixedWeek.length], [false, 2, 7]);
  assert.equal((await tool(planKey, 'create_plan', { ...spec, save: true })).weeks, 20);
  const planned = (r) => r.fixedWeek.map((d) => `${d.planDay} ${d.focus}`);
  assert.deepEqual(planned(await tool(planKey, 'move_plan_session', { planDay: 'Monday', to: 'Wednesday' })), ['Monday Pull', 'Wednesday Push']);
  assert.deepEqual(planned(await tool(planKey, 'move_plan_session', { planDay: 'Monday', to: 'Tuesday' })), ['Tuesday Pull', 'Wednesday Push']);
  assert.deepEqual(planned(await tool(planKey, 'add_plan_session', { day: { weekday: 'Monday', session: 'Legs', exercises: ['squat'] } })), ['Monday Legs', 'Tuesday Pull', 'Wednesday Push']);
  assert.match((await tool(planKey, 'add_plan_session', { day: { weekday: 'Monday', session: 'Legs', exercises: ['squat'] } })).error, /already/);
  assert.deepEqual(planned(await tool(planKey, 'remove_plan_session', { planDay: 'Wednesday' })), ['Monday Legs', 'Tuesday Pull']);
  const settings = await tool(planKey, 'update_plan', { weeks: 30, restSeconds: 60, stepWeeks: 3 });
  assert.deepEqual([settings.weeks, settings.restBetweenSetsSeconds, settings.weeksPerWeight], [30, 60, 3]);
  const tuesday = await tool(planKey, 'change_plan_exercises', { planDay: 'Tuesday', replace: [{ out: 'lat pulldown', in: 'barbell row' }], order: ['rower'] });
  assert.deepEqual([tuesday.exercises.map((e) => e.name), tuesday.cardio[0].place], [['Barbell row'], 1]);
  assert.equal((await must('POST', '/api/plan/days/tuesday/move', { to: 'friday' }, as)).days[1].weekday, 'friday');
  assert.equal((await must('PATCH', '/api/plan', { bodyWeightKg: 75 }, as)).bodyWeightKg, 75);

  const second = await must('POST', '/api/plan', { ...request, days: request.days.slice(0, 2), weeks: 12 }, as);
  assert.equal(second.days.length, 2);
  assert.equal((await http('DELETE', '/api/plan', undefined, as)).status, 204);
  assert.equal((await http('GET', '/api/plan', undefined, as)).status, 204);
});
await check('two linked accounts read each other, and change only their own', async () => {
  const join = async (name) => {
    const { accessToken: as, user } = await must('POST', '/api/auth/register', { email: `link-${name}-${Date.now()}@example.com`, password, displayName: name, language: 'en' });
    return { as, ...user };
  };
  const [ann, bea, cat] = [await join('Ann'), await join('Bea'), await join('Cat')];
  const see = (who, whose, path, method = 'GET', body) => http(method, path, body, who.as, { 'X-Profile': whose.id });
  await must('POST', '/api/workouts/log', { text: 'squat 50kg 10 reps 3 sets' }, bea.as);
  const own = (await must('POST', '/api/exercises/own', { name: 'Bea twist', muscle: 'abs', equipment: 'machine' }, bea.as)).id;

  assert.equal((await http('POST', '/api/links', { email: 'nobody@example.com' }, ann.as)).status, 404);
  assert.equal((await http('POST', '/api/links', { email: ann.email }, ann.as)).status, 400);
  const link = await must('POST', '/api/links', { email: bea.email }, ann.as);
  assert.deepEqual([link.status, link.name, link.userId], ['sent', 'Bea', bea.id]);
  // Asked is not accepted, and nobody accepts for another.
  assert.equal((await see(ann, bea, '/api/board')).status, 403);
  assert.equal((await http('POST', `/api/links/${link.id}/accept`, undefined, ann.as)).status, 404);
  assert.equal((await http('POST', `/api/links/${link.id}/accept`, undefined, cat.as)).status, 404);
  assert.equal((await must('GET', '/api/links', undefined, bea.as))[0].status, 'received');
  assert.equal((await must('POST', `/api/links/${link.id}/accept`, undefined, bea.as)).status, 'linked');

  const dates = `from=${day(-7)}&to=${day(7)}`;
  for (const path of ['/api/board', '/api/stats', `/api/workouts?${dates}`, `/api/workouts/${day(0)}`, '/api/plan', `/api/plan/dates?${dates}`, '/api/exercises', `/api/exercises/${own}`, '/api/cardio']) {
    assert.ok((await see(ann, bea, path)).status < 300, path);
    assert.equal((await see(cat, bea, path)).status, 403, path);
  }
  assert.equal((await see(ann, bea, '/api/board')).data.lastWorkout.exercises.length, 1);
  assert.equal((await see(bea, ann, '/api/board')).data.lastWorkout, undefined);
  assert.equal((await must('GET', '/api/board', undefined, ann.as)).lastWorkout, undefined);
  for (const [method, path, body] of [
    ['POST', '/api/workouts/log', { text: 'squat 90kg 1 rep' }], ['DELETE', `/api/workouts/${day(0)}`], ['DELETE', `/api/exercises/${own}`], ['DELETE', '/api/plan'],
    ['PUT', `/api/cardio/${link.id}`, { machine: 'treadmill', date: day(0), effort: { minutes: 10 } }], ['PUT', '/api/me', { displayName: 'x' }], ['GET', '/api/me'], ['GET', '/api/me/export.csv'], ['GET', '/api/me/figure'], ['GET', '/api/api-keys'], ['GET', '/api/links'],
  ]) assert.equal((await see(ann, bea, path, method, body)).status, 403, `${method} ${path}`);
  assert.equal((await must('GET', `/api/workouts/${day(0)}`, undefined, bea.as)).setCount, 3);

  // Either side ends it at once.
  assert.equal((await http('DELETE', `/api/links/${link.id}`, undefined, cat.as)).status, 404);
  await must('DELETE', `/api/links/${link.id}`, undefined, bea.as);
  assert.equal((await see(ann, bea, '/api/board')).status, 403);
  assert.deepEqual(await must('GET', '/api/links', undefined, ann.as), []);
  // Both asking is both agreeing.
  await must('POST', '/api/links', { email: bea.email }, ann.as);
  assert.equal((await must('POST', '/api/links', { email: ann.email.toUpperCase() }, bea.as)).status, 'linked');
});
await check('refresh tokens rotate, a lost answer is forgiven, a new password closes everything', async () => {
  const next = await must('POST', '/api/auth/refresh', { refreshToken: session.refreshToken });
  assert.notEqual(next.refreshToken, session.refreshToken);
  await must('POST', '/api/auth/refresh', { refreshToken: session.refreshToken });
  await must('POST', '/api/auth/change-password', { currentPassword: password, newPassword: 'smoke-test-2' }, token);
  for (const refreshToken of [session.refreshToken, next.refreshToken])
    assert.equal((await http('POST', '/api/auth/refresh', { refreshToken })).status, 401);
});
await check('a revoked key stops working', async () => {
  const [k] = await must('GET', '/api/api-keys', undefined, token);
  await must('DELETE', `/api/api-keys/${k.id}`, undefined, token);
  assert.equal((await mcp(key, 'tools/list')).httpStatus, 401);
});

console.log(`${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
