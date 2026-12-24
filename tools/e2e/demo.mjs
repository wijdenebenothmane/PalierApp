// Fills a demo account with ten weeks of believable training: node tools/e2e/demo.mjs [en|fr]
// Sign in with demo-en@example.com or demo-fr@example.com, password demo-palier-1. Local use only.
import { API, day, http, must } from './client.mjs';

if (!/localhost|127\.0\.0\.1/.test(API)) throw new Error('Demo data is for a local server only.');
const language = process.argv[2] === 'fr' ? 'fr' : 'en';
const email = `demo-${language}@example.com`, password = 'demo-palier-1';

let session = await http('POST', '/api/auth/login', { email, password });
if (session.status !== 200) session = await http('POST', '/api/auth/register', { email, password, displayName: 'Sam', language });
const token = session.data.accessToken;
await must('PUT', '/api/me', { language, weeklySessionsGoal: 3 }, token);

const find = async (name) => {
  const [first] = await must('GET', `/api/exercises?search=${encodeURIComponent(name)}`, undefined, token);
  if (!first) throw new Error(`Not in the catalogue: ${name}`);
  return first.id;
};

// Per exercise: how many days ago each weight began, then the reps of the latest sessions (oldest first).
const plan = {
  pull: {
    offsets: [-1, -4, -8, -11, -15, -18, -22, -25, -29, -32, -36, -39, -43, -46, -50, -57, -64],
    exercises: [
      ['lat pull down', [[-70, 47.5], [-46, 50], [-32, 55], [-18, 60]], [[10, 10, 9], [10, 10, 10], [11, 10, 10], [11, 11, 10]]],
      ['long pull', [[-70, 30], [-43, 35], [-25, 40], [-8, 42.5]], [[10, 9, 8], [10, 10, 9], [11, 10, 10]]],
      ['lat pullover', [[-70, 7.5], [-29, 10]], [[13, 12, 12], [15, 14, 13], [15, 15, 15]]],
      ['face pull', [[-70, 7.5], [-22, 10]], [[15, 15, 14], [16, 15, 15], [17, 16, 15]]],
      ['hammer curl', [[-70, 10], [-36, 12]], [[8, 7, 6], [7, 7, 6], [7, 6, 6]]],
    ],
  },
  push: {
    offsets: [-2, -6, -9, -13, -16, -20, -23, -27, -30, -37, -44, -51, -58, -65],
    exercises: [
      ['bench press', [[-70, 50], [-44, 55], [-27, 57.5], [-9, 60]], [[6, 5, 5], [6, 6, 6], [7, 6, 6]]],
      ['lateral raise', [[-70, 6], [-30, 7], [-13, 8]], [[18, 17, 16], [20, 20, 20]]],
      ['triceps pushdown', [[-70, 15], [-37, 17.5], [-16, 20]], [[12, 11, 10], [12, 12, 11], [13, 12, 12]]],
    ],
  },
  legs: {
    offsets: [-3, -10, -17, -24, -31, -38, -45, -52, -59],
    exercises: [
      ['squat', [[-70, 60], [-45, 65], [-31, 70], [-10, 75]], [[6, 5, 5], [7, 6, 6]]],
      ['leg press', [[-70, 100], [-38, 110], [-17, 120]], [[10, 10, 9], [11, 10, 10], [12, 11, 10]]],
      ['romanian deadlift', [[-70, 50], [-31, 55], [-24, 60]], [[8, 8, 7], [8, 8, 8], [9, 8, 8]]],
    ],
  },
  // Dropped weeks ago: shows as "not trained lately".
  old: { offsets: [-41, -48, -55], exercises: [['db shoulder press', [[-70, 16]], [[10, 9, 8]]]] },
};

const days = new Map();
for (const { offsets, exercises } of Object.values(plan)) {
  for (const [name, weights, latest] of exercises) {
    const exerciseId = await find(name);
    for (const [i, offset] of offsets.entries()) {
      const [, weightKg] = weights.findLast(([from]) => from <= offset);
      const reps = latest[latest.length - 1 - i] ?? [10, 9, 8].map((r) => r + (i % 2));
      const sets = reps.map((r) => ({ weightKg, reps: r }));
      if (['squat', 'bench press'].includes(name)) sets.unshift({ weightKg: weightKg / 2, reps: 10, isWarmup: true });
      days.set(offset, [...(days.get(offset) ?? []), { exerciseId, sets }]);
    }
  }
}
for (const [offset, exercises] of days) await must('PUT', `/api/workouts/${day(offset)}`, { exercises }, token);

const board = await must('GET', '/api/board', undefined, token);
for (const p of board.exercises) console.log(p.status.padEnd(9), p.name.padEnd(28), p.currentWeightKg, '->', p.nextWeightKg, `(${p.daysAtWeight} days)`);
console.log(`${days.size} workouts for ${email}, password ${password}`);
