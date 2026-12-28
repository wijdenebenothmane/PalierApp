import 'dart:math';

import 'body.dart';
import 'move.dart';
import 'pose.dart';
import 'props.dart';
import 'rig.dart';
import 'space.dart';
import 'stage.dart';

/// On the knees, the thighs leaning forward by [angle].
Pose _kneeling(double angle, {double lean = 0, double round = 0, double neck = 0, double shrug = 0}) {
  const knee = V3(0.10, 0.065, 0);
  final hip = V3(0, knee.y + thighLength * cos(rad(angle)), thighLength * sin(rad(angle)));
  final p = Pose(hip: hip, lean: lean, round: round, neck: neck, shrug: shrug);
  p.legs = through(p.hipJoint(1), knee, const V3(0.10, 0.075, -0.43), toes: const V3(0, -0.45, -1), sole: const V3(0, 1, -0.45));
  return p;
}

void _mat(Gear g, double from, double to) => g.box(V3(0, 0.008, (from + to) / 2), 0.62, 0.016, to - from, Paints.pad, round: 0.005);

final coreMoves = <Move>[
  Move(
    'cable-crunch',
    yaw: 68,
    path: false,
    works: const [Region.abs],
    helps: const [Region.obliques],
    act: (k) {
      final hinge = k.by(Flaw.swing, 1) * k.t;
      final p = _kneeling(lerp(-6, -22, k.t) - 34 * hinge, lean: lerp(14, 30, k.t) + 46 * hinge, round: lerp(6, 74, k.t) - 62 * hinge, neck: k.at(4, 18));
      p.arms = Arm(p.head(const V3(0.115, 0.10, 0.075)), elbow: p.chest.r(const V3(0.35, -0.3, 1)), thumb: p.head.r(const V3(0.1, -1, 0)));
      final link = p.head(const V3(0, 0.30, 0.05));
      final g = Gear()
        ..cable(link, const V3(0, 2.02, 0.52))
        ..column(const V3(0, 2.02, 0.52), back: 0.12)
        ..stack(const V3(0, 0, 0.80), k.t * 0.26);
      _mat(g, -0.55, 0.26);
      for (final s in [1, -1]) {
        g
          ..rod(p.grip(s), link, 0.012, Paints.pad)
          ..rod(p.grip(s) - p.handle(s) * (s * 0.055), p.grip(s) + p.handle(s) * (s * 0.055), 0.016, Paints.dark);
      }
      return Shot(p, g);
    },
    setup: ('On your knees facing the pulley, rope on each side of the head.', 'À genoux face à la poulie, corde de chaque côté de la tête.'),
    go: ('Curl the ribs towards the hips, rounding the back, and breathe out fully.', 'Enroulez les côtes vers le bassin, dos rond, et soufflez à fond.'),
    back: ('Unroll slowly until you feel the belly stretch.', 'Déroulez lentement jusqu\'à sentir le ventre s\'étirer.'),
    wrong: const [
      Mistake(Flaw.swing, Spot.hips, ('Bowing with a flat back', 'Se pencher dos plat'), ('The hips stay still. It is the spine that curls.', 'Les hanches ne bougent pas. C\'est la colonne qui s\'enroule.')),
      Mistake(Flaw.rush, Spot.shoulders, ('Letting the stack pull you up', 'Se laisser remonter par la charge'), ('Unroll in two seconds, one vertebra at a time.', 'Déroulez en deux secondes, une vertèbre après l\'autre.')),
    ],
  ),
  Move(
    'crunch',
    yaw: 66,
    pitch: 14,
    path: false,
    works: const [Region.abs],
    helps: const [Region.obliques],
    act: (k) {
      final pull = k.by(Flaw.neck, 1) * k.t;
      final p = Pose(hip: const V3(0, 0.12, 0), lean: k.at(-88, -86), round: k.at(0, 36) - 12 * pull, neck: k.at(-2, 10) + 40 * pull)..legs = foot(0.14, 0.40, kneeOut: 0.12);
      if (k.flaw == Flaw.neck) {
        p.arms = Arm(p.head(const V3(0.06, 0.14, -0.11)), elbow: p.chest.r(const V3(0.7, 0.2, 1)), thumb: p.head.r(const V3(0, -1, 0)), open: true);
      } else {
        p.arms = onChest(p);
      }
      final g = Gear();
      _mat(g, -0.82, 0.50);
      return Shot(p, g);
    },
    setup: ('Lying down, knees bent, lower back pressed into the floor.', 'Allongé, genoux pliés, bas du dos plaqué au sol.'),
    go: ('Breathe out and roll the shoulders off the floor, ribs towards the hips.', 'Soufflez et décollez les épaules, côtes vers le bassin.'),
    back: ('Lower slowly without letting the head rest.', 'Redescendez lentement sans reposer la tête.'),
    wrong: const [
      Mistake(Flaw.neck, Spot.neck, ('Pulling on the neck', 'Tirer sur la nuque'), ('Keep a fist of space under the chin. Hands on the chest help.', 'Gardez l\'espace d\'un poing sous le menton. Mains sur la poitrine, c\'est plus sûr.')),
      Mistake(Flaw.rush, Spot.shoulders, ('Dropping back down', 'Se laisser retomber'), ('Take two seconds to roll back to the floor.', 'Prenez deux secondes pour dérouler jusqu\'au sol.')),
    ],
  ),
  Move(
    'hanging-leg-raise',
    yaw: 64,
    pitch: 4,
    path: false,
    works: const [Region.abs],
    helps: const [Region.quads, Region.forearms, Region.obliques],
    act: (k) {
      final sway = k.by(Flaw.swing, 1);
      final tuck = part(k.t, 0.35, 1);
      final p = Pose(hip: V3(0, k.at(1.143, 1.173), lerp(0, 0.10, tuck) - 0.20 * sway * k.t + 0.16 * sway * (1 - k.t)), lean: lerp(0, -34, tuck) - sway * 16 * (1 - 2 * k.t), round: lerp(0, 38, tuck), neck: 4, shrug: 0.035 + k.by(Flaw.shrug, 0.03));
      final a = k.at(sway > 0 ? -30 : -4, k.flaw == Flaw.half ? 90 : 96);
      final knee = p.hipJoint(1) + swing(a + 6) * thighLength;
      p.legs = through(p.hipJoint(1), knee, knee + swing(a - 10) * shinLength, follow: 122);
      p.arms = const Arm(V3(0.24, 2.25, 0.02), elbow: V3(1, 0, -0.4), thumb: over);
      final g = Gear()..rod(const V3(-0.62, 2.25, 0.02), const V3(0.62, 2.25, 0.02), 0.017, Paints.steel);
      for (final s in [1.0, -1.0]) {
        g
          ..box(V3(s * 0.64, 1.15, 0.02), 0.07, 2.3, 0.07, Paints.frame)
          ..box(V3(s * 0.64, 0.025, 0.02), 0.10, 0.05, 0.7, Paints.frame);
      }
      g.outline.add(const V3(0.1, 2.30, 0));
      return Shot(p, g);
    },
    setup: ('Hang with long arms, shoulders active, legs together.', 'Suspendu bras longs, épaules actives, jambes serrées.'),
    go: ('Raise the legs and curl the pelvis towards the ribs at the top.', 'Montez les jambes et enroulez le bassin vers les côtes en haut.'),
    back: ('Lower slowly and stop the swing before the next rep.', 'Redescendez lentement et stoppez le balancement avant de repartir.'),
    wrong: const [
      Mistake(Flaw.swing, Spot.hips, ('Swinging like a pendulum', 'Se balancer comme un pendule'), ('Start each rep from a dead stop. Bend the knees if it is too hard.', 'Repartez de l\'arrêt à chaque fois. Pliez les genoux si c\'est trop dur.')),
      Mistake(Flaw.half, Spot.feet, ('Stopping halfway up', 'S\'arrêter à mi-hauteur'), ('Bend the knees and bring them to the chest instead.', 'Pliez les genoux et amenez-les à la poitrine.')),
    ],
  ),
  Move(
    'ab-wheel',
    names: const (('Rolling out', 'En déroulant'), ('Coming back', 'Au retour')),
    yaw: 66,
    pitch: 12,
    lowerFirst: true,
    works: const [Region.abs],
    helps: const [Region.lats, Region.obliques],
    act: (k) {
      final sag = k.by(Flaw.arch, 1) * k.t;
      final p = _kneeling(k.at(-4, 60) + 6 * sag, lean: k.at(60, 70) + 14 * sag, round: k.at(26, 10) - 40 * sag, neck: k.at(-8, -14));
      const height = 0.10;
      final s = p.shoulder(1), reach = 0.60;
      final z = s.z + sqrt(max(0.0, reach * reach - (s.y - height) * (s.y - height) - 0.01));
      p.arms = Arm(V3(0.10, height, min(z, k.at(0.46, 1.6))), elbow: const V3(0.6, 0.6, -1), thumb: over);
      final c = (p.grip(1) + p.grip(-1)) * 0.5;
      final g = Gear()
        ..rod(c - const V3(0.17, 0, 0), c + const V3(0.17, 0, 0), 0.015, Paints.dark)
        ..disc(c, V3.left, 0.10, 0.055, Paints.iron)
        ..disc(c, V3.left, 0.045, 0.075, Paints.steel);
      _mat(g, -0.55, 0.20);
      return Shot(p, g);
    },
    setup: ('On your knees, wheel under the shoulders, back slightly rounded, glutes tight.', 'À genoux, roue sous les épaules, dos légèrement rond, fessiers serrés.'),
    go: ('Roll forward slowly, only as far as the back stays firm.', 'Roulez vers l\'avant lentement, tant que le dos reste solide.'),
    back: ('Pull the wheel back by squeezing the belly, not the hips.', 'Ramenez la roue en serrant le ventre, pas en reculant les hanches.'),
    wrong: const [
      Mistake(Flaw.arch, Spot.back, ('Lower back collapsing', 'Bas du dos qui s\'effondre'), ('Shorten the roll. Go further only when the back stays rounded.', 'Raccourcissez le trajet. N\'allez plus loin que si le dos reste rond.')),
      Mistake(Flaw.half, Spot.hands, ('Barely rolling out', 'Rouler à peine'), ('Add a few centimetres every week: that is your progression here.', 'Gagnez quelques centimètres chaque semaine : c\'est votre progression ici.')),
    ],
  ),
];
