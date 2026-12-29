import 'move.dart';

// Mistakes and sentences shared by the movements on machines and pulleys.
const throwing = Mistake(
  Flaw.swing,
  Spot.back,
  ('Throwing the body back', 'Se jeter en arrière'),
  ('Lean back a touch, then stop moving. Only the arms travel.', 'Penchez-vous à peine, puis ne bougez plus. Seuls les bras travaillent.'),
);

const elbowsLeaving = Mistake(
  Flaw.elbows,
  Spot.elbows,
  ('Elbows moving', 'Coudes qui bougent'),
  ('Fix the upper arms in place. The elbow is a hinge, nothing else.', 'Fixez le haut des bras. Le coude est une charnière, rien de plus.'),
);

const leaning = Mistake(
  Flaw.swing,
  Spot.back,
  ('Leaning to help', 'S\'aider en se penchant'),
  ('Stand tall and brace the belly. Take one plate off if you must lean.', 'Restez droit, ventre gainé. Retirez une plaque s\'il faut se pencher.'),
);

const heaving = Mistake(
  Flaw.swing,
  Spot.back,
  ('Heaving with the back', 'Tirer avec le dos'),
  ('Keep the torso at the same angle. The elbows do the travelling.', 'Gardez le buste au même angle. Ce sont les coudes qui font le trajet.'),
);

const legsDropping = Mistake(Flaw.rush, Spot.feet, ('Letting the weight drop', 'Laisser retomber la charge'), ('Count two full seconds on the way back.', 'Comptez deux vraies secondes au retour.'));

const shortSteps = Mistake(
  Flaw.half,
  Spot.feet,
  ('Stopping halfway', 'S\'arrêter à mi-chemin'),
  ('Lighten the load until you can finish every rep.', 'Allégez jusqu\'à pouvoir finir chaque répétition.'),
);

const shallow = Mistake(
  Flaw.half,
  Spot.knees,
  ('Barely bending the knees', 'Plier à peine les genoux'),
  ('Take weight off and go down to a right angle.', 'Allégez et descendez jusqu\'à l\'angle droit.'),
);

const bouncing = Mistake(
  Flaw.lock,
  Spot.knees,
  ('Bouncing with the knees', 'Rebondir avec les genoux'),
  ('Keep the legs still. Only the ankles move.', 'Gardez les jambes fixes. Seules les chevilles bougent.'),
);

const folding = Mistake(
  Flaw.swing,
  Spot.back,
  ('Folding forward', 'Se plier en avant'),
  ('Keep the chest open. The hips go straight down.', 'Gardez la poitrine ouverte. Le bassin descend à la verticale.'),
);

const bentArms = Mistake(Flaw.elbows, Spot.elbows, ('Bending the elbows', 'Plier les coudes'), ('Keep the same soft bend from start to finish.', 'Gardez le même léger pli du début à la fin.'));

const hipsDoing = Mistake(
  Flaw.swing,
  Spot.hips,
  ('Moving from the hips', 'Bouger depuis les hanches'),
  ('The hips stay still. Curl the ribs towards the pelvis.', 'Le bassin reste fixe. Enroulez les côtes vers le bassin.'),
);

const jerking = Mistake(Flaw.rush, Spot.back, ('Rushing the way back', 'Revenir trop vite'), ('Resist for two full seconds, belly tight.', 'Freinez deux vraies secondes, ventre gainé.'));

const (String, String) letUp = ('Let it go back up slowly, to a full stretch.', 'Laissez remonter lentement, jusqu\'à l\'étirement complet.');

const (String, String) letBack = ('Come back slowly until the arms are straight.', 'Revenez lentement jusqu\'aux bras tendus.');

const (String, String) lowerSlowly = ('Lower slowly until the arms are straight.', 'Redescendez lentement jusqu\'aux bras tendus.');

const (String, String) heelsDown = ('Let the heels sink slowly, down to a deep stretch.', 'Laissez descendre les talons lentement, jusqu\'à bien étirer.');

const (String, String) pushUp = ('Push the bar back up until the arms are straight.', 'Repoussez la barre jusqu\'aux bras tendus.');

const (String, String) standUp = ('Push through the whole foot to stand back up.', 'Poussez avec tout le pied pour remonter.');

const (String, String) openSlowly = ('Open again slowly until the chest is stretched.', 'Rouvrez lentement jusqu\'à étirer la poitrine.');

const (String, String) uncurl = ('Uncurl slowly, one vertebra at a time.', 'Déroulez lentement, une vertèbre après l’autre.');
