import 'body.dart';
import 'move.dart';
import 'pose.dart';
import 'props.dart';
import 'rig.dart';
import 'space.dart';
import 'stage.dart';

/// Hanging from a bar, the body rises to the hands.
Shot _pullUp(Take k, {bool assisted = false}) {
  final p = Pose(hip: V3(0, k.at(1.158, 1.60), k.at(-0.01, -0.13)), lean: k.at(-2, -14) - k.by(Flaw.swing, 16 * (1 - k.t)), shrug: k.at(0.035, -0.01) + k.by(Flaw.shrug, 0.05), neck: k.at(-4, -10));
  final hip = p.hip, forth = k.by(Flaw.swing, k.at(0.55, 0.1));
  if (assisted) {
    p.legs = through(p.hipJoint(1), hip + V3(0.12, -0.43, 0.09), hip + const V3(0.12, -0.45, -0.34), follow: 150);
  } else {
    p.legs = Leg(hip + V3(0.09, -0.74, -0.30 + forth), knee: const V3(0.1, 0, 1), follow: 125);
  }
  p.arms = Arm(const V3(0.33, 2.25, 0.02), elbow: const V3(0.35, -1, -0.15), thumb: over);
  final g = Gear()..rod(const V3(-0.62, 2.25, 0.02), const V3(0.62, 2.25, 0.02), 0.017, Paints.steel);
  for (final s in [1.0, -1.0]) {
    g.box(V3(s * 0.64, 1.15, 0.02), 0.07, 2.3, 0.07, Paints.frame);
    g.box(V3(s * 0.64, 0.025, 0.02), 0.10, 0.05, 0.7, Paints.frame);
  }
  if (assisted) {
    final top = hip.y - 0.485;
    g.box(V3(0, top - 0.035, hip.z - 0.04), 0.46, 0.07, 0.36, Paints.pad, round: 0.02);
    g.rod(V3(0, top - 0.07, hip.z - 0.04), V3(0, top - 0.07, 0.42), 0.022, Paints.frame);
    g.box(const V3(0, 0.75, 0.46), 0.08, 1.5, 0.08, Paints.frame);
  }
  g.outline.add(const V3(0.35, 2.30, 0));
  return Shot(p, g);
}

/// Bent over, the hands come to the body.
Pose _bent(Take k, {double lean = 55, double hip = 0.865, double z = -0.19}) => Pose(
      hip: V3(0, hip, z),
      lean: lean - k.by(Flaw.swing, 30 * k.t),
      round: k.by(Flaw.roundBack, 50),
      neck: -18,
      shrug: k.by(Flaw.shrug, 0.05),
      reach: k.at(0.035, -0.015),
    )..legs = foot(0.13, 0, kneeOut: 0.1);

final backMoves = <Move>[
  Move(
    'lat-pulldown',
    yaw: 148,
    works: const [Region.lats],
    helps: const [Region.biceps, Region.midBack, Region.rearDelt],
    act: (k) {
      final p = seated(k, lean: k.at(-4, -20) - k.by(Flaw.swing, 28 * k.t), shrug: k.at(0.035, -0.012), neck: -4);
      p.arms = Arm(k.move(press(p, 0.38, 0.09), V3(0.38, 0.93, 0.03 - k.by(Flaw.swing, 0.12))), elbow: V3(0.25, -1, k.at(0, -0.35)), thumb: over);
      final bar = (p.grip(1) + p.grip(-1)) * 0.5;
      final g = Gear()
        ..stool(p.hip)
        ..roller(const V3(0, 0.665, 0.27), half: 0.22)
        ..rod(const V3(0, 0.665, 0.27), const V3(0, 0.665, 0.66), 0.02, Paints.frame)
        ..rod(bar + const V3(-0.36, 0.012, 0), bar + const V3(0.36, 0.012, 0), 0.015, Paints.steel)
        ..cable(bar, const V3(0, 2.02, 0.12))
        ..rod(const V3(0, 2.05, 0.10), const V3(0, 2.05, 0.68), 0.03, Paints.frame)
        ..disc(const V3(0, 2.03, 0.12), V3.left, 0.05, 0.03, Paints.dark)
        ..box(const V3(0, 1.04, 0.70), 0.09, 2.08, 0.09, Paints.frame)
        ..stack(const V3(0, 0, 0.84), k.t * 0.40);
      for (final s in [1.0, -1.0]) {
        g.rod(bar + V3(s * 0.35, 0.012, 0), bar + V3(s * 0.50, -0.045, 0), 0.015, Paints.steel);
      }
      g.outline.add(const V3(0, 1.95, 0.1));
      return Shot(p, g);
    },
    setup: ('Thighs locked under the pads, hands a little wider than the shoulders, chest up.', 'Cuisses calées sous les boudins, mains un peu plus larges que les épaules, poitrine sortie.'),
    go: ('Drive the elbows down towards your back pockets until the bar reaches the top of the chest.', 'Tirez les coudes vers les poches arrière jusqu\'à amener la barre en haut de la poitrine.'),
    back: ('Let the bar climb slowly until the arms are long and you feel the back stretch.', 'Laissez remonter lentement, bras longs, jusqu\'à sentir le dos s\'étirer.'),
    wrong: const [
      Mistake(Flaw.swing, Spot.back, ('Throwing the body back', 'Se jeter en arrière'), ('Lean back a touch, then stop moving. Only the arms travel.', 'Penchez-vous à peine, puis ne bougez plus. Seuls les bras travaillent.')),
      halfPull,
    ],
  ),
  Move(
    'seated-cable-row',
    yaw: 122,
    works: const [Region.lats, Region.midBack],
    helps: const [Region.biceps, Region.rearDelt],
    act: (k) {
      final p = seated(k, y: 0.45, legs: false, lean: k.at(12, -4) + k.by(Flaw.swing, k.at(26, -26)), round: k.at(8, -4), reach: k.at(0.04, -0.02), neck: k.at(-8, 0))
        ..legs = Leg(const V3(0.13, 0.36, 0.77), knee: const V3(0.12, 1, 0.3), toes: const V3(0.1, 1, 0.15), sole: const V3(0, -0.2, 1));
      p.arms = Arm(k.move(V3(0.055, 0.78, 0.755 + k.by(Flaw.swing, 0.12)), V3(0.055, 0.665, 0.215 - k.by(Flaw.swing, 0.14))), elbow: const V3(0.22, -0.55, -1), thumb: const V3(0, 1, 0.25));
      final mid = (p.grip(1) + p.grip(-1)) * 0.5, link = mid + const V3(0, 0, 0.11);
      final g = Gear()
        ..pad(const V3(0, 0.35, -0.30), const V3(0, 0.35, 0.32), V3.up, width: 0.34)
        ..legs(const V3(0, 0.28, -0.2))
        ..box(const V3(0, 0.36, 0.90), 0.52, 0.34, 0.04, Paints.dark, r: M3.pitch(rad(8)))
        ..grab(p, 1)
        ..grab(p, -1)
        ..cable(link, const V3(0, 0.62, 1.12))
        ..disc(const V3(0, 0.60, 1.14), V3.left, 0.05, 0.03, Paints.dark)
        ..box(const V3(0, 0.80, 1.22), 0.09, 1.60, 0.09, Paints.frame)
        ..stack(const V3(0, 0, 1.38), k.t * 0.36);
      for (final s in [1, -1]) {
        g.rod(p.grip(s), link, 0.010, Paints.steel);
      }
      return Shot(p, g);
    },
    setup: ('Feet on the plate, knees soft, back straight, shoulders reaching towards the handle.', 'Pieds sur la plaque, genoux souples, dos droit, épaules étirées vers la poignée.'),
    go: ('Pull the handle to the belly button, elbows brushing your sides, and squeeze the shoulder blades.', 'Amenez la poignée au nombril, coudes le long du corps, et serrez les omoplates.'),
    back: ('Let the arms go long and the shoulder blades open, without bending over.', 'Laissez les bras s\'allonger et les omoplates s\'ouvrir, sans vous pencher.'),
    wrong: const [
      Mistake(Flaw.swing, Spot.back, ('Rowing with the lower back', 'Ramer avec les lombaires'), ('Keep the torso almost still: only a few degrees, forward and back.', 'Gardez le buste presque immobile : quelques degrés, pas plus.')),
      roundedBack,
    ],
  ),
  Move(
    'lat-pullover',
    yaw: 112,
    works: const [Region.lats],
    helps: const [Region.triceps, Region.abs],
    act: (k) {
      final p = standing(k, hip: 0.925, z: -0.12, lean: k.at(34, 18) + k.by(Flaw.swing, k.at(4, 26)), neck: -12)..legs = foot(0.12, -0.05, kneeOut: 0.1);
      final a = k.at(128, 12);
      p.arms = k.flaw == Flaw.elbows
          ? Arm(k.move(p.shoulder(1) + swing(128) * 0.58, V3(0.17, 0.98, 0.20)), elbow: const V3(0.3, -0.6, -1), thumb: over)
          : stretched(p, swing(a, -4), elbow: V3(0.7, k.at(-0.7, 0), k.at(-0.2, -1)), thumb: over);
      final mid = (p.grip(1) + p.grip(-1)) * 0.5;
      final g = Gear()
        ..rod(mid - const V3(0.26, 0, 0), mid + const V3(0.26, 0, 0), 0.015, Paints.steel)
        ..cable(mid, const V3(0, 2.02, 0.72))
        ..column(const V3(0, 2.02, 0.72), back: 0.10)
        ..stack(const V3(0, 0, 0.98), k.t * 0.40);
      return Shot(p, g);
    },
    setup: ('One step back from the high pulley, bend slightly at the hips, arms long in front.', 'Un pas en arrière de la poulie haute, buste légèrement penché, bras longs devant vous.'),
    go: ('Sweep the bar down to your thighs in a wide arc, arms almost straight.', 'Ramenez la barre vers les cuisses en un grand arc, bras presque tendus.'),
    back: ('Follow the bar back up slowly until the arms are level with your ears.', 'Accompagnez la remontée lentement, jusqu\'à avoir les bras à hauteur des oreilles.'),
    wrong: const [
      Mistake(Flaw.elbows, Spot.elbows, ('Bending the elbows', 'Plier les coudes'), ('Lock a small bend and keep it. Think of your hands as hooks.', 'Gardez une légère flexion fixe. Vos mains ne sont que des crochets.')),
      shrugging,
    ],
  ),
  Move(
    'pull-up',
    yaw: 155,
    pitch: 4,
    works: const [Region.lats],
    helps: const [Region.biceps, Region.midBack, Region.forearms],
    act: _pullUp,
    setup: ('Hang with long arms, hands wider than the shoulders, ribs in, glutes tight.', 'Suspendu bras longs, mains plus larges que les épaules, côtes rentrées, fessiers serrés.'),
    go: ('Pull the shoulders down first, then drive the elbows to your ribs until the chin passes the bar.', 'Abaissez d\'abord les épaules, puis tirez les coudes vers les côtes jusqu\'à passer le menton.'),
    back: ('Lower yourself under control until the arms are straight again.', 'Redescendez en contrôlant jusqu\'à retrouver les bras tendus.'),
    wrong: const [
      Mistake(Flaw.swing, Spot.hips, ('Kicking with the legs', 'Donner des coups de jambes'), ('Cross the ankles and squeeze the glutes so the body stays still.', 'Croisez les chevilles et serrez les fessiers pour que le corps reste fixe.')),
      Mistake(Flaw.half, Spot.neck, ('Chin never reaching the bar', 'Menton qui n\'atteint pas la barre'), ('Use the assisted machine until you own the full height.', 'Passez par la machine assistée jusqu\'à maîtriser toute la hauteur.')),
    ],
  ),
  Move(
    'assisted-pull-up',
    yaw: 150,
    pitch: 4,
    works: const [Region.lats],
    helps: const [Region.biceps, Region.midBack],
    act: (k) => _pullUp(k, assisted: true),
    setup: ('Knees on the pad, arms long, chest up. More weight on the stack means more help.', 'Genoux sur le coussin, bras longs, poitrine sortie. Plus la charge est lourde, plus la machine aide.'),
    go: ('Drive the elbows down to your ribs until the chin passes the handles.', 'Tirez les coudes vers les côtes jusqu\'à passer le menton au-dessus des poignées.'),
    back: ('Resist the way down for two seconds, to fully straight arms.', 'Freinez la descente deux secondes, jusqu\'aux bras tendus.'),
    wrong: const [
      Mistake(Flaw.half, Spot.neck, ('Bouncing in the middle', 'Rebondir au milieu'), ('Straight arms at the bottom, chin over at the top. Add help if needed.', 'Bras tendus en bas, menton au-dessus en haut. Ajoutez de l\'aide s\'il le faut.')),
      shrugging,
    ],
  ),
  Move(
    'barbell-row',
    yaw: 62,
    bar: true,
    works: const [Region.lats, Region.midBack],
    helps: const [Region.biceps, Region.rearDelt, Region.lowerBack],
    act: (k) {
      final p = _bent(k);
      p.arms = Arm(k.move(hang(p, 0.27, 0.165), V3(0.27, 0.835 + k.by(Flaw.swing, 0.12), 0.075)), elbow: p.chest.r(const V3(0.35, -0.2, -1)), thumb: over);
      return Shot(p, Gear()..bar(p, k));
    },
    setup: ('Soft knees, hips back, torso leaning well forward, bar hanging under the shoulders.', 'Genoux souples, hanches en arrière, buste bien penché, barre suspendue sous les épaules.'),
    go: ('Pull the bar to the lower ribs, elbows going up and back.', 'Tirez la barre vers le bas des côtes, coudes vers le haut et l\'arrière.'),
    back: ('Lower it until the arms are long. The torso does not move.', 'Redescendez jusqu\'aux bras tendus. Le buste ne bouge pas.'),
    wrong: const [
      roundedBack,
      Mistake(Flaw.swing, Spot.back, ('Standing up to lift it', 'Se redresser pour monter la barre'), ('Pick an angle and keep it. If the torso rises, take weight off.', 'Choisissez un angle et gardez-le. Si le buste se relève, allégez.')),
    ],
  ),
  Move(
    'dumbbell-row',
    yaw: -58,
    near: -1,
    works: const [Region.lats, Region.midBack],
    helps: const [Region.biceps, Region.rearDelt],
    act: (k) {
      final p = Pose(hip: const V3(0, 0.915, -0.02), lean: 80, turn: 0, tilt: 0, round: k.by(Flaw.roundBack, 48), neck: -14, shrug: 0)
        ..legs = foot(0.13, 0)
        ..arms = const Arm(V3(0, 0, 0));
      p.leftLeg = through(p.hipJoint(1), const V3(0.10, 0.515, -0.03), const V3(0.10, 0.525, -0.45), follow: 165);
      p.rightLeg = foot(0.24, -0.10, out: 18).mirrored;
      p.leftArm = const Arm(V3(0.17, 0.470, 0.545), elbow: V3(1, 0, -0.4), thumb: over, hand: V3(0, -0.12, 1), open: true);
      final low = V3(-0.235, 0.385, 0.42), high = V3(-0.235, 0.84, 0.17);
      p.rightArm = Arm(k.flaw == Flaw.elbows ? k.move(low, const V3(-0.52, 0.80, 0.42)) : k.move(low, high), elbow: k.flaw == Flaw.elbows ? const V3(-0.8, 1, 0) : const V3(-0.12, 1, -0.55), thumb: ahead);
      return Shot(p, Gear()
        ..bench(0.455, -0.62, 0.66)
        ..dumbbells(p, left: false));
    },
    setup: ('One knee and one hand on the bench, back flat like a table, weight hanging.', 'Un genou et une main sur le banc, dos plat comme une table, haltère suspendu.'),
    go: ('Pull the dumbbell towards your hip, not your shoulder, elbow close to the body.', 'Tirez l\'haltère vers la hanche, pas vers l\'épaule, coude près du corps.'),
    back: ('Lower it until the shoulder blade opens and the arm is long.', 'Redescendez jusqu\'à ouvrir l\'omoplate, bras long.'),
    wrong: const [
      Mistake(Flaw.elbows, Spot.elbows, ('Elbow going out to the side', 'Coude qui part sur le côté'), ('Slide the elbow along your ribs, towards the hip.', 'Faites glisser le coude le long des côtes, vers la hanche.')),
      roundedBack,
    ],
  ),
  Move(
    't-bar-row',
    yaw: 66,
    bar: true,
    works: const [Region.midBack, Region.lats],
    helps: const [Region.biceps, Region.rearDelt, Region.lowerBack],
    act: (k) {
      final p = _bent(k, lean: 48, hip: 0.85, z: -0.18)..legs = foot(0.21, 0, out: 20, kneeOut: 0.2);
      p.arms = Arm(k.move(hang(p, 0.05, 0.16), V3(0.05, 0.79 + k.by(Flaw.swing, 0.12), 0.115)), elbow: p.chest.r(const V3(0.3, -0.3, -1)), thumb: ahead);
      final g = p.grip(1), under = V3(0, g.y - 0.06, g.z);
      const pivot = V3(0, 0.05, -0.80);
      final way = (under - pivot).unit, tip = under + way * 0.42;
      final gear = Gear()
        ..rod(pivot, tip, 0.016, Paints.steel)
        ..rod(under + way * 0.18, tip, 0.025, Paints.steel)
        ..rod(p.grip(1), p.grip(-1), 0.012, Paints.dark)
        ..grab(p, 1)
        ..grab(p, -1)
        ..box(const V3(0, 0.03, -0.82), 0.24, 0.06, 0.16, Paints.frame);
      var at = 0.24;
      for (final kg in k.plates!.take(4)) {
        gear.disc(under + way * at, way, Paints.plateRadius(kg) * 0.86, 0.045, Paints.plate(kg));
        at += 0.05;
      }
      return Shot(p, gear);
    },
    setup: ('Straddle the bar, hips back, chest proud, hands on the close handle.', 'À cheval sur la barre, hanches en arrière, poitrine sortie, mains sur la poignée serrée.'),
    go: ('Pull the handle to your belly and pinch the shoulder blades together.', 'Tirez la poignée vers le ventre et serrez les omoplates.'),
    back: ('Lower slowly until the arms are straight and the back is stretched.', 'Redescendez lentement, bras tendus, dos étiré.'),
    wrong: const [
      roundedBack,
      Mistake(Flaw.swing, Spot.back, ('Heaving with the hips', 'Donner un coup de hanches'), ('Keep the torso angle fixed and let the elbows do the travelling.', 'Gardez l\'angle du buste et laissez les coudes faire le trajet.')),
    ],
  ),
  Move(
    'machine-row',
    yaw: 128,
    works: const [Region.midBack, Region.lats],
    helps: const [Region.biceps, Region.rearDelt],
    act: (k) {
      final p = seated(k, y: 0.53, lean: 4 - k.by(Flaw.swing, 22 * k.t), reach: k.at(0.04, -0.02), feet: 0.24, footZ: 0.36);
      p.arms = Arm(k.move(const V3(0.22, 0.86, 0.665), V3(0.24, 0.82, 0.235 - k.by(Flaw.swing, 0.12))), elbow: const V3(0.35, -0.5, -1), thumb: const V3(0, 1, 0.2));
      final g = Gear()
        ..stool(p.hip)
        ..pad(const V3(0, 0.74, 0.165), const V3(0, 1.02, 0.185), const V3(0, 0, -1), width: 0.26)
        ..rod(const V3(0, 0.86, 0.24), const V3(0, 0.86, 0.72), 0.022, Paints.frame)
        ..box(const V3(0, 0.70, 0.76), 0.09, 1.40, 0.09, Paints.frame)
        ..grab(p, 1)
        ..grab(p, -1)
        ..stack(const V3(0, 0, 0.94), k.t * 0.32);
      for (final s in [1, -1]) {
        g.rod(p.grip(s), V3(s * 0.27, 0.30, 0.74), 0.018, Paints.dark);
        g.rod(V3(s * 0.27, 0.30, 0.74), V3(0, 0.30, 0.76), 0.018, Paints.dark);
      }
      return Shot(p, g);
    },
    setup: ('Set the pad so the arms can stretch fully, chest against it, feet flat.', 'Réglez le coussin pour pouvoir tendre les bras, poitrine calée, pieds à plat.'),
    go: ('Pull the elbows behind you and hold the squeeze for a beat.', 'Tirez les coudes derrière vous et tenez la contraction un instant.'),
    back: ('Let the handles take your shoulders forward, slowly.', 'Laissez les poignées ramener vos épaules vers l\'avant, lentement.'),
    wrong: const [
      Mistake(Flaw.swing, Spot.shoulders, ('Chest leaving the pad', 'Poitrine qui décolle du coussin'), ('Glue the chest to the pad. If it lifts, drop a plate.', 'Collez la poitrine au coussin. Si elle décolle, retirez une plaque.')),
      shrugging,
    ],
  ),
  Move(
    'deadlift',
    yaw: 58,
    bar: true,
    works: const [Region.lowerBack, Region.glutes, Region.hamstrings],
    helps: const [Region.quads, Region.traps, Region.lats],
    act: (k) {
      final a = part(k.t, 0, 0.62), b = part(k.t, 0.25, 1);
      // A rounded back brings the shoulders down: the plates stay on the floor because the trunk is held higher.
      // The legs push first and the back keeps its angle; past the knees, the hips come through.
      final low = 1 - (b * 0.88 + a * 0.12), round = k.by(Flaw.roundBack, low);
      final p = standing(k, hip: lerp(0.662, 0.945, a * 0.55 + b * 0.45) + 0.08 * round, z: lerp(-0.315, 0, a * 0.2 + b * 0.8), lean: 65 * low - 22 * round, neck: lerp(-24, 0, b))..legs = foot(0.12, 0, kneeOut: 0.12, k: k)..close = true;
      p.arms = Arm(hang(p, 0.265, lerp(0.085, 0.115, k.t) + k.by(Flaw.drift, 0.20 * (1 - k.t) + 0.06)), elbow: const V3(0.3, 0, -1), thumb: over);
      return Shot(p, Gear()..bar(p, k));
    },
    setup: ('Bar over the middle of the feet, shins close, hips above the knees, back flat.', 'Barre au-dessus du milieu des pieds, tibias proches, hanches plus hautes que les genoux, dos plat.'),
    go: ('Push the floor away with your legs, then bring the hips to the bar. Stand tall.', 'Poussez le sol avec les jambes, puis amenez les hanches vers la barre. Tenez-vous droit.'),
    back: ('Send the hips back first, bend the knees once the bar has passed them.', 'Reculez d\'abord les hanches, pliez les genoux une fois la barre passée.'),
    wrong: const [
      roundedBack,
      Mistake(Flaw.drift, Spot.hands, ('Bar drifting away from the legs', 'Barre qui s\'éloigne des jambes'), ('Keep it close enough to brush your shins and thighs.', 'Gardez-la assez près pour frôler tibias et cuisses.')),
    ],
  ),
  Move(
    'back-extension',
    yaw: 72,
    path: false,
    works: const [Region.lowerBack, Region.glutes],
    helps: const [Region.hamstrings],
    act: (k) {
      final p = Pose(hip: const V3(0, 0.93, 0.02), lean: k.at(122, 46) - k.by(Flaw.arch, 26 * k.t), round: k.at(14, 0) - k.by(Flaw.arch, 34 * k.t), neck: k.at(6, -4));
      p.legs = Leg(const V3(0.10, 0.325, -0.585), knee: const V3(0, -0.7, 0.7), toes: const V3(0.05, 0.1, 1), sole: const V3(0, -1, 0.1));
      p.arms = onChest(p);
      const u = V3(0, 0.707, 0.707), n = V3(0, 0.707, -0.707);
      const hip = V3(0, 0.93, 0.02);
      final g = Gear()
        ..pad(hip - u * 0.36 - n * 0.10, hip - u * 0.05 - n * 0.10, n, width: 0.34)
        ..rod(hip - u * 0.20 - n * 0.17, const V3(0, 0.04, 0.20), 0.026, Paints.frame)
        ..rod(const V3(0, 0.05, 0.42), const V3(0, 0.05, -0.80), 0.026, Paints.frame)
        ..rod(const V3(0, 0.05, -0.74), const V3(0, 0.46, -0.72), 0.024, Paints.frame)
        ..roller(const V3(0, 0.44, -0.68))
        ..box(const V3(0, 0.235, -0.52), 0.42, 0.03, 0.32, Paints.dark)
        ..box(const V3(0, 0.03, 0.36), 0.5, 0.06, 0.08, Paints.frame);
      return Shot(p, g);
    },
    setup: ('Pad just below the hip bones so you can fold freely. Arms crossed.', 'Coussin juste sous l\'os des hanches pour pouvoir plier librement. Bras croisés.'),
    go: ('Squeeze the glutes and rise until the body is one straight line.', 'Serrez les fessiers et remontez jusqu\'à former une ligne droite.'),
    back: ('Fold at the hips, slowly, until the hamstrings stretch.', 'Pliez aux hanches, lentement, jusqu\'à étirer les ischios.'),
    wrong: const [
      Mistake(Flaw.arch, Spot.back, ('Going past the straight line', 'Monter trop haut'), ('Stop when shoulders, hips and heels line up. Higher only loads the lower back.', 'Arrêtez quand épaules, hanches et talons sont alignés. Plus haut, on ne fait que charger les lombaires.')),
      rushed,
    ],
  ),
  Move(
    'shrug',
    yaw: 150,
    works: const [Region.traps],
    helps: const [Region.forearms],
    act: (k) {
      final p = standing(k, shrug: k.at(-0.015, 0.09), lean: 3, neck: k.by(Flaw.neck, 6))..legs = foot(0.12, 0);
      p.arms = Arm(hang(p, 0.31, 0.02) + V3(0, k.by(Flaw.elbows, 0.13 * k.t), 0), elbow: const V3(0.4, 0, -1), thumb: ahead);
      return Shot(p, Gear()..dumbbells(p, size: 1.1));
    },
    setup: ('Stand tall, dumbbells at your sides, arms long and relaxed.', 'Debout bien droit, haltères le long du corps, bras longs et relâchés.'),
    go: ('Lift the shoulders straight up, as if to touch your ears, and hold one second.', 'Montez les épaules à la verticale, comme pour toucher les oreilles, et tenez une seconde.'),
    back: ('Lower them slowly, as far down as they go.', 'Redescendez lentement, le plus bas possible.'),
    wrong: const [
      Mistake(Flaw.elbows, Spot.elbows, ('Bending the arms to help', 'Plier les bras pour aider'), ('The arms are ropes. Only the shoulders move.', 'Les bras sont des cordes. Seules les épaules bougent.')),
      Mistake(Flaw.neck, Spot.neck, ('Poking the head forward', 'Avancer la tête'), ('Look straight ahead and keep the chin tucked.', 'Regardez droit devant et gardez le menton rentré.')),
    ],
  ),
];
