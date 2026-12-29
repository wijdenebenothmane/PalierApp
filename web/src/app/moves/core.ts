import { Mistake, Move, Shot } from './move';
import { Arm, Pose, shinLength, thighLength } from './pose';
import { Gear, Paints } from './props';
import { foot, onChest, over, swing, through } from './rig';
import { V3, cos, lerp, max, min, part, rad, sin, sqrt, tap } from './space';

export const kneeling = (angle: number, { lean = 0, round = 0, neck = 0, shrug = 0 }: { lean?: number; round?: number; neck?: number; shrug?: number } = {}) => {
  const knee = new V3(0.1, 0.065, 0);
  const hip = new V3(0, knee.y + thighLength * cos(rad(angle)), thighLength * sin(rad(angle)));
  const p = new Pose({ hip, lean, round, neck, shrug });
  p.legs = through(p.hipJoint(1), knee, new V3(0.1, 0.075, -0.43), { toes: new V3(0, -0.45, -1), sole: new V3(0, 1, -0.45) });
  return p;
};

export const mat = (g: Gear, from: number, to: number) => g.box(new V3(0, 0.008, (from + to) / 2), 0.62, 0.016, to - from, Paints.pad, { round: 0.005 });

export const coreMoves = [
  new Move('cable-crunch', {
    yaw: 68,
    path: false,
    works: ['abs'],
    helps: ['obliques'],
    act: (k) => {
      const hinge = k.by('swing', 1) * k.t;
      const p = kneeling(lerp(-6, -22, k.t) - 34 * hinge, { lean: lerp(14, 30, k.t) + 46 * hinge, round: lerp(6, 74, k.t) - 62 * hinge, neck: k.at(4, 18) });
      p.arms = new Arm(p.head.of(new V3(0.115, 0.1, 0.075)), { elbow: p.chest.r.of(new V3(0.35, -0.3, 1)), thumb: p.head.r.of(new V3(0.1, -1, 0)) });
      const link = p.head.of(new V3(0, 0.3, 0.05));
      const g = new Gear()
        .cable(link, new V3(0, 2.02, 0.52))
        .column(new V3(0, 2.02, 0.52), { back: 0.12 })
        .stack(new V3(0, 0, 0.8), k.t * 0.26);
      mat(g, -0.55, 0.26);
      for (const s of [1, -1]) {
        g.rod(p.grip(s), link, 0.012, Paints.pad).rod(p.grip(s).sub(p.handle(s).mul(s * 0.055)), p.grip(s).add(p.handle(s).mul(s * 0.055)), 0.016, Paints.dark);
      }
      return new Shot(p, g);
    },
    setup: ['On your knees facing the pulley, rope on each side of the head.', 'À genoux face à la poulie, corde de chaque côté de la tête.'],
    go: ['Curl the ribs towards the hips, rounding the back, and breathe out fully.', 'Enroulez les côtes vers le bassin, dos rond, et soufflez à fond.'],
    back: ['Unroll slowly until you feel the belly stretch.', "Déroulez lentement jusqu'à sentir le ventre s'étirer."],
    wrong: [
      new Mistake(
        'swing',
        'hips',
        ['Bowing with a flat back', 'Se pencher dos plat'],
        ['The hips stay still. It is the spine that curls.', "Les hanches ne bougent pas. C'est la colonne qui s'enroule."],
      ),
      new Mistake(
        'rush',
        'shoulders',
        ['Letting the stack pull you up', 'Se laisser remonter par la charge'],
        ['Unroll in two seconds, one vertebra at a time.', "Déroulez en deux secondes, une vertèbre après l'autre."],
      ),
    ],
  }),

  new Move('crunch', {
    yaw: 66,
    pitch: 14,
    path: false,
    works: ['abs'],
    helps: ['obliques'],
    act: (k) => {
      const pull = k.by('neck', 1) * k.t;
      const p = tap(new Pose({ hip: new V3(0, 0.12, 0), lean: k.at(-88, -86), round: k.at(0, 36) - 12 * pull, neck: k.at(-2, 10) + 40 * pull }), (it) => {
        it.legs = foot(0.14, 0.4, { kneeOut: 0.12 });
      });
      if (k.flaw === 'neck') {
        p.arms = new Arm(p.head.of(new V3(0.06, 0.14, -0.11)), { elbow: p.chest.r.of(new V3(0.7, 0.2, 1)), thumb: p.head.r.of(new V3(0, -1, 0)), open: true });
      } else {
        p.arms = onChest(p);
      }
      const g = new Gear();
      mat(g, -0.82, 0.5);
      return new Shot(p, g);
    },
    setup: ['Lying down, knees bent, lower back pressed into the floor.', 'Allongé, genoux pliés, bas du dos plaqué au sol.'],
    go: ['Breathe out and roll the shoulders off the floor, ribs towards the hips.', 'Soufflez et décollez les épaules, côtes vers le bassin.'],
    back: ['Lower slowly without letting the head rest.', 'Redescendez lentement sans reposer la tête.'],
    wrong: [
      new Mistake(
        'neck',
        'neck',
        ['Pulling on the neck', 'Tirer sur la nuque'],
        ['Keep a fist of space under the chin. Hands on the chest help.', "Gardez l'espace d'un poing sous le menton. Mains sur la poitrine, c'est plus sûr."],
      ),
      new Mistake('rush', 'shoulders', ['Dropping back down', 'Se laisser retomber'], ['Take two seconds to roll back to the floor.', "Prenez deux secondes pour dérouler jusqu'au sol."]),
    ],
  }),

  new Move('hanging-leg-raise', {
    yaw: 64,
    pitch: 4,
    path: false,
    works: ['abs'],
    helps: ['quads', 'forearms', 'obliques'],
    act: (k) => {
      const sway = k.by('swing', 1);
      const tuck = part(k.t, 0.35, 1);
      const p = new Pose({
        hip: new V3(0, k.at(1.143, 1.173), lerp(0, 0.1, tuck) - 0.2 * sway * k.t + 0.16 * sway * (1 - k.t)),
        lean: lerp(0, -34, tuck) - sway * 16 * (1 - 2 * k.t),
        round: lerp(0, 38, tuck),
        neck: 4,
        shrug: 0.035 + k.by('shrug', 0.03),
      });
      const a = k.at(sway > 0 ? -30 : -4, k.flaw === 'half' ? 90 : 96);
      const knee = p.hipJoint(1).add(swing(a + 6).mul(thighLength));
      p.legs = through(p.hipJoint(1), knee, knee.add(swing(a - 10).mul(shinLength)), { follow: 122 });
      p.arms = new Arm(new V3(0.24, 2.25, 0.02), { elbow: new V3(1, 0, -0.4), thumb: over });
      const g = new Gear().rod(new V3(-0.62, 2.25, 0.02), new V3(0.62, 2.25, 0.02), 0.017, Paints.steel);
      for (const s of [1, -1]) {
        g.box(new V3(s * 0.64, 1.15, 0.02), 0.07, 2.3, 0.07, Paints.frame).box(new V3(s * 0.64, 0.025, 0.02), 0.1, 0.05, 0.7, Paints.frame);
      }
      g.outline.push(new V3(0.1, 2.3, 0));
      return new Shot(p, g);
    },
    setup: ['Hang with long arms, shoulders active, legs together.', 'Suspendu bras longs, épaules actives, jambes serrées.'],
    go: ['Raise the legs and curl the pelvis towards the ribs at the top.', 'Montez les jambes et enroulez le bassin vers les côtes en haut.'],
    back: ['Lower slowly and stop the swing before the next rep.', 'Redescendez lentement et stoppez le balancement avant de repartir.'],
    wrong: [
      new Mistake(
        'swing',
        'hips',
        ['Swinging like a pendulum', 'Se balancer comme un pendule'],
        ['Start each rep from a dead stop. Bend the knees if it is too hard.', "Repartez de l'arrêt à chaque fois. Pliez les genoux si c'est trop dur."],
      ),
      new Mistake('half', 'feet', ['Stopping halfway up', "S'arrêter à mi-hauteur"], ['Bend the knees and bring them to the chest instead.', 'Pliez les genoux et amenez-les à la poitrine.']),
    ],
  }),

  new Move('ab-wheel', {
    names: [
      ['Rolling out', 'En déroulant'],
      ['Coming back', 'Au retour'],
    ],
    yaw: 66,
    pitch: 12,
    lowerFirst: true,
    works: ['abs'],
    helps: ['lats', 'obliques'],
    act: (k) => {
      const sag = k.by('arch', 1) * k.t;
      const p = kneeling(k.at(-4, 60) + 6 * sag, { lean: k.at(60, 70) + 14 * sag, round: k.at(26, 10) - 40 * sag, neck: k.at(-8, -14) });
      const height = 0.1;
      const s = p.shoulder(1),
        reach = 0.6;
      const z = s.z + sqrt(max(0, reach * reach - (s.y - height) * (s.y - height) - 0.01));
      p.arms = new Arm(new V3(0.1, height, min(z, k.at(0.46, 1.6))), { elbow: new V3(0.6, 0.6, -1), thumb: over });
      const c = p.grip(1).add(p.grip(-1)).mul(0.5);
      const g = new Gear()
        .rod(c.sub(new V3(0.17, 0, 0)), c.add(new V3(0.17, 0, 0)), 0.015, Paints.dark)
        .disc(c, V3.left, 0.1, 0.055, Paints.iron)
        .disc(c, V3.left, 0.045, 0.075, Paints.steel);
      mat(g, -0.55, 0.2);
      return new Shot(p, g);
    },
    setup: ['On your knees, wheel under the shoulders, back slightly rounded, glutes tight.', 'À genoux, roue sous les épaules, dos légèrement rond, fessiers serrés.'],
    go: ['Roll forward slowly, only as far as the back stays firm.', "Roulez vers l'avant lentement, tant que le dos reste solide."],
    back: ['Pull the wheel back by squeezing the belly, not the hips.', 'Ramenez la roue en serrant le ventre, pas en reculant les hanches.'],
    wrong: [
      new Mistake(
        'arch',
        'back',
        ['Lower back collapsing', "Bas du dos qui s'effondre"],
        ['Shorten the roll. Go further only when the back stays rounded.', "Raccourcissez le trajet. N'allez plus loin que si le dos reste rond."],
      ),
      new Mistake(
        'half',
        'hands',
        ['Barely rolling out', 'Rouler à peine'],
        ['Add a few centimetres every week: that is your progression here.', "Gagnez quelques centimètres chaque semaine : c'est votre progression ici."],
      ),
    ],
  }),
];
