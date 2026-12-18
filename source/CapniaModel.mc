import Toybox.Lang;
import Toybox.Math;

const HR_BUF = 60;       // sparkline : 60 s à 1 Hz
const CAD_BUF = 10;      // cadence moyenne glissante 10 s
const MAX_CONTR = 64;    // horodatages de contractions par bloc
const MAX_BLOCKS = 16;   // blocs d'apnée par séance
const SUMMARY_LINES = 6;
const SPO2_TAIL_MS = 30000; // SpO2 suivi 30 s après l'apnée (retard du capteur poignet)

// Fenêtre d'analyse des intervalles R-R (VFC)
const RR_OFF = 0;
const RR_PREP = 1;           // ventilation avant la 1re apnée
const RR_HOLD = 2;           // apnée en cours
const RR_MIN_DIFFS = 20;     // différences successives minimales pour un RMSSD valide
const RR_MAX_JUMP = 25;      // % d'écart max avec le dernier intervalle accepté (artefact)

//! Modèle de données de séance.
//! Règle : tous les conteneurs sont alloués dans initialize(). L'état interne
//! n'utilise que des primitives (Number / Float / Boolean). Les chaînes affichées
//! sont pré-formatées par l'automate uniquement quand la valeur change (≤ 1 Hz),
//! jamais dans onUpdate().
class CapniaModel {

    // --- Capteurs live -------------------------------------------------------
    var hr as Number = 0;              // 0 = pas de signal
    var cadence as Number = 0;         // ppm
    var speed as Float = 0.0;          // m/s
    var distance as Float = 0.0;       // m depuis le début de la séance
    var stepTotal as Number = 0;       // pas cumulés (StepCounter)
    var spo2 as Number = 0;            // % ; 0 = pas de mesure
    var respRate as Number = 0;        // respirations/min ; 0 = pas de mesure

    // --- VFC (intervalles R-R) et respiration --------------------------------
    var rrMode as Number = RR_OFF;
    var rrLast as Number = 0;          // dernier intervalle accepté (ms)
    var rrRejects as Number = 0;       // rejets consécutifs (resynchronisation à 3)
    var prepSq as Float = 0.0;         // somme des carrés des différences successives
    var prepN as Number = 0;
    var holdSq as Float = 0.0;
    var holdN as Number = 0;
    var respSum as Number = 0;         // fréquence respiratoire pendant la préparation
    var respN as Number = 0;
    var rmssdBase as Number = 0;       // moyenne des 7 dernières séances (History)
    var newRecord as Boolean = false;  // record battu à la sauvegarde

    // --- Historique FC (ring buffer) -----------------------------------------
    var hrRing as Array<Number>;
    var hrHead as Number = 0;
    var hrCount as Number = 0;

    // --- Cadence (ring buffer) -----------------------------------------------
    var cadRing as Array<Number>;
    var cadHead as Number = 0;
    var cadCount as Number = 0;

    // --- Bloc d'apnée courant ------------------------------------------------
    var hrStart as Number = 0;         // FC au début exact de la rétention
    var hrMin as Number = 0;           // FC minimale pendant la rétention
    var contractions as Number = 0;
    var easyMs as Number = -1;         // -1 = pas encore de 1ère contraction
    var contrTimes as Array<Number>;   // ms depuis le début de la rétention
    var segSteps as Number = 0;        // pas depuis le début du segment
    var segDist as Number = 0;         // m depuis le début du segment
    var lastAborted as Boolean = false;
    var spo2Min as Number = 0;         // SpO2 min de la fenêtre apnée + 30 s (0 = aucune mesure)
    var breathIn as Boolean = true;    // cue 4:4 : inspiration / expiration

    // --- Résultats par bloc --------------------------------------------------
    var blkCount as Number = 0;
    var blkTotalMs as Array<Number>;
    var blkEasyMs as Array<Number>;
    var blkContr as Array<Number>;
    var blkDrop as Array<Number>;
    var blkSteps as Array<Number>;
    var blkAborted as Array<Number>;
    var blkFirstInt as Array<Number>;  // intervalle moyen des 3 premières contractions (ms)
    var blkLastInt as Array<Number>;   // intervalle moyen des 3 dernières (ms)
    var blkSpo2 as Array<Number>;      // SpO2 min apnée + 30 s (0 = aucune mesure)
    var blkRmssd as Array<Number>;     // RMSSD pendant l'apnée (ms, 0 = insuffisant)

    // --- Cache d'affichage (lu tel quel par CapniaView) ----------------------
    var strTimer as String = "0:00";
    var strLabel as String = "";
    var strLabelName as String = "";   // libellé seul (écrans à sous-écran)
    var strBlock as String = "";       // "3/7" (affiché dans le sous-écran)
    var strSub as String = "";
    var strLeft as String = "";        // FC seule (icône cœur dessinée par la vue)
    var strRight as String = "";
    var strSpo2 as String = "";        // "97%" / "--%" (icône poumons dessinée par la vue) (vide hors statique)
    var rightIsDelta as Boolean = false;  // dessiner le glyphe Δ devant strRight
    var leftAlert as Boolean = false;     // FC au-dessus d'un seuil
    var summaryTitle as String = "";
    var summaryPage as String = "";    // "1/3" (sous-écran)
    var summaryLines as Array<String>;

    function initialize() {
        hrRing = new Array<Number>[HR_BUF];
        cadRing = new Array<Number>[CAD_BUF];
        contrTimes = new Array<Number>[MAX_CONTR];
        blkTotalMs = new Array<Number>[MAX_BLOCKS];
        blkEasyMs = new Array<Number>[MAX_BLOCKS];
        blkContr = new Array<Number>[MAX_BLOCKS];
        blkDrop = new Array<Number>[MAX_BLOCKS];
        blkSteps = new Array<Number>[MAX_BLOCKS];
        blkAborted = new Array<Number>[MAX_BLOCKS];
        blkFirstInt = new Array<Number>[MAX_BLOCKS];
        blkLastInt = new Array<Number>[MAX_BLOCKS];
        blkSpo2 = new Array<Number>[MAX_BLOCKS];
        blkRmssd = new Array<Number>[MAX_BLOCKS];
        summaryLines = new Array<String>[SUMMARY_LINES];
        for (var i = 0; i < SUMMARY_LINES; i++) { summaryLines[i] = ""; }
        resetSession();
    }

    function resetSession() as Void {
        for (var i = 0; i < HR_BUF; i++) { hrRing[i] = 0; }
        for (var i = 0; i < CAD_BUF; i++) { cadRing[i] = 0; }
        for (var i = 0; i < MAX_CONTR; i++) { contrTimes[i] = 0; }
        for (var i = 0; i < MAX_BLOCKS; i++) {
            blkTotalMs[i] = 0; blkEasyMs[i] = 0; blkContr[i] = 0; blkDrop[i] = 0;
            blkSteps[i] = 0; blkAborted[i] = 0; blkFirstInt[i] = 0; blkLastInt[i] = 0;
            blkSpo2[i] = 0; blkRmssd[i] = 0;
        }
        hrHead = 0; hrCount = 0; cadHead = 0; cadCount = 0;
        blkCount = 0; stepTotal = 0; distance = 0.0; speed = 0.0;
        hr = 0; cadence = 0; segSteps = 0; segDist = 0; spo2 = 0; respRate = 0;
        rrMode = RR_OFF; rrLast = 0; rrRejects = 0;
        prepSq = 0.0; prepN = 0; respSum = 0; respN = 0;
        newRecord = false;
        lastAborted = false;
        beginHold(0);
    }

    // ---------------------------------------------------------------- FC / cadence
    function pushHr(v as Number) as Void {
        hrRing[hrHead] = v;
        hrHead = (hrHead + 1) % HR_BUF;
        if (hrCount < HR_BUF) { hrCount += 1; }
    }

    //! i = 0 : plus ancien échantillon, i = hrCount-1 : plus récent.
    function hrAt(i as Number) as Number {
        return hrRing[(hrHead - hrCount + i + HR_BUF) % HR_BUF];
    }

    function pushCad(v as Number) as Void {
        cadRing[cadHead] = v;
        cadHead = (cadHead + 1) % CAD_BUF;
        if (cadCount < CAD_BUF) { cadCount += 1; }
    }

    function cadAvg() as Number {
        if (cadCount == 0) { return 0; }
        var s = 0;
        for (var i = 0; i < cadCount; i++) { s += cadRing[i]; }
        return s / cadCount;
    }

    // ---------------------------------------------------------------- Bloc d'apnée
    function beginHold(startHr as Number) as Void {
        hrStart = startHr;
        hrMin = startHr;
        contractions = 0;
        easyMs = -1;
        spo2Min = 0;
        holdSq = 0.0;
        holdN = 0;
    }

    // ---------------------------------------------------------------- VFC
    //! Un intervalle R-R (ms). Filtre : plage physiologique 300-2000 ms (30-200 bpm),
    //! écart <= 25 % avec le dernier intervalle accepté ; 3 rejets d'affilée = resynchronisation.
    function addRr(ms as Number) as Void {
        if (ms < 300 || ms > 2000) { return; }
        if (rrLast > 0) {
            var d = ms - rrLast;
            if (d < 0) { d = -d; }
            if (d * 100 > rrLast * RR_MAX_JUMP) {
                rrRejects += 1;
                if (rrRejects >= 3) { rrLast = ms; rrRejects = 0; }
                return;
            }
            var sq = (d * d).toFloat();
            if (rrMode == RR_PREP) { prepSq += sq; prepN += 1; }
            else if (rrMode == RR_HOLD) { holdSq += sq; holdN += 1; }
        }
        rrLast = ms;
        rrRejects = 0;
    }

    static function rmssd(sq as Float, n as Number) as Number {
        if (n < RR_MIN_DIFFS) { return 0; }
        return Math.sqrt(sq / n).toNumber();
    }

    function rmssdPrep() as Number { return rmssd(prepSq, prepN); }

    //! Moyenne des RMSSD d'apnée valides (0 = aucun).
    function rmssdHoldAvg() as Number {
        var s = 0; var n = 0;
        for (var b = 0; b < blkCount; b++) {
            if (blkRmssd[b] > 0) { s += blkRmssd[b]; n += 1; }
        }
        return n > 0 ? s / n : 0;
    }

    function trackResp(v as Number) as Void {
        if (v > 0 && rrMode == RR_PREP) { respSum += v; respN += 1; }
    }

    function respPrep() as Number {
        return respN > 0 ? (respSum + respN / 2) / respN : 0;
    }

    function hasPhysio() as Boolean {
        return rmssdPrep() > 0 || rmssdHoldAvg() > 0 || respPrep() > 0 || sessionSpo2Min() > 0;
    }

    //! Pages du récap : synthèse, [physio], un bloc par page.
    function pageCount() as Number {
        if (blkCount == 0) { return 1; }
        return blkCount + 1 + (hasPhysio() ? 1 : 0);
    }

    //! SpO2 pendant l'apnée (bloc en cours) ou dans les 30 s qui suivent (dernier bloc clos).
    function trackSpo2(v as Number, inHold as Boolean) as Void {
        if (v <= 0) { return; }
        if (inHold) {
            if (spo2Min == 0 || v < spo2Min) { spo2Min = v; }
        } else if (blkCount > 0) {
            var b = blkCount - 1;
            if (blkSpo2[b] == 0 || v < blkSpo2[b]) { blkSpo2[b] = v; }
        }
    }

    //! Minimum de séance (0 = aucune mesure).
    function sessionSpo2Min() as Number {
        var lo = 0;
        for (var b = 0; b < blkCount; b++) {
            if (blkSpo2[b] > 0 && (lo == 0 || blkSpo2[b] < lo)) { lo = blkSpo2[b]; }
        }
        return lo;
    }

    function trackHoldHr(v as Number) as Void {
        if (v <= 0) { return; }
        if (hrStart == 0) { hrStart = v; hrMin = v; }
        if (v < hrMin) { hrMin = v; }
    }

    function addContraction(tMs as Number) as Void {
        if (contractions < MAX_CONTR) { contrTimes[contractions] = tMs; }
        contractions += 1;
    }

    function bradyDrop() as Number {
        return (hrStart > 0 && hrMin > 0) ? hrStart - hrMin : 0;
    }

    //! ΔFC temps réel = FC_start - FC_current
    function bradyDelta() as Number {
        return (hrStart > 0 && hr > 0) ? hrStart - hr : 0;
    }

    function recordBlock(totalMs as Number, easy as Number, steps as Number, aborted as Boolean) as Void {
        if (blkCount >= MAX_BLOCKS) { return; }
        var b = blkCount;
        blkTotalMs[b] = totalMs;
        blkEasyMs[b] = easy;
        blkContr[b] = contractions;
        blkDrop[b] = bradyDrop();
        blkSteps[b] = steps;
        blkAborted[b] = aborted ? 1 : 0;
        blkSpo2[b] = spo2Min;
        blkRmssd[b] = rmssd(holdSq, holdN);

        // Raccourcissement des intervalles inter-spasmes : moyenne des 3 premiers
        // intervalles vs moyenne des 3 derniers.
        var n = contractions < MAX_CONTR ? contractions : MAX_CONTR;
        var k = n - 1; // nombre d'intervalles
        if (k >= 1) {
            var m = k < 3 ? k : 3;
            blkFirstInt[b] = (contrTimes[m] - contrTimes[0]) / m;
            blkLastInt[b] = (contrTimes[n - 1] - contrTimes[n - 1 - m]) / m;
        } else {
            blkFirstInt[b] = 0;
            blkLastInt[b] = 0;
        }
        blkCount += 1;
    }

    // ---------------------------------------------------------------- Métriques Module B
    static function struggleRatio(totalMs as Number, easy as Number) as Float {
        if (totalMs <= 0) { return 0.0; }
        return (totalMs - easy).toFloat() * 100.0 / totalMs.toFloat();
    }

    static function contrPerMin(count as Number, struggleMs as Number) as Float {
        if (struggleMs <= 0) { return 0.0; }
        return count.toFloat() * 60000.0 / struggleMs.toFloat();
    }

    // ---------------------------------------------------------------- Récapitulatif
    //! page 0 = synthèse de séance, page k = bloc k. Appelé hors onUpdate.
    function buildSummary(page as Number) as Void {
        for (var i = 0; i < SUMMARY_LINES; i++) { summaryLines[i] = ""; }
        var pages = pageCount();
        summaryPage = blkCount > 0 ? (page + 1).toString() + "/" + pages.toString() : "";
        if (blkCount == 0) {
            summaryTitle = tx(T_PH_SUMMARY);
            summaryLines[1] = tx(T_NO_BLOCK);
            summaryLines[3] = tx(T_START_MENU);
            return;
        }
        if (page == 0) {
            var best = 0; var contr = 0; var drop = 0; var steps = 0;
            var ratioSum = 0.0; var ratioN = 0;
            for (var b = 0; b < blkCount; b++) {
                if (blkTotalMs[b] > best) { best = blkTotalMs[b]; }
                contr += blkContr[b];
                if (blkDrop[b] > drop) { drop = blkDrop[b]; }
                steps += blkSteps[b];
                if (blkContr[b] > 0) {
                    ratioSum += struggleRatio(blkTotalMs[b], blkEasyMs[b]);
                    ratioN += 1;
                }
            }
            summaryTitle = tx(T_PH_SUMMARY) + " 1/" + pages.toString();
            summaryLines[0] = tx(T_BLOCKS) + "  " + blkCount.toString();
            summaryLines[1] = tx(T_MAX) + "  " + fmtTime(best / 1000) + (newRecord ? "  PB!" : "");
            summaryLines[2] = tx(T_CONTRACTIONS) + "  " + contr.toString();
            summaryLines[3] = tx(T_BRADY_MAX) + "  -" + drop.toString();
            summaryLines[4] = ratioN > 0 ? tx(T_STRUGGLE_AVG) + "  " + (ratioSum / ratioN).format("%.0f") + "%" : tx(T_STRUGGLE) + "  --";
            summaryLines[5] = steps > 0 ? tx(T_APNEA_STEPS) + "  " + steps.toString() : "";
            return;
        }
        var physio = hasPhysio();
        if (physio && page == 1) {
            buildPhysio();
            return;
        }
        var i = page - (physio ? 2 : 1);
        var total = blkTotalMs[i];
        var easy = blkEasyMs[i];
        var c = blkContr[i];
        summaryTitle = tx(T_BLOCK) + " " + (i + 1).toString() + (blkAborted[i] == 1 ? " " + tx(T_HR_STOP) : "");
        summaryLines[0] = tx(T_TOTAL) + "  " + fmtTime(total / 1000);
        summaryLines[1] = tx(T_EASY) + "  " + fmtTime(easy / 1000);
        summaryLines[2] = c > 0
            ? tx(T_STRUGGLE) + "  " + struggleRatio(total, easy).format("%.0f") + "%  " + c.toString() + "c"
            : tx(T_STRUGGLE) + "  --";
        summaryLines[3] = c > 0 ? contrPerMin(c, total - easy).format("%.1f") + " c/min" : "";
        // SpO2 prioritaire sur les intervalles inter-spasmes (place limitée sur écran rond)
        if (blkSpo2[i] > 0) {
            summaryLines[4] = tx(T_SPO2_MIN) + "  " + blkSpo2[i].toString() + "%";
        } else {
            summaryLines[4] = c > 1
                ? "Int " + (blkFirstInt[i] / 1000.0).format("%.1f") + "s>" + (blkLastInt[i] / 1000.0).format("%.1f") + "s"
                : "";
        }
        summaryLines[5] = blkSteps[i] > 0
            ? tx(T_STEPS) + " " + blkSteps[i].toString() + "  " + tx(T_HR) + " -" + blkDrop[i].toString()
            : tx(T_BRADY) + "  -" + blkDrop[i].toString() + " bpm";
    }
    //! Page physiologie : lignes remplies dans l'ordre, sans trou.
    private function buildPhysio() as Void {
        summaryTitle = tx(T_PHYSIO);
        var k = 0;
        var rp = rmssdPrep();
        if (rp > 0) {
            summaryLines[k] = tx(T_HRV_PREP) + "  " + rp.toString() + " ms"; k += 1;
            if (rmssdBase > 0) {
                summaryLines[k] = tx(T_HRV_BASE) + "  " + rmssdBase.toString() + " ms"; k += 1;
            }
        }
        var rh = rmssdHoldAvg();
        if (rh > 0) { summaryLines[k] = tx(T_HRV_HOLD) + "  " + rh.toString() + " ms"; k += 1; }
        var rr = respPrep();
        if (rr > 0) { summaryLines[k] = tx(T_RESP_PREP) + "  " + rr.toString() + "/min"; k += 1; }
        var lo = sessionSpo2Min();
        if (lo > 0) { summaryLines[k] = tx(T_SPO2_MIN) + "  " + lo.toString() + "%"; }
    }
}

//! m:ss ou h:mm:ss. Alloue une String : à n'appeler que lorsque la seconde change.
function fmtTime(sec as Number) as String {
    if (sec < 0) { sec = 0; }
    var m = sec / 60;
    var s = sec % 60;
    if (m >= 60) {
        return (m / 60).format("%d") + ":" + (m % 60).format("%02d") + ":" + s.format("%02d");
    }
    return m.format("%d") + ":" + s.format("%02d");
}
