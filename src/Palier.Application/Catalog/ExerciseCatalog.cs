using System.Security.Cryptography;
using System.Text;
using Palier.Domain.Entities;
using Palier.Domain.Enums;
using static Palier.Domain.Enums.Equipment;
using static Palier.Domain.Enums.Muscle;

namespace Palier.Application.Catalog;

/// <summary>
/// Shared exercises, synced to the database at startup. The slug is the identity: names, aliases and
/// defaults can be edited here freely, but a slug must never change once released.
/// </summary>
public static class ExerciseCatalog
{
    public static IReadOnlyList<Exercise> All { get; } =
    [
        // Back
        E("lat-pulldown", "Lat pulldown", "Tirage vertical", Back, Cable, 8, 12, 2.5m, [Biceps], "lat pull down", "pulldown", "tirage poitrine", "poulie haute", "tirage haut", "lat machine", "vertical pull"),
        E("seated-cable-row", "Seated cable row", "Tirage horizontal", Back, Cable, 8, 12, 2.5m, [Biceps], "long pull", "long pulley", "low row", "seated row", "cable row", "rowing assis", "poulie basse", "tirage bas", "horizontal row"),
        E("lat-pullover", "Lat pullover", "Pull-over poulie", Back, Cable, 10, 15, 2.5m, [Triceps], "cable pullover", "pullover", "pull over", "straight arm pulldown", "pull over poulie haute", "bras tendus poulie"),
        E("pull-up", "Pull-up", "Traction", Back, Bodyweight, 5, 10, 2.5m, [Biceps], "pullups", "chin up", "chinup", "tractions", "traction pronation", "traction supination"),
        E("assisted-pull-up", "Assisted pull-up", "Traction assistée", Back, Machine, 6, 12, 5m, [Biceps], "tractions assistees", "assisted chin up"),
        E("barbell-row", "Barbell row", "Rowing barre", Back, Barbell, 6, 10, 2.5m, [Biceps], "bent over row", "rowing buste penche", "row barre", "pendlay row"),
        E("dumbbell-row", "Dumbbell row", "Rowing haltère", Back, Dumbbell, 8, 12, 2m, [Biceps], "one arm row", "single arm row", "rowing unilateral", "row haltere"),
        E("t-bar-row", "T-bar row", "Rowing T-bar", Back, Barbell, 6, 10, 2.5m, [Biceps], "tbar", "t bar", "rowing barre t"),
        E("machine-row", "Machine row", "Rowing machine", Back, Machine, 8, 12, 5m, [Biceps], "chest supported row", "hammer row", "row machine", "rowing convergent"),
        E("deadlift", "Deadlift", "Soulevé de terre", Back, Barbell, 3, 6, 5m, [Hamstrings, Glutes], "souleve de terre", "sdt", "conventional deadlift", "dead lift"),
        E("back-extension", "Back extension", "Extension lombaire", Back, Bodyweight, 10, 15, 2.5m, [Glutes, Hamstrings], "hyperextension", "lombaires", "banc a lombaires"),
        E("shrug", "Shrug", "Shrug", Back, Dumbbell, 10, 15, 2m, [], "shrugs", "haussement epaules", "trapezes", "traps"),
        E("machine-high-row", "Machine high row", "Tirage incliné machine", Back, Machine, 8, 12, 5m, [Biceps], "high row", "iso high row", "tirage haut convergent"),
        E("close-grip-pulldown", "Close-grip pulldown", "Tirage vertical serré", Back, Cable, 8, 12, 2.5m, [Biceps], "v bar pulldown", "tirage poitrine serre", "tirage triangle"),
        E("underhand-pulldown", "Underhand pulldown", "Tirage vertical supination", Back, Cable, 8, 12, 2.5m, [Biceps], "reverse grip pulldown", "supinated pulldown", "tirage supination"),
        E("neutral-grip-pulldown", "Neutral-grip pulldown", "Tirage vertical prise neutre", Back, Cable, 8, 12, 2.5m, [Biceps], "parallel grip pulldown", "tirage prise neutre"),
        E("one-arm-pulldown", "One-arm pulldown", "Tirage vertical à un bras", Back, Cable, 8, 12, 2.5m, [Biceps], "single arm pulldown", "tirage vertical unilateral"),
        E("wide-grip-cable-row", "Wide-grip cable row", "Tirage horizontal prise large", Back, Cable, 8, 12, 2.5m, [Biceps, Shoulders], "wide seated row", "rowing poulie prise large"),
        E("one-arm-cable-row", "One-arm cable row", "Tirage horizontal à un bras", Back, Cable, 8, 12, 2.5m, [Biceps], "single arm cable row", "tirage horizontal unilateral"),
        E("standing-cable-row", "Standing cable row", "Tirage poulie debout", Back, Cable, 8, 12, 2.5m, [Biceps], "rowing poulie debout"),
        E("smith-row", "Smith machine row", "Rowing Smith machine", Back, Barbell, 6, 10, 2.5m, [Biceps], "smith row", "rowing smith", "rowing cadre guide"),
        E("inverted-row", "Inverted row", "Rowing inversé", Back, Bodyweight, 8, 15, 2.5m, [Biceps], "australian pull up", "body row", "traction australienne", "traction horizontale"),
        E("machine-shrug", "Machine shrug", "Shrug machine", Back, Machine, 10, 15, 5m, [Forearms], "shrug guide", "haussement epaules machine"),

        // Chest
        E("bench-press", "Bench press", "Développé couché", Chest, Barbell, 5, 8, 2.5m, [Triceps, Shoulders], "bench", "barbell bench press", "dc", "dev couche", "developpe couche barre"),
        E("incline-bench-press", "Incline bench press", "Développé incliné", Chest, Barbell, 6, 10, 2.5m, [Triceps, Shoulders], "incline bench", "incline barbell press", "di", "developpe incline barre"),
        E("dumbbell-bench-press", "Dumbbell bench press", "Développé couché haltères", Chest, Dumbbell, 8, 12, 2m, [Triceps, Shoulders], "dumbbell press", "db bench", "db press", "dc halteres", "flat dumbbell press"),
        E("incline-dumbbell-press", "Incline dumbbell press", "Développé incliné haltères", Chest, Dumbbell, 8, 12, 2m, [Triceps, Shoulders], "incline db press", "incline dumbbell bench", "di halteres", "incline halteres"),
        E("chest-press", "Chest press", "Presse pectoraux", Chest, Machine, 8, 12, 5m, [Triceps, Shoulders], "machine chest press", "chest press machine", "developpe machine", "presse pecs"),
        E("incline-chest-press", "Incline chest press", "Presse inclinée", Chest, Machine, 8, 12, 5m, [Triceps, Shoulders], "incline machine press", "hammer incline", "presse inclinee pectoraux"),
        E("pec-deck", "Pec deck", "Pec deck", Chest, Machine, 10, 15, 5m, [], "pec fly", "machine fly", "butterfly", "chest fly machine", "peck deck", "pec dec", "ecarte machine"),
        E("cable-fly", "Cable fly", "Écarté poulie", Chest, Cable, 10, 15, 2.5m, [], "cable crossover", "crossover", "vis a vis", "ecarte poulie", "cable flies", "poulie vis a vis", "high cable fly", "ecarte poulie haute"),
        E("dumbbell-fly", "Dumbbell fly", "Écarté haltères", Chest, Dumbbell, 10, 15, 2m, [], "chest fly", "ecarte couche", "flyes", "db fly"),
        E("dip", "Dip", "Dips", Chest, Bodyweight, 6, 12, 2.5m, [Triceps], "dips", "chest dip", "parallel dips", "repulsion barres paralleles"),
        E("push-up", "Push-up", "Pompe", Chest, Bodyweight, 10, 20, 2.5m, [Triceps], "pushups", "pompes", "press up"),
        E("smith-bench-press", "Smith machine bench press", "Développé couché Smith machine", Chest, Barbell, 6, 10, 2.5m, [Triceps, Shoulders], "smith bench", "smith bench press", "developpe couche smith", "developpe couche guide"),
        E("smith-incline-press", "Smith machine incline press", "Développé incliné Smith machine", Chest, Barbell, 6, 10, 2.5m, [Triceps, Shoulders], "smith incline", "incline smith press", "developpe incline smith"),
        E("smith-decline-press", "Smith machine decline press", "Développé décliné Smith machine", Chest, Barbell, 6, 10, 2.5m, [Triceps, Shoulders], "smith decline", "decline smith press", "developpe decline", "decline bench press"),
        E("mid-cable-fly", "Mid cable fly", "Écarté poulie à mi-hauteur", Chest, Cable, 10, 15, 2.5m, [Shoulders], "chest height cable fly", "ecarte poulie milieu"),
        E("low-cable-fly", "Low cable fly", "Écarté poulie basse", Chest, Cable, 10, 15, 2.5m, [Shoulders], "low to high cable fly", "low cable crossover", "vis a vis poulie basse"),
        E("incline-cable-fly", "Incline cable fly", "Écarté incliné poulie", Chest, Cable, 10, 15, 2.5m, [Shoulders], "ecarte poulie banc incline"),
        E("cable-chest-press", "Cable chest press", "Développé poulie debout", Chest, Cable, 8, 12, 2.5m, [Triceps, Shoulders], "standing cable press", "developpe pectoraux poulie"),

        // Shoulders
        E("overhead-press", "Overhead press", "Développé militaire", Shoulders, Barbell, 5, 8, 2.5m, [Triceps], "ohp", "military press", "shoulder press barbell", "dev militaire", "developpe epaules barre"),
        E("dumbbell-shoulder-press", "Dumbbell shoulder press", "Développé épaules haltères", Shoulders, Dumbbell, 8, 12, 2m, [Triceps], "db shoulder press", "shoulder press", "arnold press", "developpe epaules", "seated dumbbell press"),
        E("machine-shoulder-press", "Machine shoulder press", "Presse épaules", Shoulders, Machine, 8, 12, 5m, [Triceps], "shoulder press machine", "developpe epaules machine"),
        E("lateral-raise", "Lateral raise", "Élévation latérale", Shoulders, Dumbbell, 12, 20, 1m, [], "side raise", "lat raise", "lateral raises", "elevations laterales", "oiseau lateral", "side lateral"),
        E("cable-lateral-raise", "Cable lateral raise", "Élévation latérale poulie", Shoulders, Cable, 12, 20, 1.25m, [], "lateral raise cable", "elevations laterales poulie"),
        E("face-pull", "Face pull", "Face pull", Shoulders, Cable, 12, 20, 2.5m, [Back], "facepull", "face pulls", "tirage visage"),
        E("rear-delt-fly", "Rear delt fly", "Oiseau", Shoulders, Machine, 12, 20, 5m, [Back], "reverse fly", "reverse pec deck", "rear delt", "oiseau machine", "arriere epaule", "oiseaux"),
        E("upright-row", "Upright row", "Rowing menton", Shoulders, Barbell, 8, 12, 2.5m, [Biceps], "tirage menton"),
        E("front-raise", "Front raise", "Élévation frontale", Shoulders, Dumbbell, 10, 15, 1m, [], "front raises", "elevations frontales"),
        E("machine-lateral-raise", "Machine lateral raise", "Élévation latérale machine", Shoulders, Machine, 12, 20, 5m, [], "lateral raise machine", "elevations laterales machine"),
        E("smith-shoulder-press", "Smith machine shoulder press", "Développé épaules Smith machine", Shoulders, Barbell, 6, 10, 2.5m, [Triceps], "smith shoulder press", "smith overhead press", "developpe epaules smith", "developpe militaire guide"),
        E("cable-shoulder-press", "Cable shoulder press", "Développé épaules poulie", Shoulders, Cable, 8, 12, 2.5m, [Triceps], "seated cable press", "developpe militaire poulie"),
        E("cable-front-raise", "Cable front raise", "Élévation frontale poulie", Shoulders, Cable, 10, 15, 1.25m, [Chest], "elevations frontales poulie"),
        E("cable-rear-delt-fly", "Cable rear delt fly", "Oiseau poulie", Shoulders, Cable, 12, 20, 1.25m, [Back], "reverse cable fly", "reverse cable crossover", "oiseau a la poulie"),
        E("cable-upright-row", "Cable upright row", "Rowing menton poulie", Shoulders, Cable, 10, 15, 2.5m, [Biceps], "tirage menton poulie"),
        E("cable-external-rotation", "Cable external rotation", "Rotation externe poulie", Shoulders, Cable, 12, 20, 1.25m, [], "external rotation", "rotation externe", "coiffe des rotateurs", "rotator cuff"),

        // Biceps
        E("barbell-curl", "Barbell curl", "Curl barre", Biceps, Barbell, 8, 12, 2.5m, [Forearms], "biceps curl", "bicep curl", "ez curl", "curl barre ez", "ez bar curl", "curl biceps"),
        E("dumbbell-curl", "Dumbbell curl", "Curl haltères", Biceps, Dumbbell, 8, 12, 1m, [Forearms], "db curl", "alternate curl", "curl alterne", "curl haltere"),
        E("hammer-curl", "Hammer curl", "Curl marteau", Biceps, Dumbbell, 8, 12, 1m, [Forearms], "hammer", "marteau", "curl prise marteau"),
        E("incline-curl", "Incline curl", "Curl incliné", Biceps, Dumbbell, 8, 12, 1m, [], "incline dumbbell curl", "curl banc incline"),
        E("preacher-curl", "Preacher curl", "Curl pupitre", Biceps, Machine, 8, 12, 2.5m, [], "larry scott", "curl larry", "scott curl", "pupitre", "machine biceps curl", "curl machine"),
        E("cable-curl", "Cable curl", "Curl poulie", Biceps, Cable, 10, 15, 2.5m, [Forearms], "bicep cable curl", "curl a la poulie", "curl poulie basse"),
        E("cable-hammer-curl", "Cable hammer curl", "Curl marteau à la corde", Biceps, Cable, 10, 15, 2.5m, [Forearms], "rope curl", "rope hammer curl", "curl corde", "curl marteau poulie"),
        E("bayesian-curl", "Bayesian curl", "Curl bayésien", Biceps, Cable, 10, 15, 1.25m, [Forearms], "behind the back cable curl", "curl poulie bras derriere"),
        E("high-cable-curl", "High cable curl", "Curl poulie haute", Biceps, Cable, 10, 15, 1.25m, [], "overhead cable curl", "double biceps cable curl", "curl vis a vis"),

        // Triceps
        E("triceps-pushdown", "Triceps pushdown", "Extension triceps poulie", Triceps, Cable, 10, 15, 2.5m, [], "pushdown", "push down", "triceps rope", "rope pushdown", "tricep pushdown", "triceps poulie", "triceps corde", "extension poulie haute"),
        E("overhead-triceps-extension", "Overhead triceps extension", "Extension triceps nuque", Triceps, Cable, 10, 15, 2.5m, [], "overhead extension", "triceps overhead", "extension nuque", "french press"),
        E("skull-crusher", "Skull crusher", "Barre au front", Triceps, Barbell, 8, 12, 2.5m, [], "skullcrusher", "lying triceps extension", "barre front"),
        E("close-grip-bench-press", "Close-grip bench press", "Développé couché serré", Triceps, Barbell, 6, 10, 2.5m, [Chest], "close grip bench", "dc serre", "developpe serre"),
        E("triceps-dip-machine", "Triceps dip machine", "Dips machine", Triceps, Machine, 8, 12, 5m, [Chest], "dip machine", "seated dip"),
        E("machine-triceps-extension", "Machine triceps extension", "Extension triceps machine", Triceps, Machine, 10, 15, 2.5m, [], "triceps extension machine", "triceps machine", "seated triceps extension"),
        E("bar-pushdown", "Bar pushdown", "Extension triceps barre", Triceps, Cable, 10, 15, 2.5m, [], "straight bar pushdown", "triceps bar pushdown", "triceps barre poulie", "extension poulie barre"),
        E("one-arm-pushdown", "One-arm pushdown", "Extension triceps à un bras", Triceps, Cable, 10, 15, 1.25m, [], "single arm pushdown", "one arm triceps extension", "extension triceps unilaterale"),
        E("smith-close-grip-press", "Smith machine close-grip press", "Développé serré Smith machine", Triceps, Barbell, 6, 10, 2.5m, [Chest], "smith close grip bench", "developpe serre smith"),

        // Forearms
        E("wrist-curl", "Wrist curl", "Curl poignets", Forearms, Dumbbell, 12, 20, 1m, [], "flexion poignets", "avant bras", "forearm curl"),

        // Quads
        E("squat", "Squat", "Squat", Quads, Barbell, 5, 8, 5m, [Glutes, Hamstrings], "back squat", "barbell squat", "squat barre", "squats"),
        E("front-squat", "Front squat", "Squat avant", Quads, Barbell, 5, 8, 2.5m, [Glutes], "squat devant"),
        E("hack-squat", "Hack squat", "Hack squat", Quads, Machine, 8, 12, 5m, [Glutes], "hack", "machine squat"),
        E("smith-squat", "Smith machine squat", "Squat Smith machine", Quads, Barbell, 6, 10, 5m, [Glutes], "smith squat", "squat guide", "squat cadre guide"),
        E("leg-press", "Leg press", "Presse à cuisses", Quads, Machine, 8, 12, 10m, [Glutes, Hamstrings], "presse", "presse cuisses", "presse jambes", "press leg", "presse 45"),
        E("leg-extension", "Leg extension", "Leg extension", Quads, Machine, 10, 15, 5m, [], "leg extensions", "extension jambes", "extension quadriceps", "quad extension"),
        E("bulgarian-split-squat", "Bulgarian split squat", "Fente bulgare", Quads, Dumbbell, 8, 12, 2m, [Glutes], "split squat", "bulgarian", "fentes bulgares", "squat bulgare"),
        E("lunge", "Lunge", "Fente", Quads, Dumbbell, 10, 15, 2m, [Glutes], "lunges", "walking lunge", "fentes", "fentes marchees"),
        E("goblet-squat", "Goblet squat", "Goblet squat", Quads, Kettlebell, 8, 12, 4m, [Glutes], "squat goblet", "kettlebell squat"),
        E("narrow-leg-press", "Narrow leg press", "Presse à cuisses pieds serrés", Quads, Machine, 8, 12, 10m, [Glutes], "close stance leg press", "presse pieds serres"),
        E("smith-lunge", "Smith machine lunge", "Fente Smith machine", Quads, Barbell, 8, 12, 2.5m, [Glutes, Hamstrings], "smith lunge", "smith reverse lunge", "fente guidee", "fentes smith"),
        E("smith-split-squat", "Smith machine split squat", "Split squat Smith machine", Quads, Barbell, 8, 12, 2.5m, [Glutes, Hamstrings], "smith split squat", "fente statique smith"),
        E("cable-goblet-squat", "Cable goblet squat", "Goblet squat poulie", Quads, Cable, 10, 15, 2.5m, [Glutes], "cable squat", "squat poulie"),

        // Hamstrings and glutes
        E("romanian-deadlift", "Romanian deadlift", "Soulevé de terre roumain", Hamstrings, Barbell, 6, 10, 5m, [Glutes, Back], "rdl", "sdt roumain", "stiff leg deadlift", "souleve jambes tendues", "romanian"),
        E("lying-leg-curl", "Lying leg curl", "Leg curl allongé", Hamstrings, Machine, 8, 12, 5m, [], "leg curl", "hamstring curl", "ischios allonge", "leg curls"),
        E("seated-leg-curl", "Seated leg curl", "Leg curl assis", Hamstrings, Machine, 8, 12, 5m, [], "leg curl assis", "ischios assis"),
        E("hip-thrust", "Hip thrust", "Hip thrust", Glutes, Barbell, 8, 12, 5m, [Hamstrings], "hip thrusts", "barbell hip thrust", "glute bridge", "pont fessier", "releve de bassin"),
        E("cable-kickback", "Cable kickback", "Kickback poulie", Glutes, Cable, 12, 15, 2.5m, [], "glute kickback", "kick back", "kickback fessier"),
        E("hip-abduction", "Hip abduction", "Abducteurs", Glutes, Machine, 12, 20, 5m, [], "abductor", "abduction", "abductor machine", "machine abducteurs"),
        E("hip-adduction", "Hip adduction", "Adducteurs", Quads, Machine, 12, 20, 5m, [], "adductor", "adduction", "adductor machine", "machine adducteurs"),
        E("kettlebell-swing", "Kettlebell swing", "Kettlebell swing", Glutes, Kettlebell, 12, 20, 4m, [Hamstrings, Back], "kb swing", "swing"),
        E("standing-leg-curl", "Standing leg curl", "Leg curl debout", Hamstrings, Machine, 10, 15, 2.5m, [], "single leg curl", "ischios debout"),
        E("glute-ham-raise", "Glute ham raise", "Glute ham raise", Hamstrings, Bodyweight, 6, 12, 2.5m, [Glutes], "ghr", "ghd raise", "releve ischios fessiers"),
        E("smith-romanian-deadlift", "Smith machine Romanian deadlift", "Soulevé roumain Smith machine", Hamstrings, Barbell, 8, 12, 2.5m, [Glutes, Back], "smith rdl", "smith romanian deadlift", "souleve de terre smith"),
        E("reverse-hyper", "Reverse hyper", "Reverse hyper", Glutes, Machine, 10, 15, 5m, [Hamstrings, Back], "reverse hyperextension", "reverse hyper machine", "hyperextension inversee"),
        E("smith-hip-thrust", "Smith machine hip thrust", "Hip thrust Smith machine", Glutes, Barbell, 8, 12, 5m, [Hamstrings], "smith hip thrust", "hip thrust guide"),
        E("cable-pull-through", "Cable pull-through", "Pull-through poulie", Glutes, Cable, 12, 15, 2.5m, [Hamstrings], "pull through", "tirage entre les jambes"),
        E("cable-hip-abduction", "Cable hip abduction", "Abduction poulie", Glutes, Cable, 12, 20, 1.25m, [], "standing cable abduction", "abducteurs poulie"),
        E("cable-hip-adduction", "Cable hip adduction", "Adduction poulie", Quads, Cable, 12, 20, 1.25m, [], "standing cable adduction", "adducteurs poulie"),

        // Calves
        E("standing-calf-raise", "Standing calf raise", "Mollets debout", Calves, Machine, 10, 15, 5m, [], "calf raise", "calves", "mollets", "extension mollets", "calf raises"),
        E("seated-calf-raise", "Seated calf raise", "Mollets assis", Calves, Machine, 12, 20, 5m, [], "calf assis", "seated calves"),
        E("leg-press-calf-raise", "Leg press calf raise", "Mollets à la presse", Calves, Machine, 10, 20, 10m, [], "calf press", "mollets presse"),
        E("smith-calf-raise", "Smith machine calf raise", "Mollets Smith machine", Calves, Barbell, 10, 15, 5m, [], "smith calf raise", "mollets smith"),

        // Abs
        E("cable-crunch", "Cable crunch", "Crunch poulie", Abs, Cable, 10, 15, 2.5m, [], "crunch cable", "crunch a la poulie", "abs cable"),
        E("crunch", "Crunch", "Crunch", Abs, Bodyweight, 15, 25, 2.5m, [], "crunches", "abdos", "sit up", "situps"),
        E("hanging-leg-raise", "Hanging leg raise", "Relevé de jambes", Abs, Bodyweight, 8, 15, 2.5m, [], "leg raise", "leg raises", "releves de jambes", "knee raise", "chaise romaine"),
        E("ab-wheel", "Ab wheel", "Roue abdominale", Abs, Bodyweight, 8, 15, 2.5m, [], "ab roller", "roue abdo", "rollout"),
        E("machine-crunch", "Machine crunch", "Crunch machine", Abs, Machine, 10, 15, 5m, [], "ab crunch machine", "abdos machine"),
        E("cable-woodchop", "Cable woodchop", "Woodchop poulie", Abs, Cable, 10, 15, 2.5m, [Shoulders], "woodchop", "wood chop", "rotation poulie", "bucheron"),
        E("pallof-press", "Pallof press", "Pallof press", Abs, Cable, 10, 15, 2.5m, [], "anti rotation press", "pallof", "gainage anti rotation")
    ];

    private static Exercise E(
        string slug, string en, string fr, Muscle muscle, Equipment equipment,
        int repMin, int repMax, decimal step, Muscle[] secondary, params string[] aliases) => new()
    {
        Id = IdFor(slug),
        Slug = slug,
        NameEn = en,
        NameFr = fr,
        Muscle = muscle,
        SecondaryMuscles = secondary,
        Equipment = equipment,
        RepMin = repMin,
        RepMax = repMax,
        StepKg = step,
        Aliases = aliases
    };

    /// <summary>Same id on every database, so catalogue rows can be upserted.</summary>
    public static Guid IdFor(string slug) => new(MD5.HashData(Encoding.UTF8.GetBytes("palier:" + slug)));
}
