/** The cardio machines of a gym. They are only shown: nothing about them is logged, and the server does not know them. */
export const CARDIO: readonly { slug: string; name: readonly [en: string, fr: string] }[] = [
  { slug: 'treadmill', name: ['Treadmill', 'Tapis de course'] },
  { slug: 'incline-walk', name: ['Incline walk', 'Marche inclinée'] },
  { slug: 'upright-bike', name: ['Upright bike', 'Vélo droit'] },
  { slug: 'spin-bike', name: ['Spin bike', 'Vélo de spinning'] },
  { slug: 'recumbent-bike', name: ['Recumbent bike', 'Vélo semi-allongé'] },
  { slug: 'air-bike', name: ['Air bike', 'Vélo à air'] },
  { slug: 'elliptical', name: ['Elliptical', 'Vélo elliptique'] },
  { slug: 'stair-climber', name: ['Stair climber', "Simulateur d'escalier"] },
  { slug: 'rowing-machine', name: ['Rowing machine', 'Rameur'] },
  { slug: 'ski-machine', name: ['Ski machine', 'Machine de ski'] },
];
