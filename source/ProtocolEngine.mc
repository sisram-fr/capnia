import Toybox.Application;
import Toybox.Lang;

// ---------------------------------------------------------------- Protocoles
const PROTO_CO2 = 0;
const PROTO_O2 = 1;
const PROTO_MAX = 2;
const PROTO_FRC = 3;
const PROTO_RUN1 = 4;
const PROTO_RUN2 = 5;
const PROTO_RUN3 = 6;
const PROTO_CUSTOM = 7;   // séance construite par l'utilisateur (vélo, machine...)

// ---------------------------------------------------------------- Segments
const KIND_VENT = 0;    // -> STATE_VENTILATION
const KIND_HOLD = 1;    // -> STATE_RETENTION_EASY / STRUGGLE
const KIND_RECOV = 2;   // -> STATE_RECOVERY_BREATH

const END_TIME = 0;     // target en secondes
const END_STEPS = 1;    // target en pas
const END_DIST = 2;     // target en mètres
const END_OPEN = 3;     // fin manuelle (START)

const F_STATIC = 1;     // apnée statique : sparkline + ΔFC
const F_FRC = 2;        // apnée FRC dynamique : disjoncteur FC (aux = seuil)
const F_HR_ALERT = 4;   // alerte FC haute (aux = seuil), sans arrêt
const F_CAD_FLOOR = 8;  // tuteur de cadence (params[P_CAD_MIN])
const F_CUE44 = 16;     // métronome ventilatoire 4:4
const F_PRE_APNEA = 32; // segment distance terminé N foulées avant la fin (aux = N)
const F_PACE = 64;      // afficher l'allure
const F_HR_STOP = 128;  // disjoncteur FC pendant l'apnée (aux = seuil), sans sémantique FRC

const MAX_SEG = 40;
const RECOV_SEC = 15;   // respirations d'accroche : 15 s minimum

// ---------------------------------------------------------------- Libellés segments
const LBL_PREP = 0;
const LBL_REST = 1;
const LBL_CO2 = 2;
const LBL_O2 = 3;
const LBL_MAX = 4;
const LBL_HOOK = 5;
const LBL_WALK = 6;
const LBL_FRC = 7;
const LBL_EF = 8;
const LBL_WARM = 9;
const LBL_EFFORT = 10;
const LBL_NASAL = 11;
const LBL_COOL = 12;
const LBL_EASYRUN = 13;
const LBL_WALKDEEP = 14;
const LBL_BREATHING = 15;
const LBL_HOLD = 16;

// ---------------------------------------------------------------- Paramètres
const P_CO2_HOLD = 0;
const P_CO2_REST = 1;
const P_CO2_STEP = 2;
const P_CO2_ROUNDS = 3;
const P_O2_REST = 4;
const P_O2_HOLD = 5;
const P_O2_STEP = 6;
const P_O2_ROUNDS = 7;
const P_MAX_PREP = 8;
const P_FRC_WALK = 9;
const P_FRC_HOLD = 10;
const P_FRC_REPS = 11;
const P_HR_CAP = 12;
const P_RUN2_REPS = 13;
const P_RUN3_REPS = 14;
const P_EF_HR = 15;
const P_CAD_MIN = 16;
const P_STEP_SRC = 17;
const P_SOUND = 18;
const P_CU_SPORT = 19;
const P_CU_WARM = 20;
const P_CU_REPS = 21;
const P_CU_BREATH = 22;
const P_CU_HOLD = 23;
const P_CU_COOL = 24;
const P_COUNT = 25;

// Sport de la séance personnalisée (P_CU_SPORT)
const CU_STATIC = 0;
const CU_BIKE = 1;
const CU_MACHINE = 2;
const CU_ROWER = 3;
const CU_RUN = 4;
const CU_WALK = 5;

const U_TIME = 0;
const U_NUM = 1;
const U_STEPS = 2;
const U_BPM = 3;
const U_SPM = 4;
const U_BOOL = 5;
const U_SRC = 6;
const U_SPORT = 7;
const U_HOLD = 8;      // durée, 0 = MAX (fin manuelle)
const U_OPT_TIME = 9;  // durée, 0 = désactivé

const STORAGE_KEY = "params";

//! Construit la séquence de segments d'un protocole dans des tableaux parallèles
//! pré-alloués (aucun objet par segment).
class ProtocolEngine {

    var proto as Number = PROTO_CO2;
    var segCount as Number = 0;
    var blockTotal as Number = 0;

    var segKind as Array<Number>;
    var segEnd as Array<Number>;
    var segTarget as Array<Number>;
    var segLabel as Array<Number>;
    var segFlags as Array<Number>;
    var segAux as Array<Number>;
    var segBlock as Array<Number>;   // n° du bloc d'apnée (1-based) concerné

    var params as Array<Number>;

    // Définition des paramètres : défaut, min, max, pas, unité, nom
    // Apnées et repos jusqu'à 10 min (le plafond de 5 min bloquait les apnéistes confirmés).
    const P_DEF = [75, 120, 15, 7, 120, 60, 15, 5, 120, 40, 25, 8, 165, 6, 10, 140, 165, 0, 1,
                   CU_BIKE, 300, 6, 60, 30, 300];
    const P_MIN = [30, 30, 5, 3, 30, 30, 5, 3, 30, 10, 10, 1, 120, 6, 4, 110, 150, 0, 0,
                   0, 0, 1, 30, 0, 0];
    const P_MAX = [600, 600, 60, 12, 600, 600, 60, 10, 600, 100, 60, 12, 200, 8, 12, 170, 185, 1, 1,
                   CU_WALK, 1800, 12, 600, 600, 1800];
    const P_STP = [15, 15, 5, 1, 15, 15, 5, 1, 30, 5, 5, 1, 5, 1, 1, 5, 5, 1, 1,
                   1, 60, 1, 15, 5, 60];
    const P_UNIT = [U_TIME, U_TIME, U_TIME, U_NUM, U_TIME, U_TIME, U_TIME, U_NUM, U_TIME,
                    U_STEPS, U_STEPS, U_NUM, U_BPM, U_NUM, U_NUM, U_BPM, U_SPM, U_SRC, U_BOOL,
                    U_SPORT, U_OPT_TIME, U_NUM, U_TIME, U_HOLD, U_OPT_TIME];
    // Textes localisés (chargés par loadTexts() au démarrage)
    var P_NAME as Array<String> = [] as Array<String>;
    var PROTO_NAME as Array<String> = [] as Array<String>;
    var PROTO_DESC as Array<String> = [] as Array<String>;
    var LABELS as Array<String> = [] as Array<String>;

    //! Paramètres affichés dans le menu de configuration de chaque protocole.
    const PROTO_PARAMS = [
        [P_CO2_HOLD, P_CO2_REST, P_CO2_STEP, P_CO2_ROUNDS, P_SOUND],
        [P_O2_REST, P_O2_HOLD, P_O2_STEP, P_O2_ROUNDS, P_SOUND],
        [P_MAX_PREP, P_SOUND],
        [P_FRC_WALK, P_FRC_HOLD, P_FRC_REPS, P_HR_CAP, P_STEP_SRC, P_SOUND],
        [P_EF_HR, P_CAD_MIN, P_SOUND],
        [P_RUN2_REPS, P_HR_CAP, P_STEP_SRC, P_SOUND],
        [P_RUN3_REPS, P_HR_CAP, P_STEP_SRC, P_SOUND],
        [P_CU_SPORT, P_CU_WARM, P_CU_REPS, P_CU_BREATH, P_CU_HOLD, P_CU_COOL, P_HR_CAP, P_SOUND]
    ];


    function initialize() {
        segKind = new Array<Number>[MAX_SEG];
        segEnd = new Array<Number>[MAX_SEG];
        segTarget = new Array<Number>[MAX_SEG];
        segLabel = new Array<Number>[MAX_SEG];
        segFlags = new Array<Number>[MAX_SEG];
        segAux = new Array<Number>[MAX_SEG];
        segBlock = new Array<Number>[MAX_SEG];
        params = new Array<Number>[P_COUNT];
        for (var i = 0; i < P_COUNT; i++) { params[i] = P_DEF[i]; }
    }

    function loadTexts() as Void {
        P_NAME = loadParamTexts();
        PROTO_NAME = loadProtoNameTexts();
        PROTO_DESC = loadProtoDescTexts();
        LABELS = loadLabelTexts();
    }

    // ---------------------------------------------------------------- Persistance
    function loadParams() as Void {
        var saved = Application.Storage.getValue(STORAGE_KEY);
        // Taille <= P_COUNT acceptée : une version plus ancienne a moins de paramètres,
        // les nouveaux gardent leur défaut sans perdre les réglages existants.
        if (saved instanceof Array && saved.size() <= P_COUNT) {
            for (var i = 0; i < saved.size(); i++) {
                var v = saved[i];
                if (v instanceof Number && v >= P_MIN[i] && v <= P_MAX[i]) { params[i] = v; }
            }
        }
    }

    function saveParams() as Void {
        Application.Storage.setValue(STORAGE_KEY, params as Array<Application.Storage.ValueType>);
    }

    //! Incrément cyclique (min -> max -> min) : édition à un bouton depuis la montre.
    function cycleParam(p as Number) as Void {
        var v = params[p] + P_STP[p];
        if (v > P_MAX[p]) { v = P_MIN[p]; }
        params[p] = v;
        saveParams();
    }

    //! Fixe une valeur (éditeur ±) : bornée et alignée sur le pas.
    function setParam(p as Number, v as Number) as Void {
        if (v < P_MIN[p]) { v = P_MIN[p]; }
        if (v > P_MAX[p]) { v = P_MAX[p]; }
        params[p] = v;
        saveParams();
    }

    //! Nombre de valeurs possibles d'un paramètre (min, min + pas, ..., max).
    function valueCount(p as Number) as Number {
        return (P_MAX[p] - P_MIN[p]) / P_STP[p] + 1;
    }

    //! true : paramètre à 2 valeurs, basculé directement depuis le menu.
    function isToggle(p as Number) as Boolean {
        return valueCount(p) <= 2;
    }

    function paramText(p as Number) as String {
        return valueText(p, params[p]);
    }

    function valueText(p as Number, v as Number) as String {
        var u = P_UNIT[p];
        if (u == U_TIME) { return fmtTime(v); }
        if (u == U_HOLD) { return v == 0 ? "MAX" : fmtTime(v); }
        if (u == U_OPT_TIME) { return v == 0 ? tx(T_OFF) : fmtTime(v); }
        if (u == U_SPORT) { return tx(T_SP_STATIC + v); }
        if (u == U_STEPS) { return v.toString() + " " + tx(T_UNIT_STEPS); }
        if (u == U_BPM) { return v.toString() + " bpm"; }
        if (u == U_SPM) { return v.toString() + " " + tx(T_UNIT_SPM); }
        if (u == U_BOOL) { return v == 1 ? tx(T_YES) : tx(T_NO); }
        if (u == U_SRC) { return v == 0 ? tx(T_ACCEL) : tx(T_CADENCE); }
        return v.toString();
    }

    // ---------------------------------------------------------------- Construction
    private function add(kind as Number, endType as Number, target as Number, label as Number,
                         flags as Number, aux as Number) as Void {
        if (segCount >= MAX_SEG) { return; }
        segKind[segCount] = kind;
        segEnd[segCount] = endType;
        segTarget[segCount] = target;
        segLabel[segCount] = label;
        segFlags[segCount] = flags;
        segAux[segCount] = aux;
        if (kind == KIND_HOLD) { blockTotal += 1; }
        // un segment non-apnée est rattaché au prochain bloc (affichage "3/7")
        segBlock[segCount] = kind == KIND_HOLD ? blockTotal : blockTotal + 1;
        segCount += 1;
    }

    function build(p as Number) as Void {
        proto = p;
        segCount = 0;
        blockTotal = 0;
        var hrCap = params[P_HR_CAP];

        if (p == PROTO_CO2) {
            // Rétention constante, récupération dégressive.
            var n = params[P_CO2_ROUNDS];
            for (var i = 0; i < n; i++) {
                var rest = params[P_CO2_REST] - params[P_CO2_STEP] * i;
                if (rest < RECOV_SEC + 5) { rest = RECOV_SEC + 5; }
                addRest(i, rest, F_STATIC);
                add(KIND_HOLD, END_TIME, params[P_CO2_HOLD], LBL_CO2, F_STATIC, 0);
                add(KIND_RECOV, END_TIME, RECOV_SEC, LBL_HOOK, F_STATIC, 0);
            }
        } else if (p == PROTO_O2) {
            // Récupération constante, rétention progressive.
            var n = params[P_O2_ROUNDS];
            for (var i = 0; i < n; i++) {
                addRest(i, params[P_O2_REST], F_STATIC);
                add(KIND_HOLD, END_TIME, params[P_O2_HOLD] + params[P_O2_STEP] * i, LBL_O2, F_STATIC, 0);
                add(KIND_RECOV, END_TIME, RECOV_SEC, LBL_HOOK, F_STATIC, 0);
            }
        } else if (p == PROTO_MAX) {
            add(KIND_VENT, END_TIME, params[P_MAX_PREP], LBL_PREP, F_STATIC, 0);
            add(KIND_HOLD, END_OPEN, 0, LBL_MAX, F_STATIC, 0);
            add(KIND_RECOV, END_TIME, RECOV_SEC, LBL_HOOK, F_STATIC, 0);
        } else if (p == PROTO_FRC) {
            var n = params[P_FRC_REPS];
            for (var i = 0; i < n; i++) {
                add(KIND_VENT, END_STEPS, params[P_FRC_WALK], LBL_WALK, 0, 0);
                add(KIND_HOLD, END_STEPS, params[P_FRC_HOLD], LBL_FRC, F_FRC, hrCap);
                add(KIND_RECOV, END_TIME, RECOV_SEC, LBL_HOOK, 0, 0);
            }
        } else if (p == PROTO_RUN1) {
            add(KIND_VENT, END_TIME, 40 * 60, LBL_EF, F_HR_ALERT | F_CAD_FLOOR, params[P_EF_HR]);
        } else if (p == PROTO_RUN2) {
            add(KIND_VENT, END_TIME, 15 * 60, LBL_WARM, 0, 0);
            var n = params[P_RUN2_REPS];
            for (var i = 0; i < n; i++) {
                // 200 m à 5:15/km, métronome 4:4, bascule en apnée expiratoire
                // quand il reste ~15 foulées (estimation par longueur de foulée).
                add(KIND_VENT, END_DIST, 200, LBL_EFFORT, F_CUE44 | F_PRE_APNEA | F_PACE, 15);
                add(KIND_HOLD, END_STEPS, 15, LBL_FRC, F_FRC | F_PACE, hrCap);
                add(KIND_RECOV, END_TIME, RECOV_SEC, LBL_HOOK, F_PACE, 0);
                add(KIND_VENT, END_DIST, 200, LBL_NASAL, F_PACE, 0);
            }
            add(KIND_VENT, END_TIME, 10 * 60, LBL_COOL, 0, 0);
        } else if (p == PROTO_RUN3) {
            add(KIND_VENT, END_TIME, 20 * 60, LBL_EASYRUN, 0, 0);
            var n = params[P_RUN3_REPS];
            for (var i = 0; i < n; i++) {
                add(KIND_HOLD, END_STEPS, 25, LBL_FRC, F_FRC, hrCap);
                // 45 s de marche lente = 15 s d'accroche + 30 s de respirations profondes
                add(KIND_RECOV, END_TIME, RECOV_SEC, LBL_HOOK, 0, 0);
                if (i < n - 1) { add(KIND_VENT, END_TIME, 45 - RECOV_SEC, LBL_WALKDEEP, 0, 0); }
            }
        } else if (p == PROTO_CUSTOM) {
            buildCustom(hrCap);
        }
    }

    //! Séance personnalisée : [échauffement] + N x (respiration, apnée, accroche) + [retour au calme].
    //! Statique : sparkline + ΔFC, comme les tables. Dynamique (vélo, machine...) : disjoncteur FC.
    private function buildCustom(hrCap as Number) as Void {
        var stat = params[P_CU_SPORT] == CU_STATIC;
        var flags = stat ? F_STATIC : 0;
        var holdFlags = stat ? F_STATIC : F_HR_STOP;
        var holdAux = stat ? 0 : hrCap;
        if (params[P_CU_WARM] > 0) { add(KIND_VENT, END_TIME, params[P_CU_WARM], LBL_WARM, flags, 0); }
        var n = params[P_CU_REPS];
        var hold = params[P_CU_HOLD];
        for (var i = 0; i < n; i++) {
            var breath = params[P_CU_BREATH];
            if (i == 0) {
                add(KIND_VENT, END_TIME, breath, stat ? LBL_PREP : LBL_BREATHING, flags, 0);
            } else {
                // l'accroche de 15 s fait partie du temps de respiration
                add(KIND_VENT, END_TIME, breath - RECOV_SEC, stat ? LBL_REST : LBL_BREATHING, flags, 0);
            }
            if (hold > 0) {
                add(KIND_HOLD, END_TIME, hold, LBL_HOLD, holdFlags, holdAux);
            } else {
                add(KIND_HOLD, END_OPEN, 0, LBL_HOLD, holdFlags, holdAux);
            }
            add(KIND_RECOV, END_TIME, RECOV_SEC, LBL_HOOK, flags, 0);
        }
        if (params[P_CU_COOL] > 0) { add(KIND_VENT, END_TIME, params[P_CU_COOL], LBL_COOL, flags, 0); }
    }

    //! SpO2 / VFC / respiration : apnée statique uniquement (le mouvement fausse la mesure optique).
    function physio() as Boolean {
        return proto == PROTO_CO2 || proto == PROTO_O2 || proto == PROTO_MAX
            || (proto == PROTO_CUSTOM && params[P_CU_SPORT] == CU_STATIC);
    }

    //! Le 1er repos est une préparation complète ; les suivants incluent déjà
    //! les 15 s d'accroche (segment RECOVERY), d'où la soustraction.
    private function addRest(i as Number, rest as Number, flags as Number) as Void {
        if (i == 0) {
            add(KIND_VENT, END_TIME, rest, LBL_PREP, flags, 0);
        } else {
            add(KIND_VENT, END_TIME, rest - RECOV_SEC, LBL_REST, flags, 0);
        }
    }

    function isRunning() as Boolean {
        return proto == PROTO_RUN1 || proto == PROTO_RUN2 || proto == PROTO_RUN3;
    }

    function usesSteps() as Boolean {
        return proto == PROTO_FRC || proto == PROTO_RUN2 || proto == PROTO_RUN3;
    }
}
