import 'dart:math';

import 'body.dart';
import 'faults.dart';
import 'move.dart';
import 'pose.dart';
import 'props.dart';
import 'rig.dart';
import 'space.dart';
import 'stage.dart';
import 'stations.dart';

/// Squats. t = 0 standing, 1 at the bottom.
Pose _squat(Take k, {double depth = 0.495, double back = -0.215, double lean = 41, double feet = 0.17, double out = 20, double footZ = 0, double startLean = 3}) {
  final heels = k.by(Flaw.heels, 1) * part(k.t, 0.25, 1), drop = part(k.t, 0, 1) * 0.4 + k.t * 0.6;
  final p = Pose(
    hip: V3(0, lerp(0.945, depth + 0.02 * heels, k.t), lerp(0, back + 0.13 * heels, drop)),
    lean: lerp(startLean, lean + 6 * heels, drop) + k.by(Flaw.swing, 30 * k.t),
    round: k.by(Flaw.roundBack, 40 * k.t),
    neck: lerp(0, -lean * 0.42, drop),
  );
  if (heels > 0) {
    p.legs = onToes(feet, footZ + 0.115, 26 * heels, kneeOut: 0.35);
  } else {
    p.legs = foot(feet, footZ, out: out, kneeOut: 0.46, k: k);
  }
  return p;
}

/// Lower legs turning around the knees of someone sitting or lying.
V3 _shin(V3 knee, double angle, {double x = 0}) => knee + swing(angle) * shinLength + V3(x, 0, 0);

void _hold(Pose p, V3 grip, {V3 elbow = const V3(0.3, 0.2, -1), V3 thumb = ahead}) => p.arms = Arm(grip, elbow: elbow, thumb: thumb);

/// Machines where one sits and opens or closes the knees.
Shot _knees(Take k, {required bool opening}) {
  final p = seated(k, y: 0.53, lean: -16 + k.by(Flaw.swing, 34 * k.t), legs: false);
  final a = rad(opening ? k.at(4, 40) : k.at(42, 4)), rest = rad(opening ? 4 : 42);
  Leg at(double a) {
    final knee = p.hipJoint(1) + V3(sin(a), 0.02, cos(a)) * thighLength;
    return through(p.hipJoint(1), knee, V3(knee.x + 0.02, 0.17, knee.z + 0.10), toes: V3(sin(a) * 0.7, 0.05, 1));
  }

  p.legs = at(a);
  _hold(p, V3(0.245, 0.47, 0.03));
  final still = seated(const Take(0), y: 0.53, lean: -16);
  final g = Gear()
    ..stool(p.hip, back: 0.14, front: 0.20)
    ..backrest(still, from: 0.03, to: 0.58)
    ..rod(const V3(0, 0.38, -0.12), const V3(0, 0.38, -0.40), 0.024, Paints.frame)
    ..box(const V3(0, 0.74, -0.40), 0.09, 1.48, 0.09, Paints.frame)
    ..rod(const V3(0, 0.36, 0.05), const V3(0, 0.36, 0.30), 0.03, Paints.frame)
    ..stack(const V3(0, 0, -0.58), k.t * 0.30);
  for (final s in [1.0, -1.0]) {
    final leg = p.legFrames[s > 0 ? 0 : 1], side = opening ? 1.0 : -1.0;
    final out = leg.thigh.r.x * (s * side);
    final c = leg.knee + (p.hipJoint(s.toInt()) - leg.knee) * 0.16 + out * 0.105;
    g
      ..box(c, 0.05, 0.20, 0.17, Paints.pad, r: M3(out, V3.up, out.cross(V3.up)), round: 0.02)
      ..rod(c + V3(0, -0.06, 0), V3(s * 0.05, 0.34, 0.06), 0.018, Paints.dark)
      ..box(leg.foot(const V3(0, -0.10, 0.06)), 0.11, 0.03, 0.26, Paints.dark, r: leg.foot.r)
      ..rod(leg.foot(const V3(0, -0.11, 0)), V3(s * 0.05, 0.34, 0.06), 0.014, Paints.dark)
      ..rod(p.grip(s.toInt()) - const V3(0, 0, 0.07), p.grip(s.toInt()) + const V3(0, 0, 0.07), 0.016, Paints.dark);
  }
  g.outline.add(V3(sin(rest) * 0.4, 0.5, 0.4));
  return Shot(p, g);
}

const _heelsUp = Mistake(Flaw.heels, Spot.feet, ('Heels lifting', 'Talons qui décollent'), ('Keep the whole foot on the floor. Weight over the middle of the foot.', 'Gardez tout le pied au sol, le poids au milieu du pied.'));
const _shallow = Mistake(Flaw.half, Spot.knees, ('Stopping high', 'S\'arrêter trop haut'), ('Go down until the thighs are at least level with the floor. Lighten if needed.', 'Descendez jusqu\'à avoir les cuisses au moins parallèles au sol. Allégez s\'il le faut.'));
const _hipsLifting = Mistake(Flaw.sag, Spot.hips, ('Hips leaving the pad', 'Bassin qui décolle'), ('Press the hips into the pad and take some weight off.', 'Plaquez le bassin contre le coussin et allégez un peu.'));
const _legRush = Mistake(Flaw.rush, Spot.feet, ('Letting the weight drop', 'Laisser retomber la charge'), ('Count two full seconds on the way back.', 'Comptez deux vraies secondes au retour.'));
const _legHalf = Mistake(Flaw.half, Spot.feet, ('Stopping halfway', 'S\'arrêter à mi-chemin'), ('Lighten the load until you can finish every rep.', 'Allégez jusqu\'à pouvoir finir chaque répétition.'));

/// The hips push a bar up, on the [rails] of a Smith machine or not.
Shot hipThrust(Take k, {bool rails = false}) {
  final arch = k.by(Flaw.arch, 1) * k.t;
  final lean = k.at(-50, -91) - 6 * arch;
  final up = M3.pitch(rad(lean)).y;
  final hip = const V3(0, 0.525, -0.44) - up * 0.40 + V3(0, 0.05 * arch, 0);
  final p = Pose(hip: hip, lean: lean + 16 * arch, round: k.at(6, 0) - 44 * arch, neck: k.at(18, 30) - 60 * arch)
    ..legs = foot(0.15, k.flaw == Flaw.drift ? 0.62 : 0.43, out: 16, kneeOut: 0.35, k: k);
  final bar = hip + p.pelvis.r(const V3(0, 0.025, 0.155));
  p.arms = Arm(V3(0.34, bar.y, bar.z), elbow: const V3(1, -0.5, -0.1), thumb: over);
  final g = Gear()
    ..pad(const V3(-0.50, 0.425, -0.62), const V3(0.50, 0.425, -0.62), V3.up, width: 0.28)
    ..rod(const V3(-0.36, 0.355, -0.62), const V3(-0.36, 0.03, -0.62), 0.025, Paints.frame)
    ..rod(const V3(0.36, 0.355, -0.62), const V3(0.36, 0.03, -0.62), 0.025, Paints.frame)
    ..rod(bar - const V3(0.17, 0, 0), bar + const V3(0.17, 0, 0), 0.045, Paints.pad, around: 14)
    ..bar(p, k);
  if (rails) smith(g, V3(0, bar.y, -0.06), post: 0.40);
  return Shot(p, g);
}

/// The leg press. With [calves], only the ankles move.
Shot legPress(Take k, {double feet = 0.15, double knees = 0.42, bool calves = false}) {
  final tuck = k.by(Flaw.roundBack, 1) * k.t;
  const u = V3(0, 0.707, 0.707);
  final p = Pose(hip: V3(0, 0.40 + 0.09 * tuck, -0.30 + 0.05 * tuck), lean: -46 - 22 * tuck, round: 34 * tuck, neck: 24);
  final base = const V3(0, 0.40, -0.30);
  final tip = M3.pitch(rad(calves ? k.at(-16, 32) : 0));
  final ankle = base + u * (calves ? 0.838 - k.by(Flaw.lock, 0.12 * (1 - k.t)) : k.at(0.838, 0.44 - 0.05 * tuck)) + const V3(0, 0.707, -0.707) * (calves ? 0.03 : k.at(0.03, 0.08));
  p.legs = Leg(ankle + V3(feet, 0, 0), knee: V3(knees + k.by(Flaw.kneesIn, -1.45), 0.75, -0.65), toes: tip(const V3(0.22, 0.707, -0.707)), sole: tip(u));
  _hold(p, const V3(0.26, 0.40, -0.20), elbow: const V3(0.5, -0.2, -1));
  const n = V3(0, 0.707, -0.707);
  // On the balls of the feet, the ankles push the plate and only its bottom edge is used.
  final ball = ankle + tip(u * 0.10 + n * 0.115);
  final plate = calves ? ankle + u * (ball - ankle).dot(u) + n * 0.29 : ankle + u * 0.10;
  final g = Gear()
    ..pad(const V3(0, 0.29, -0.42), const V3(0, 0.33, -0.06), V3.up, width: 0.36)
    ..backrest(Pose(hip: base, lean: -46), from: 0.02, to: 0.70, width: 0.34)
    ..box(plate + n * 0.04, 0.66, 0.05, 0.50, Paints.dark, r: M3(V3.left, u, n * -1.0))
    ..rod(const V3(0, 0.28, -0.20), const V3(0, 0.03, -0.20), 0.03, Paints.frame)
    ..rod(const V3(0, 0.70, -0.72), const V3(0, 0.03, -0.72), 0.026, Paints.frame);
  for (final s in [1.0, -1.0]) {
    g
      ..rod(V3(s * 0.36, 0.05, -0.10), const V3(0, 0.05, -0.10) + u * 1.52 + V3(s * 0.36, 0, 0), 0.022, Paints.steel)
      ..rod(const V3(0, 0.05, -0.10) + u * 1.50 + V3(s * 0.36, 0, 0), V3(s * 0.36, 0.03, 0.98), 0.024, Paints.frame)
      ..rod(V3(s * 0.36, 0.04, -0.74), V3(s * 0.36, 0.04, 1.0), 0.024, Paints.frame)
      ..rod(plate + V3(s * 0.30, 0, 0) + u * 0.02, plate + V3(s * 0.30, 0, 0) + u * 0.24 - n * 0.12, 0.022, Paints.dark)
      ..rod(plate + V3(s * 0.28, 0, 0) + u * 0.24 - n * 0.12, plate + V3(s * 0.52, 0, 0) + u * 0.24 - n * 0.12, 0.024, Paints.steel)
      ..disc(plate + V3(s * 0.40, 0, 0) + u * 0.24 - n * 0.12, V3.left, 0.165, 0.046, Paints.plate(20))
      ..disc(plate + V3(s * 0.45, 0, 0) + u * 0.24 - n * 0.12, V3.left, 0.165, 0.046, Paints.plate(20))
      ..outline.add(plate + V3(s * 0.45, 0, 0) + u * 0.36)
      ..rod(V3(s * 0.26, 0.40, -0.28), V3(s * 0.26, 0.40, -0.12), 0.016, Paints.dark);
  }
  return Shot(p, g);
}

/// On the sled of a hack squat, the feet at [feet]. With [calves], only the ankles move, on the edge of the plate.
Shot hackSquat(Take k, {double feet = 0.16, double knees = 0.34, bool calves = false}) {
  const lean = -32.0;
  final slide = M3.pitch(rad(lean)).y; // the sled runs along the back
  final tip = M3.pitch(rad(k.at(-30, 22)));
  final ankle = const V3(0, 0.205, 0.47) + tip(const V3(0, ankleHeight, -0.115));
  final hip = calves ? ankle + slide * (0.855 - k.by(Flaw.lock, 0.1 * (1 - k.t))) : const V3(0, 1.03, -0.12) - slide * k.at(0.05, 0.47);
  final heels = k.by(Flaw.heels, k.t);
  final p = Pose(hip: hip + V3(0, 0, k.by(Flaw.sag, 0.10 * k.t)), lean: lean, round: k.by(Flaw.sag, 34 * k.t), neck: 12);
  final r = M3.pitch(rad(-14 + 24 * heels));
  p.legs = Leg(V3(feet, 0.30 + 0.035 * heels, 0.425), knee: V3(knees + k.by(Flaw.kneesIn, -1.5), 0.6, 1), toes: r(const V3(0.25, 0, 1)), sole: r(const V3(0, -1, 0)));
  if (calves) p.legs = Leg(V3(feet, ankle.y, ankle.z), knee: const V3(0.05, 0.6, 1), toes: tip(const V3(0.1, 0, 1)), sole: tip(const V3(0, -1, 0)));
  p.arms = Arm(p.fromShoulders(0.215, 0.045, 0.175), elbow: p.chest.r(const V3(0.4, -1, 0.25)), thumb: p.chest.r(const V3(0, 1, 0)));
  final back = Pose(hip: hip, lean: lean);
  final g = Gear()
    ..backrest(back, from: -0.08, to: 0.62, width: 0.34)
    ..box(V3(0, calves ? 0.15 : 0.175, calves ? 0.63 : 0.50), 0.60, 0.04, 0.50, Paints.dark, r: M3.pitch(rad(-14)))
    ..box(const V3(0, 0.08, 0.46), 0.5, 0.16, 0.06, Paints.frame);
  for (final s in [1.0, -1.0]) {
    final low = const V3(0, 1.03, -0.12) - slide * 0.80 + M3.pitch(rad(lean)).z * -0.24;
    g
      ..box(back.fromShoulders(s * 0.155, 0.075, 0.02), 0.11, 0.06, 0.20, Paints.pad, r: back.chest.r, round: 0.02)
      ..rod(back.fromShoulders(s * 0.21, 0.09, 0.0), back.fromShoulders(s * 0.21, 0.0, 0.22), 0.016, Paints.dark)
      ..rod(low + V3(s * 0.22, 0, 0), low + V3(s * 0.22, 0, 0) + slide * 1.62, 0.022, Paints.steel)
      ..rod(low + V3(s * 0.22, 0, 0) + slide * 1.5, V3(s * 0.22, 0.03, (low + slide * 1.5).z), 0.024, Paints.frame)
      ..disc(back.pelvis(V3(s * 0.33, 0.12, -0.24)), V3.left, 0.20, 0.05, Paints.plate(20))
      ..rod(back.pelvis(V3(s * 0.20, 0.12, -0.24)), back.pelvis(V3(s * 0.42, 0.12, -0.24)), 0.022, Paints.steel);
  }
  return Shot(p, g);
}

final legMoves = <Move>[
  Move(
    'squat',
    yaw: 48,
    lowerFirst: true,
    bar: true,
    path: false,
    works: const [Region.quads, Region.glutes],
    helps: const [Region.hamstrings, Region.adductors, Region.lowerBack],
    act: (k) {
      final p = _squat(k);
      final bar = p.chest(const V3(0, 0.235, -0.135));
      p.arms = Arm(V3(0.37, bar.y, bar.z), elbow: p.chest.r(const V3(0.15, -1, -0.45)), thumb: over);
      return Shot(p, Gear()..bar(p, k));
    },
    setup: ('Bar on the upper back, feet a little wider than the hips, toes slightly out, belly braced.', 'Barre sur le haut du dos, pieds un peu plus larges que les hanches, pointes légèrement ouvertes, ventre gainé.'),
    go: ('Sit down between your heels, knees following the toes, chest up.', 'Asseyez-vous entre les talons, genoux dans l\'axe des orteils, poitrine sortie.'),
    back: ('Push the floor away and stand up, hips and shoulders rising together.', 'Poussez le sol et relevez-vous, hanches et épaules ensemble.'),
    wrong: const [kneesCaving, roundedBack, _heelsUp],
  ),
  Move(
    'front-squat',
    yaw: 46,
    lowerFirst: true,
    bar: true,
    path: false,
    works: const [Region.quads],
    helps: const [Region.glutes, Region.abs, Region.midBack],
    act: (k) {
      final p = _squat(k, back: -0.155, lean: 23, depth: 0.485);
      final bar = p.chest(const V3(0, 0.235, 0.120));
      p.arms = Arm(V3(0.255, bar.y + 0.012, bar.z), elbow: p.chest.r(V3(0.05, -0.25 - k.by(Flaw.elbows, 1.6), 1)), thumb: over);
      return Shot(p, Gear()..bar(p, k));
    },
    setup: ('Bar resting on the front of the shoulders, elbows high and pointing forward.', 'Barre posée sur l\'avant des épaules, coudes hauts, pointés vers l\'avant.'),
    go: ('Go straight down with the torso upright, knees travelling forward.', 'Descendez à la verticale, buste droit, genoux qui avancent.'),
    back: ('Drive up with the elbows leading, as if pushing them at the ceiling.', 'Remontez coudes en tête, comme pour les pousser vers le plafond.'),
    wrong: const [
      Mistake(Flaw.elbows, Spot.elbows, ('Elbows dropping', 'Coudes qui tombent'), ('When elbows drop, the bar rolls forward. Think elbows up on every rep.', 'Coudes bas, la barre roule vers l\'avant. Pensez coudes hauts à chaque répétition.')),
      kneesCaving,
    ],
  ),
  Move(
    'hack-squat',
    yaw: 58,
    lowerFirst: true,
    path: false,
    works: const [Region.quads],
    helps: const [Region.glutes],
    act: hackSquat,
    setup: ('Back and hips flat on the pad, feet in the middle of the plate, shoulder width.', 'Dos et bassin plaqués, pieds au milieu du plateau, à largeur d\'épaules.'),
    go: ('Lower under control until the knees reach a right angle, or deeper if the hips stay on the pad.', 'Descendez en contrôlant jusqu\'à l\'angle droit des genoux, ou plus bas si le bassin reste plaqué.'),
    back: ('Push through the whole foot, without snapping the knees straight.', 'Poussez avec tout le pied, sans claquer les genoux en haut.'),
    wrong: const [kneesCaving, _heelsUp],
  ),
  Move(
    'smith-squat',
    yaw: 50,
    lowerFirst: true,
    bar: true,
    path: false,
    works: const [Region.quads, Region.glutes],
    helps: const [Region.hamstrings, Region.adductors],
    act: (k) {
      final p = _squat(k, back: -0.11, lean: 20, footZ: 0.17, startLean: 0, depth: 0.50);
      final bar = p.chest(const V3(0, 0.235, -0.135));
      p.arms = Arm(V3(0.37, bar.y, bar.z), elbow: p.chest.r(const V3(0.15, -1, -0.45)), thumb: over);
      final g = Gear()..bar(p, k);
      smith(g, bar);
      return Shot(p, g);
    },
    setup: ('Bar on the upper back, feet one shoe ahead of the bar.', 'Barre sur le haut du dos, pieds une semelle devant la barre.'),
    go: ('Sit straight down along the rails, knees over the toes.', 'Descendez le long des rails, genoux dans l\'axe des orteils.'),
    back: ('Push through the whole foot until you stand tall.', 'Poussez avec tout le pied jusqu\'à être debout.'),
    wrong: const [kneesCaving, _shallow],
  ),
  Move(
    'leg-press',
    yaw: 58,
    lowerFirst: true,
    path: false,
    works: const [Region.quads, Region.glutes],
    helps: const [Region.hamstrings, Region.adductors],
    act: legPress,
    setup: ('Back and hips deep in the seat, feet in the middle of the plate, hip width.', 'Dos et bassin bien calés, pieds au milieu du plateau, à largeur de hanches.'),
    go: ('Bring the knees towards the chest, slowly, as deep as the hips stay down.', 'Ramenez les genoux vers la poitrine, lentement, tant que le bassin reste collé.'),
    back: ('Push with the whole foot and keep a soft bend at the top.', 'Poussez avec tout le pied et gardez les genoux souples en haut.'),
    wrong: const [
      Mistake(Flaw.roundBack, Spot.hips, ('Hips rolling off the seat', 'Bassin qui se décolle'), ('Stop just before the lower back rounds. That is your depth.', 'Arrêtez juste avant que le bas du dos s\'arrondisse. C\'est votre amplitude.')),
      kneesCaving,
    ],
  ),
  Move(
    'leg-extension',
    yaw: 58,
    path: false,
    works: const [Region.quads],
    act: (k) {
      final sag = k.by(Flaw.sag, 1) * k.t;
      final p = Pose(hip: V3(0, 0.60 + 0.07 * sag, 0), lean: -14 - 14 * sag);
      final still = Pose(hip: const V3(0, 0.60, 0), lean: -14);
      final knee = V3(0.10, 0.605, 0.435);
      p.legs = through(p.hipJoint(1), knee, _shin(knee, k.at(-14, 82)), follow: k.at(92, 84));
      _hold(p, const V3(0.255, 0.53, 0.02));
      final ankle = _shin(const V3(0, 0.605, 0.435), k.at(-14, 82));
      final fwd = swing(k.at(-14, 82) + 90);
      final roll = ankle - swing(k.at(-14, 82)) * 0.045 + fwd * 0.095;
      final g = Gear()
        ..pad(const V3(0, 0.50, -0.16), const V3(0, 0.50, 0.37), V3.up, width: 0.38)
        ..backrest(still, from: 0.03, to: 0.58)
        ..rod(const V3(0, 0.43, -0.10), const V3(0, 0.03, -0.10), 0.03, Paints.frame)
        ..rod(const V3(0, 0.43, 0.24), const V3(0, 0.03, 0.24), 0.03, Paints.frame)
        ..rod(const V3(0, 0.04, -0.52), const V3(0, 0.04, 0.34), 0.026, Paints.frame)
        ..roller(roll, half: 0.17, radius: 0.048)
        ..rod(V3(0.20, 0.605, 0.435), V3(0.20, roll.y, roll.z), 0.018, Paints.dark)
        ..rod(V3(0.16, roll.y, roll.z), V3(0.20, roll.y, roll.z), 0.014, Paints.steel)
        ..disc(const V3(0.20, 0.605, 0.435), V3.left, 0.06, 0.03, Paints.frame)
        ..stack(const V3(0, 0, -0.56), k.t * 0.34);
      for (final s in [1.0, -1.0]) {
        g.rod(V3(s * 0.255, 0.53, -0.06), V3(s * 0.255, 0.53, 0.10), 0.016, Paints.dark);
      }
      return Shot(p, g);
    },
    setup: ('Knees in line with the pivot of the machine, roller just above the shoes.', 'Genoux alignés avec l\'axe de la machine, boudin juste au-dessus des chaussures.'),
    go: ('Straighten the legs and squeeze the thighs for one second.', 'Tendez les jambes et contractez les cuisses une seconde.'),
    back: ('Lower in two or three seconds, without letting the plates touch.', 'Redescendez en deux ou trois secondes, sans laisser les plaques se toucher.'),
    wrong: const [_hipsLifting, _legRush],
  ),
  Move(
    'bulgarian-split-squat',
    yaw: 62,
    lowerFirst: true,
    path: false,
    near: 1,
    works: const [Region.quads, Region.glutes],
    helps: const [Region.hamstrings, Region.adductors],
    act: (k) {
      final p = Pose(hip: V3(0, k.at(0.895, 0.545), k.at(-0.02, -0.09)), lean: k.at(8, 20) + k.by(Flaw.swing, 34 * k.t), neck: k.at(-4, -10))
        ..legs = foot(0.10, 0.27);
      p.leftLeg = Leg(const V3(0.10, ankleHeight, 0.24), knee: V3(0.12 + k.by(Flaw.kneesIn, -0.75), 0, 1), toes: const V3(0.06, 0, 1));
      p.rightLeg = Leg(const V3(-0.10, 0.50, -0.60), knee: const V3(-0.05, -0.8, 0.8), toes: const V3(0, -0.35, -1), sole: const V3(0, 1, -0.35));
      p.arms = Arm(hang(p, 0.30, p.shoulder(1).z + 0.01), elbow: const V3(0.3, 0, -1), thumb: ahead);
      return Shot(p, Gear()
        ..pad(const V3(-0.45, 0.43, -0.66), const V3(0.45, 0.43, -0.66), V3.up, width: 0.28)
        ..rod(const V3(-0.32, 0.36, -0.66), const V3(-0.32, 0.03, -0.66), 0.025, Paints.frame)
        ..rod(const V3(0.32, 0.36, -0.66), const V3(0.32, 0.03, -0.66), 0.025, Paints.frame)
        ..box(const V3(-0.32, 0.02, -0.66), 0.07, 0.04, 0.42, Paints.frame)
        ..box(const V3(0.32, 0.02, -0.66), 0.07, 0.04, 0.42, Paints.frame)
        ..dumbbells(p));
    },
    setup: ('Back foot laid on the bench, front foot far enough that the shin stays nearly vertical.', 'Pied arrière posé sur le banc, pied avant assez loin pour garder le tibia presque vertical.'),
    go: ('Drop straight down until the back knee is just above the floor.', 'Descendez à la verticale jusqu\'à ce que le genou arrière frôle le sol.'),
    back: ('Push through the front foot. The back leg only keeps the balance.', 'Poussez avec le pied avant. La jambe arrière ne fait que l\'équilibre.'),
    wrong: const [
      kneesCaving,
      Mistake(Flaw.swing, Spot.back, ('Folding forward', 'Se plier en avant'), ('A slight lean is fine. Keep the chest open and the back long.', 'Une légère inclinaison suffit. Gardez la poitrine ouverte et le dos long.')),
    ],
  ),
  Move(
    'lunge',
    yaw: 64,
    lowerFirst: true,
    path: false,
    near: 1,
    works: const [Region.quads, Region.glutes],
    helps: const [Region.hamstrings, Region.adductors],
    act: (k) {
      final step = part(k.t, 0, 0.62), drop = part(k.t, 0.30, 1);
      final p = Pose(hip: V3(0, lerp(0.94, 0.535, drop), lerp(-0.18, 0.12, step)), lean: lerp(2, 8, drop) + k.by(Flaw.swing, 34 * drop), neck: -4)..legs = foot(0.10, 0);
      p.leftLeg = Leg(V3(0.10, ankleHeight + 0.11 * sin(pi * step), lerp(-0.18, 0.46 - k.by(Flaw.drift, 0.20), step)), knee: V3(0.10 + k.by(Flaw.kneesIn, -0.75), 0.1, 1), toes: V3(0.05, 0.4 * sin(pi * step), 1));
      final rear = lerp(0, 62, drop);
      p.rightLeg = onToes(0.10, -0.065, rear, knee: const V3(0, -0.5, 1)).mirrored;
      p.arms = Arm(hang(p, 0.30, p.shoulder(1).z + 0.01), elbow: const V3(0.3, 0, -1), thumb: ahead);
      return Shot(p, Gear()..dumbbells(p));
    },
    setup: ('Stand tall, dumbbells at your sides, eyes ahead.', 'Debout bien droit, haltères le long du corps, regard devant.'),
    go: ('Take a long step and lower until both knees are at right angles.', 'Faites un grand pas et descendez jusqu\'à avoir les deux genoux à angle droit.'),
    back: ('Push off the front heel to come back up.', 'Poussez sur le talon avant pour remonter.'),
    wrong: const [
      kneesCaving,
      Mistake(Flaw.swing, Spot.back, ('Torso falling forward', 'Buste qui tombe en avant'), ('Take a longer step and keep the shoulders over the hips.', 'Faites un pas plus long et gardez les épaules au-dessus des hanches.')),
    ],
  ),
  Move(
    'goblet-squat',
    yaw: 38,
    lowerFirst: true,
    path: false,
    works: const [Region.quads, Region.glutes],
    helps: const [Region.adductors, Region.abs],
    act: (k) {
      final p = _squat(k, back: -0.17, lean: 24, depth: 0.465, feet: 0.19, out: 26);
      final hold = p.chest(const V3(0, 0.11, 0.225));
      p.arms = Arm(hold + const V3(0.075, 0, 0), elbow: p.chest.r(const V3(0.35, -1, 0.1)), thumb: p.chest.r(const V3(-0.2, 1, 0)));
      return Shot(p, Gear()..kettlebell(hold + p.chest.r(const V3(0, 0.035, 0)), p.chest.r(const V3(0, -1, 0.05))));
    },
    setup: ('Weight against the chest, elbows under it, feet wide, toes out.', 'Charge contre la poitrine, coudes dessous, pieds écartés, pointes ouvertes.'),
    go: ('Sit deep, elbows sliding between the knees, back tall.', 'Descendez profond, coudes entre les genoux, dos droit.'),
    back: ('Stand up by pushing the floor apart with your feet.', 'Remontez en poussant le sol vers l\'extérieur avec les pieds.'),
    wrong: const [roundedBack, _heelsUp],
  ),
  Move(
    'dumbbell-sumo-squat',
    yaw: 34,
    lowerFirst: true,
    path: false,
    works: const [Region.glutes, Region.adductors],
    helps: const [Region.quads, Region.hamstrings],
    act: (k) {
      final p = Pose(hip: V3(0, k.at(0.89, 0.55), k.at(-0.02, -0.12)), lean: k.at(3, 20) + k.by(Flaw.swing, 28 * k.t), neck: k.at(0, -10));
      p.legs = foot(0.36, 0.02, out: 42, kneeOut: 1, k: k);
      p.arms = Arm(hang(p, 0.05, k.at(0.1, 0.12)), elbow: V3(0.6, 0, -1), thumb: ahead);
      final top = (p.grip(1) + p.grip(-1)) * 0.5;
      return Shot(p, Gear()..dumbbell(top - V3(0, 0.075, 0), V3.up, size: 1.5));
    },
    setup: ('Very wide stance, toes out, one dumbbell held in both hands between the legs.', 'Pieds très écartés, pointes ouvertes, un haltère tenu à deux mains entre les jambes.'),
    go: ('Sink straight down, knees over the toes, arms long.', 'Descendez à la verticale, genoux dans l\'axe des pieds, bras tendus.'),
    back: ('Push through the whole foot and squeeze the glutes at the top.', 'Poussez avec tout le pied et serrez les fessiers en haut.'),
    wrong: const [kneesCaving, folding],
  ),
  Move(
    'romanian-deadlift',
    yaw: 112,
    lowerFirst: true,
    bar: true,
    works: const [Region.hamstrings, Region.glutes],
    helps: const [Region.lowerBack, Region.lats],
    act: (k) {
      final p = Pose(hip: V3(0, k.at(0.945, 0.865), k.at(0, -0.225)), lean: k.at(0, 66), round: k.by(Flaw.roundBack, 50 * k.t), neck: k.at(0, -24))..legs = foot(0.12, 0, kneeOut: 0.1)..close = true;
      if (k.flaw == Flaw.lock) p.legs = foot(0.12, 0.10, kneeOut: 0.1);
      p.arms = Arm(hang(p, 0.265, k.at(0.115, 0.095) + k.by(Flaw.drift, 0.20 * k.t)), elbow: const V3(0.3, 0, -1), thumb: over);
      return Shot(p, Gear()..bar(p, k));
    },
    setup: ('Stand tall with the bar at the thighs, knees soft, shoulders back.', 'Debout, barre contre les cuisses, genoux souples, épaules en arrière.'),
    go: ('Push the hips back and slide the bar down the thighs until the hamstrings pull.', 'Reculez les hanches et faites glisser la barre le long des cuisses jusqu\'à sentir les ischios tirer.'),
    back: ('Squeeze the glutes and bring the hips forward to stand.', 'Serrez les fessiers et ramenez les hanches vers l\'avant.'),
    wrong: const [
      roundedBack,
      Mistake(Flaw.drift, Spot.hands, ('Bar away from the legs', 'Barre loin des jambes'), ('Paint your legs with the bar, all the way down and up.', 'La barre frôle les jambes, à la descente comme à la montée.')),
    ],
  ),
  Move(
    'lying-leg-curl',
    yaw: 66,
    pitch: 14,
    path: false,
    works: const [Region.hamstrings],
    helps: const [Region.calves],
    act: (k) {
      final up = k.by(Flaw.sag, 0.13 * k.t);
      final p = Pose(hip: V3(0, 0.695 + up, 0), lean: 90 + up * 130, neck: -16, round: up * 60);
      final knee = V3(0.10, 0.70 + up * 0.3, -0.435);
      final a = k.at(-97, -196);
      p.legs = through(p.hipJoint(1), knee, _shin(knee, a), follow: k.at(150, 100));
      p.arms = Arm(const V3(0.21, 0.50, 0.60), elbow: const V3(1, 0.1, -0.3), thumb: ahead);
      final ankle = _shin(V3(0, knee.y, knee.z), a);
      final roll = ankle - swing(a) * 0.05 + swing(a - 90) * 0.092;
      final g = Gear()
        ..pad(const V3(0, 0.585, -0.36), const V3(0, 0.585, 0.56), V3.up, width: 0.36)
        ..rod(const V3(0, 0.51, -0.24), const V3(0, 0.03, -0.24), 0.03, Paints.frame)
        ..rod(const V3(0, 0.51, 0.44), const V3(0, 0.03, 0.44), 0.03, Paints.frame)
        ..rod(const V3(0, 0.04, -0.40), const V3(0, 0.04, 0.86), 0.026, Paints.frame)
        ..roller(roll, half: 0.17, radius: 0.048)
        ..rod(V3(0.21, 0.70, -0.435), V3(0.21, roll.y, roll.z), 0.018, Paints.dark)
        ..disc(const V3(0.21, 0.70, -0.435), V3.left, 0.06, 0.03, Paints.frame)
        ..rod(const V3(0.21, 0.70, -0.435), const V3(0.21, 0.50, -0.24), 0.018, Paints.frame)
        ..rod(const V3(0.21, 0.50, -0.24), const V3(0, 0.50, -0.24), 0.018, Paints.frame)
        ..stack(const V3(0, 0, 0.92), k.t * 0.32);
      for (final s in [1.0, -1.0]) {
        g
          ..rod(V3(s * 0.21, 0.50, 0.53), V3(s * 0.21, 0.50, 0.68), 0.016, Paints.dark)
          ..rod(V3(s * 0.21, 0.50, 0.53), V3(0, 0.49, 0.50), 0.016, Paints.dark);
      }
      return Shot(p, g);
    },
    setup: ('Knees just past the edge of the bench, roller above the heels, hips down.', 'Genoux juste au bord du banc, boudin au-dessus des talons, bassin plaqué.'),
    go: ('Bring the heels to the glutes and squeeze.', 'Ramenez les talons vers les fessiers et serrez.'),
    back: ('Lower in two or three seconds until the legs are almost straight.', 'Redescendez en deux ou trois secondes, jambes presque tendues.'),
    wrong: const [_hipsLifting, _legHalf],
  ),
  Move(
    'seated-leg-curl',
    yaw: 72,
    pitch: 3,
    path: false,
    works: const [Region.hamstrings],
    helps: const [Region.calves],
    act: (k) {
      final p = seated(k, y: 0.64, lean: -14 + k.by(Flaw.swing, 34 * k.t), legs: false);
      final still = seated(const Take(0), y: 0.64, lean: -14, legs: false);
      final knee = V3(0.10, 0.645, 0.435), a = k.at(80, -24);
      p.legs = through(p.hipJoint(1), knee, _shin(knee, a), follow: 90);
      _hold(p, const V3(0.215, 0.80, 0.24), elbow: const V3(0.5, -0.2, -1), thumb: V3.up);
      final roll = _shin(const V3(0, 0.645, 0.435), a) - swing(a) * 0.05 + swing(a - 90) * 0.092;
      final g = Gear()
        ..pad(const V3(0, 0.54, -0.16), const V3(0, 0.54, 0.36), V3.up, width: 0.38)
        ..backrest(still, from: 0.03, to: 0.58)
        ..rod(const V3(0, 0.47, -0.08), const V3(0, 0.03, -0.08), 0.03, Paints.frame)
        ..rod(const V3(0, 0.47, 0.20), const V3(0, 0.03, 0.20), 0.03, Paints.frame)
        ..rod(const V3(0, 0.04, -0.54), const V3(0, 0.04, 0.30), 0.026, Paints.frame)
        ..roller(const V3(0, 0.785, 0.31), half: 0.20)
        ..rod(const V3(0.24, 0.785, 0.31), const V3(0.24, 0.50, 0.16), 0.018, Paints.dark)
        ..rod(const V3(0.20, 0.785, 0.31), const V3(0.24, 0.785, 0.31), 0.014, Paints.steel)
        ..roller(roll, half: 0.17, radius: 0.048)
        ..rod(V3(0.21, 0.645, 0.435), V3(0.21, roll.y, roll.z), 0.018, Paints.dark)
        ..disc(const V3(0.21, 0.645, 0.435), V3.left, 0.06, 0.03, Paints.frame)
        ..stack(const V3(0, 0, -0.58), k.t * 0.32);
      for (final s in [1, -1]) {
        g.grab(p, s);
      }
      return Shot(p, g);
    },
    setup: ('Knees in line with the pivot, lap pad tight, back against the seat.', 'Genoux alignés avec l\'axe, coussin serré sur les cuisses, dos au dossier.'),
    go: ('Pull the heels under the seat as far as they go.', 'Tirez les talons sous le siège, le plus loin possible.'),
    back: ('Let the legs come up slowly until almost straight.', 'Laissez remonter lentement jusqu\'à presque tendre les jambes.'),
    wrong: const [
      Mistake(Flaw.swing, Spot.back, ('Bending forward to help', 'Se pencher pour s\'aider'), ('Hold the handles and keep the back on the pad.', 'Tenez les poignées et gardez le dos au dossier.')),
      _legRush,
    ],
  ),
  Move(
    'hip-thrust',
    plates: const [15],
    yaw: 48,
    pitch: 12,
    bar: true,
    path: false,
    works: const [Region.glutes],
    helps: const [Region.hamstrings],
    act: hipThrust,
    setup: ('Shoulder blades on the edge of the bench, bar padded on the hips, shins vertical at the top.', 'Omoplates au bord du banc, barre protégée sur les hanches, tibias verticaux en haut.'),
    go: ('Drive through the heels and lift the hips until the body is flat. Squeeze hard.', 'Poussez dans les talons et montez le bassin jusqu\'à être à plat. Serrez fort.'),
    back: ('Lower the hips slowly without sitting on the floor.', 'Redescendez le bassin lentement, sans vous asseoir au sol.'),
    wrong: const [
      Mistake(Flaw.arch, Spot.back, ('Finishing with the lower back', 'Finir avec les lombaires'), ('Chin tucked, ribs down. The glutes finish the lift, not the spine.', 'Menton rentré, côtes basses. Ce sont les fessiers qui finissent, pas le dos.')),
      Mistake(Flaw.drift, Spot.feet, ('Feet too far away', 'Pieds trop loin'), ('Bring them closer until the shins are vertical at the top.', 'Rapprochez-les jusqu\'à avoir les tibias verticaux en haut.')),
    ],
  ),
  Move(
    'cable-kickback',
    yaw: 74,
    path: false,
    near: 1,
    works: const [Region.glutes],
    helps: const [Region.hamstrings],
    act: (k) {
      final arch = k.by(Flaw.arch, 1) * k.t;
      final p = Pose(hip: const V3(0, 0.925, -0.10), lean: 28 + k.by(Flaw.swing, 34 * k.t), round: -44 * arch, neck: -14)..legs = foot(0.10, -0.06);
      final a = k.at(14, -44 - 24 * arch);
      final knee = p.hipJoint(1) + swing(a + 8) * thighLength;
      p.leftLeg = through(p.hipJoint(1), knee, knee + swing(a - 14 - 34 * sin(pi * k.t)) * shinLength, follow: 96);
      p.arms = Arm(const V3(0.13, 1.12, 0.60), elbow: const V3(0.6, -1, -0.2), thumb: V3.up);
      final ankle = p.legFrames[0].foot.o;
      return Shot(p, Gear()
        ..rod(const V3(-0.22, 1.12, 0.60), const V3(0.22, 1.12, 0.60), 0.016, Paints.steel)
        ..rod(const V3(0, 1.12, 0.60), const V3(0, 1.12, 0.72), 0.02, Paints.frame)
        ..box(const V3(0, 1.0, 0.74), 0.09, 2.0, 0.09, Paints.frame)
        ..box(const V3(0, 0.025, 0.74), 0.5, 0.05, 0.36, Paints.frame)
        ..disc(const V3(0.10, 0.14, 0.62), V3.left, 0.045, 0.03, Paints.dark)
        ..cable(ankle, const V3(0.10, 0.14, 0.62))
        ..disc(ankle + p.legFrames[0].shin.r.y * 0.035, p.legFrames[0].shin.r.y, 0.056, 0.05, Paints.dark)
        ..stack(const V3(0, 0, 0.94), k.t * 0.30));
    },
    setup: ('Strap on the ankle, hands on the machine, slight lean, belly tight.', 'Sangle à la cheville, mains sur la machine, buste légèrement penché, ventre gainé.'),
    go: ('Push the leg back and up with the glute, then hold a second.', 'Poussez la jambe vers l\'arrière avec le fessier, puis tenez une seconde.'),
    back: ('Bring it back slowly without swinging.', 'Ramenez-la lentement, sans balancer.'),
    wrong: const [
      Mistake(Flaw.arch, Spot.back, ('Arching the back to go higher', 'Creuser le dos pour monter plus haut'), ('Stop where the glute stops. The back stays still.', 'Arrêtez là où s\'arrête le fessier. Le dos ne bouge pas.')),
      Mistake(Flaw.rush, Spot.feet, ('Swinging the leg', 'Balancer la jambe'), ('Two seconds on the way back, and no momentum.', 'Deux secondes au retour, et aucun élan.')),
    ],
  ),
  Move(
    'hip-abduction',
    yaw: 62,
    pitch: 18,
    path: false,
    works: const [Region.glutes],
    act: (k) => _knees(k, opening: true),
    setup: ('Back on the pad, pads outside the knees, feet on the rests.', 'Dos au dossier, coussins à l\'extérieur des genoux, pieds sur les cale-pieds.'),
    go: ('Push the knees apart as wide as you can and hold a second.', 'Écartez les genoux le plus possible et tenez une seconde.'),
    back: ('Close slowly, keeping the plates from touching.', 'Refermez lentement, sans laisser les plaques se toucher.'),
    wrong: const [
      Mistake(Flaw.rush, Spot.knees, ('Letting the knees snap shut', 'Laisser les genoux se refermer'), ('Count two seconds on the way back.', 'Comptez deux secondes au retour.')),
      Mistake(Flaw.half, Spot.knees, ('Tiny movements', 'Mouvement trop court'), ('Open all the way, even if it means less weight.', 'Ouvrez jusqu\'au bout, quitte à alléger.')),
    ],
  ),
  Move(
    'hip-adduction',
    yaw: 24,
    pitch: 18,
    path: false,
    works: const [Region.adductors],
    act: (k) => _knees(k, opening: false),
    setup: ('Pads inside the knees, legs open to a gentle stretch, back on the pad.', 'Coussins à l\'intérieur des genoux, jambes ouvertes sans forcer, dos au dossier.'),
    go: ('Squeeze the knees together and hold a second.', 'Serrez les genoux l\'un vers l\'autre et tenez une seconde.'),
    back: ('Open slowly, only as far as it stays comfortable.', 'Ouvrez lentement, tant que cela reste confortable.'),
    wrong: const [
      Mistake(Flaw.rush, Spot.knees, ('Letting the weight throw the legs open', 'Laisser la charge ouvrir les jambes'), ('Resist for two seconds, and open only as far as it stays comfortable.', 'Résistez deux secondes, et n\'ouvrez que tant que cela reste confortable.')),
      Mistake(Flaw.half, Spot.knees, ('Not closing fully', 'Ne pas refermer complètement'), ('Bring the pads together on every rep.', 'Amenez les coussins à se toucher à chaque répétition.')),
    ],
  ),
  Move(
    'kettlebell-swing',
    yaw: 62,
    speed: 1.6,
    works: const [Region.glutes, Region.hamstrings],
    helps: const [Region.lowerBack, Region.abs],
    act: (k) {
      final stand = part(k.t, 0, 0.75), squat = k.by(Flaw.swing, 1) * (1 - stand);
      final p = Pose(hip: V3(0, lerp(0.80, 0.94, stand) - 0.22 * squat, lerp(-0.25, 0.01, stand) + 0.06 * squat), lean: lerp(62, -2, stand) - 32 * squat, round: k.by(Flaw.roundBack, 50 * (1 - stand)) - k.by(Flaw.arch, 34 * stand), neck: lerp(-22, 0, stand))
        ..legs = foot(0.25, 0, out: 22, kneeOut: 0.45);
      final a = k.at(-26 + 20 * squat, k.flaw == Flaw.drift ? 128 : 86);
      final mid = (p.shoulder(1) + p.shoulder(-1)) * 0.5 + swing(a) * 0.6;
      p.arms = Arm(mid + const V3(0.042, 0, 0), elbow: const V3(1, -0.3, 0), thumb: over);
      return Shot(p, Gear()..kettlebell(mid, swing(a - lerp(14, -4, k.t))));
    },
    setup: ('Feet wider than the hips, kettlebell just in front, hips back, back flat.', 'Pieds plus larges que les hanches, kettlebell juste devant, hanches en arrière, dos plat.'),
    go: ('Snap the hips forward. The arms only guide: the bell floats to chest height.', 'Projetez les hanches vers l\'avant. Les bras guident : la charge flotte à hauteur de poitrine.'),
    back: ('Let it fall between the thighs and fold at the hips to catch it.', 'Laissez-la redescendre entre les cuisses et pliez aux hanches pour l\'accompagner.'),
    wrong: const [
      Mistake(Flaw.swing, Spot.knees, ('Squatting instead of hinging', 'Faire un squat'), ('Send the hips back, not down. The knees barely bend.', 'Reculez les hanches au lieu de descendre. Les genoux plient à peine.')),
      roundedBack,
    ],
  ),
  Move(
    'standing-calf-raise',
    yaw: 118,
    path: false,
    works: const [Region.calves],
    act: (k) {
      final angle = k.at(-20, 38 - k.by(Flaw.half, 0));
      final leg = onToes(0.10, 0.06, angle, y: 0.125);
      final bend = k.by(Flaw.lock, 1) * (1 - k.t);
      final p = Pose(hip: V3(0, leg.ankle.y + 0.863 - 0.10 * bend, leg.ankle.z + 0.01 - 0.02 * bend), lean: 2)..legs = Leg(leg.ankle, knee: const V3(0.05, 0, 1), toes: leg.toes, sole: leg.sole);
      p.arms = Arm(p.fromShoulders(0.235, 0.05, 0.20), elbow: const V3(0.4, -1, 0.1), thumb: V3.up);
      final s0 = p.fromShoulders(0, 0.08, 0);
      final g = Gear()
        ..box(const V3(0, 0.0625, 0.11), 0.60, 0.125, 0.18, Paints.frame)
        ..box(const V3(0, 1.02, 0.56), 0.10, 2.04, 0.09, Paints.frame)
        ..box(const V3(0, 0.025, 0.40), 0.5, 0.05, 0.5, Paints.frame)
        ..rod(V3(-0.15, s0.y + 0.02, 0.30), V3(0.15, s0.y + 0.02, 0.30), 0.02, Paints.dark)
        ..rod(V3(0, s0.y + 0.02, 0.30), V3(0, s0.y + 0.02, 0.54), 0.026, Paints.dark)
        ..stack(const V3(0, 0, 0.76), k.t * 0.13);
      for (final s in [1.0, -1.0]) {
        g
          ..box(V3(s * 0.15, s0.y + 0.018, s0.z + 0.03), 0.11, 0.06, 0.24, Paints.pad, round: 0.02)
          ..rod(V3(s * 0.15, s0.y + 0.02, s0.z + 0.13), V3(s * 0.15, s0.y + 0.02, 0.30), 0.018, Paints.dark)
          ..rod(V3(s * 0.235, s0.y - 0.09, 0.20), V3(s * 0.235, s0.y + 0.03, 0.22), 0.015, Paints.dark);
      }
      return Shot(p, g);
    },
    setup: ('Balls of the feet on the step, heels hanging, knees straight but not locked.', 'Avant des pieds sur la marche, talons dans le vide, genoux tendus sans verrouiller.'),
    go: ('Rise as high as you can on the big toes and hold a second.', 'Montez le plus haut possible sur les gros orteils et tenez une seconde.'),
    back: ('Lower slowly until the calves stretch below the step.', 'Redescendez lentement jusqu\'à étirer les mollets sous la marche.'),
    wrong: const [
      _legHalf,
      Mistake(Flaw.lock, Spot.knees, ('Bouncing with the knees', 'Rebondir avec les genoux'), ('Keep the legs still. Only the ankles move.', 'Gardez les jambes fixes. Seules les chevilles bougent.')),
    ],
  ),
  Move(
    'seated-calf-raise',
    yaw: 60,
    path: false,
    works: const [Region.calves],
    act: (k) {
      final angle = k.at(-18, 34) * (k.flaw == Flaw.half ? 0.7 : 1);
      final leg = onToes(0.11, 0.50, angle, y: 0.115);
      final p = seated(k, y: 0.53, lean: 4, legs: false);
      final knee = leg.ankle + const V3(0, 0.425, 0.03);
      p.legs = Leg(leg.ankle, knee: const V3(0, 1, 0.8), toes: leg.toes, sole: leg.sole);
      final pad = V3(0, p.legFrames[0].knee.y + 0.105, p.legFrames[0].knee.z - 0.05);
      p.arms = Arm(pad + const V3(0.14, 0.10, -0.05), elbow: const V3(0.5, -1, -0.5), thumb: V3.up);
      final g = Gear()
        ..stool(p.hip)
        ..box(V3(0, 0.0575, knee.z.clamp(0.5, 0.56)), 0.50, 0.115, 0.17, Paints.frame)
        ..rod(pad - const V3(0.22, 0, 0), pad + const V3(0.22, 0, 0), 0.052, Paints.pad, around: 14)
        ..rod(pad, pad + V3(0, 0.02, 0.34), 0.022, Paints.dark)
        ..rod(pad + const V3(0, 0.02, 0.34), const V3(0, 0.03, 0.86), 0.024, Paints.frame)
        ..rod(pad + const V3(-0.24, 0.02, 0.28), pad + const V3(0.24, 0.02, 0.28), 0.022, Paints.steel)
        ..rod(const V3(0, 0.03, 0.0), const V3(0, 0.03, 0.88), 0.026, Paints.frame);
      for (final s in [1.0, -1.0]) {
        g
          ..disc(pad + V3(s * 0.15, 0.02, 0.28), V3.left, 0.16, 0.04, Paints.plate(10))
          ..rod(pad + V3(s * 0.14, 0, -0.05), pad + V3(s * 0.14, 0.17, -0.05), 0.015, Paints.dark);
      }
      return Shot(p, g);
    },
    setup: ('Pad just above the knees, balls of the feet on the step.', 'Coussin juste au-dessus des genoux, avant des pieds sur la marche.'),
    go: ('Lift the heels as high as possible and pause.', 'Montez les talons le plus haut possible et marquez un temps.'),
    back: ('Lower slowly, well below the step, and hold the stretch.', 'Redescendez lentement, bien sous la marche, et tenez l\'étirement.'),
    wrong: const [_legHalf, _legRush],
  ),
];
