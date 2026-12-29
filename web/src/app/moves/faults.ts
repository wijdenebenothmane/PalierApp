import { Mistake } from './move';
import type { Say } from './move';

// Mistakes and sentences shared by the movements on machines and pulleys.
export const throwing = new Mistake(
  'swing',
  'back',
  ['Throwing the body back', 'Se jeter en arrière'],
  ['Lean back a touch, then stop moving. Only the arms travel.', 'Penchez-vous à peine, puis ne bougez plus. Seuls les bras travaillent.'],
);
export const elbowsLeaving = new Mistake(
  'elbows',
  'elbows',
  ['Elbows moving', 'Coudes qui bougent'],
  ['Fix the upper arms in place. The elbow is a hinge, nothing else.', 'Fixez le haut des bras. Le coude est une charnière, rien de plus.'],
);
export const leaning = new Mistake(
  'swing',
  'back',
  ['Leaning to help', "S'aider en se penchant"],
  ['Stand tall and brace the belly. Take one plate off if you must lean.', "Restez droit, ventre gainé. Retirez une plaque s'il faut se pencher."],
);
export const heaving = new Mistake(
  'swing',
  'back',
  ['Heaving with the back', 'Tirer avec le dos'],
  ['Keep the torso at the same angle. The elbows do the travelling.', 'Gardez le buste au même angle. Ce sont les coudes qui font le trajet.'],
);
export const legsDropping = new Mistake(
  'rush',
  'feet',
  ['Letting the weight drop', 'Laisser retomber la charge'],
  ['Count two full seconds on the way back.', 'Comptez deux vraies secondes au retour.'],
);
export const shortSteps = new Mistake(
  'half',
  'feet',
  ['Stopping halfway', "S'arrêter à mi-chemin"],
  ['Lighten the load until you can finish every rep.', "Allégez jusqu'à pouvoir finir chaque répétition."],
);
export const shallow = new Mistake(
  'half',
  'knees',
  ['Barely bending the knees', 'Plier à peine les genoux'],
  ['Take weight off and go down to a right angle.', "Allégez et descendez jusqu'à l'angle droit."],
);
export const bouncing = new Mistake(
  'lock',
  'knees',
  ['Bouncing with the knees', 'Rebondir avec les genoux'],
  ['Keep the legs still. Only the ankles move.', 'Gardez les jambes fixes. Seules les chevilles bougent.'],
);
export const folding = new Mistake(
  'swing',
  'back',
  ['Folding forward', 'Se plier en avant'],
  ['Keep the chest open. The hips go straight down.', 'Gardez la poitrine ouverte. Le bassin descend à la verticale.'],
);
export const bentArms = new Mistake('elbows', 'elbows', ['Bending the elbows', 'Plier les coudes'], ['Keep the same soft bend from start to finish.', 'Gardez le même léger pli du début à la fin.']);
export const hipsDoing = new Mistake(
  'swing',
  'hips',
  ['Moving from the hips', 'Bouger depuis les hanches'],
  ['The hips stay still. Curl the ribs towards the pelvis.', 'Le bassin reste fixe. Enroulez les côtes vers le bassin.'],
);
export const jerking = new Mistake('rush', 'back', ['Rushing the way back', 'Revenir trop vite'], ['Resist for two full seconds, belly tight.', 'Freinez deux vraies secondes, ventre gainé.']);

export const letUp: Say = ['Let it go back up slowly, to a full stretch.', "Laissez remonter lentement, jusqu'à l'étirement complet."];
export const letBack: Say = ['Come back slowly until the arms are straight.', "Revenez lentement jusqu'aux bras tendus."];
export const lowerSlowly: Say = ['Lower slowly until the arms are straight.', "Redescendez lentement jusqu'aux bras tendus."];
export const heelsDown: Say = ['Let the heels sink slowly, down to a deep stretch.', "Laissez descendre les talons lentement, jusqu'à bien étirer."];
export const pushUp: Say = ['Push the bar back up until the arms are straight.', "Repoussez la barre jusqu'aux bras tendus."];
export const standUp: Say = ['Push through the whole foot to stand back up.', 'Poussez avec tout le pied pour remonter.'];
export const openSlowly: Say = ['Open again slowly until the chest is stretched.', "Rouvrez lentement jusqu'à étirer la poitrine."];
export const uncurl: Say = ['Uncurl slowly, one vertebra at a time.', 'Déroulez lentement, une vertèbre après l’autre.'];
