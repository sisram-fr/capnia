import Toybox.Application;
import Toybox.Lang;
import Toybox.Test;

// =========================================================================
// Tests unitaires : formatage, construction des protocoles, paramètres,
// métriques du modèle, podomètre.
// =========================================================================

// ------------------------------------------------------------------ fmtTime
(:test)
function testFmtTime(logger as Test.Logger) as Boolean {
    T.eq(fmtTime(0), "0:00", "0 s");
    T.eq(fmtTime(59), "0:59", "59 s");
    T.eq(fmtTime(75), "1:15", "75 s");
    T.eq(fmtTime(600), "10:00", "600 s");
    T.eq(fmtTime(3600), "1:00:00", "3600 s");
    T.eq(fmtTime(3725), "1:02:05", "3725 s");
    T.eq(fmtTime(-5), "0:00", "négatif borné à 0");
    return true;
}

// ------------------------------------------------------------------ Protocoles
(:test)
function testCo2TableSequence(logger as Test.Logger) as Boolean {
    var e = new ProtocolEngine();
    e.build(PROTO_CO2);  // défauts : apnée 1:15, repos 2:00 -15 s, 7 séries
    T.eq(e.segCount, 21, "7 x (repos, apnée, accroche)");
    T.eq(e.blockTotal, 7, "7 blocs");
    // 1er repos = préparation complète
    T.eq(e.segKind[0], KIND_VENT, "seg0 ventilation");
    T.eq(e.segTarget[0], 120, "prépa 2:00");
    T.eq(e.segLabel[0], LBL_PREP, "libellé prépa");
    T.eq(e.segKind[1], KIND_HOLD, "seg1 apnée");
    T.eq(e.segEnd[1], END_TIME, "apnée chronométrée");
    T.eq(e.segTarget[1], 75, "apnée constante 1:15");
    T.eq(e.segKind[2], KIND_RECOV, "seg2 accroche");
    T.eq(e.segTarget[2], RECOV_SEC, "accroche 15 s");
    // repos suivants : dégressifs, 15 s d'accroche déjà décomptées
    var expected = [90, 75, 60, 45, 30, 15];
    for (var i = 1; i < 7; i++) {
        T.eq(e.segTarget[i * 3], expected[i - 1], "repos " + (i + 1).toString());
        T.eq(e.segTarget[i * 3 + 1], 75, "apnée " + (i + 1).toString());
    }
    T.eq(e.segBlock[0], 1, "prépa rattachée au bloc 1");
    T.eq(e.segBlock[3], 2, "repos 2 rattaché au bloc 2");
    T.eq(e.segBlock[4], 2, "apnée 2 = bloc 2");
    return true;
}

(:test)
function testCo2RestFloor(logger as Test.Logger) as Boolean {
    var e = new ProtocolEngine();
    e.params[P_CO2_STEP] = 30;
    e.build(PROTO_CO2);
    // repos théoriques : 120, 90, 60, 30, 0, -30, -60 -> plancher 20 s (dont 15 s d'accroche)
    T.eq(e.segTarget[3 * 3], 30 - RECOV_SEC, "repos 4 = 30 s - 15");
    T.eq(e.segTarget[4 * 3], 5, "repos 5 au plancher (20 - 15)");
    T.eq(e.segTarget[6 * 3], 5, "repos 7 au plancher");
    return true;
}

(:test)
function testO2TableSequence(logger as Test.Logger) as Boolean {
    var e = new ProtocolEngine();
    e.build(PROTO_O2);  // repos 2:00, apnée 1:00 +15 s, 5 séries
    T.eq(e.segCount, 15, "5 x 3 segments");
    var holds = [60, 75, 90, 105, 120];
    for (var i = 0; i < 5; i++) {
        T.eq(e.segTarget[i * 3 + 1], holds[i], "apnée progressive " + (i + 1).toString());
        T.eq(e.segTarget[i * 3], i == 0 ? 120 : 120 - RECOV_SEC, "repos constant " + (i + 1).toString());
    }
    return true;
}

(:test)
function testMaxHoldSequence(logger as Test.Logger) as Boolean {
    var e = new ProtocolEngine();
    e.build(PROTO_MAX);
    T.eq(e.segCount, 3, "prépa + apnée + accroche");
    T.eq(e.segEnd[1], END_OPEN, "apnée libre (fin par START)");
    T.eq(e.segFlags[1] & F_STATIC, F_STATIC, "apnée statique");
    return true;
}

(:test)
function testFrcSequence(logger as Test.Logger) as Boolean {
    var e = new ProtocolEngine();
    e.build(PROTO_FRC);  // 8 x (40 pas marche, 25 pas apnée, accroche)
    T.eq(e.segCount, 24, "8 x 3 segments");
    T.eq(e.segEnd[0], END_STEPS, "marche en pas");
    T.eq(e.segTarget[0], 40, "40 pas de marche");
    T.eq(e.segEnd[1], END_STEPS, "apnée en pas");
    T.eq(e.segTarget[1], 25, "25 pas d'apnée");
    T.eq(e.segFlags[1] & F_FRC, F_FRC, "disjoncteur actif");
    T.eq(e.segAux[1], 165, "seuil disjoncteur par défaut");
    return true;
}

(:test)
function testRunningSequences(logger as Test.Logger) as Boolean {
    var e = new ProtocolEngine();
    e.build(PROTO_RUN1);
    T.eq(e.segCount, 1, "S1 : un seul segment");
    T.eq(e.segTarget[0], 40 * 60, "S1 : 40 min");
    T.eq(e.segAux[0], 140, "S1 : FC max EF");
    T.eq(e.segFlags[0] & F_CAD_FLOOR, F_CAD_FLOOR, "S1 : tuteur de cadence");

    e.build(PROTO_RUN2);  // 6 séries
    T.eq(e.segCount, 1 + 6 * 4 + 1, "S2 : échauffement + 6 x 4 + retour au calme");
    T.eq(e.segTarget[0], 15 * 60, "S2 : échauffement 15 min");
    T.eq(e.segEnd[1], END_DIST, "S2 : effort à la distance");
    T.eq(e.segTarget[1], 200, "S2 : 200 m");
    T.eq(e.segFlags[1] & (F_CUE44 | F_PRE_APNEA), F_CUE44 | F_PRE_APNEA, "S2 : métronome + pré-apnée");
    T.eq(e.segAux[1], 15, "S2 : apnée sur 15 foulées");
    T.eq(e.segKind[2], KIND_HOLD, "S2 : apnée expiratoire");
    T.eq(e.segTarget[2], 15, "S2 : 15 pas");
    T.eq(e.segLabel[4], LBL_NASAL, "S2 : trot nasal");
    T.eq(e.segTarget[e.segCount - 1], 10 * 60, "S2 : retour au calme 10 min");

    e.build(PROTO_RUN3);  // 10 répétitions
    T.eq(e.segCount, 1 + 10 * 3 - 1, "S3 : footing + 10 x (apnée, accroche, marche) sans marche finale");
    T.eq(e.segTarget[0], 20 * 60, "S3 : footing 20 min");
    T.eq(e.segTarget[1], 25, "S3 : 25 pas d'apnée");
    T.eq(e.segTarget[3], 45 - RECOV_SEC, "S3 : 45 s de marche dont 15 s d'accroche");
    T.eq(e.segKind[e.segCount - 1], KIND_RECOV, "S3 : se termine par une accroche");
    return true;
}

(:test)
function testSegmentCapacityAtMaxParams(logger as Test.Logger) as Boolean {
    var e = new ProtocolEngine();
    e.params[P_CO2_ROUNDS] = 12;
    e.params[P_FRC_REPS] = 12;
    e.params[P_RUN2_REPS] = 8;
    e.params[P_RUN3_REPS] = 12;
    var protos = [PROTO_CO2, PROTO_FRC, PROTO_RUN2, PROTO_RUN3];
    var expected = [36, 36, 34, 36];
    for (var i = 0; i < protos.size(); i++) {
        e.build(protos[i]);
        T.eq(e.segCount, expected[i], "protocole " + protos[i].toString() + " complet");
        Test.assertMessage(e.segCount <= MAX_SEG, "dans la limite MAX_SEG");
        Test.assertMessage(e.blockTotal <= MAX_BLOCKS, "dans la limite MAX_BLOCKS");
    }
    return true;
}

// ------------------------------------------------------------------ Paramètres
(:test)
function testCycleParamWraps(logger as Test.Logger) as Boolean {
    var e = new ProtocolEngine();
    e.params[P_CO2_ROUNDS] = 11;
    e.cycleParam(P_CO2_ROUNDS);
    T.eq(e.params[P_CO2_ROUNDS], 12, "incrément");
    e.cycleParam(P_CO2_ROUNDS);
    T.eq(e.params[P_CO2_ROUNDS], 3, "retour au minimum après le maximum");
    e.params[P_SOUND] = 1;
    e.cycleParam(P_SOUND);
    T.eq(e.params[P_SOUND], 0, "booléen basculé");
    Application.Storage.deleteValue(STORAGE_KEY);
    return true;
}

(:test)
function testLoadParamsRejectsInvalid(logger as Test.Logger) as Boolean {
    var defaults = new ProtocolEngine();
    var stored = new Array<Application.Storage.ValueType>[P_COUNT];
    for (var i = 0; i < P_COUNT; i++) { stored[i] = defaults.params[i]; }
    stored[P_CO2_HOLD] = 90;        // valide
    stored[P_CO2_ROUNDS] = 99;      // hors bornes
    stored[P_HR_CAP] = "165";       // mauvais type
    Application.Storage.setValue(STORAGE_KEY, stored);
    var e = new ProtocolEngine();
    e.loadParams();
    T.eq(e.params[P_CO2_HOLD], 90, "valeur valide reprise");
    T.eq(e.params[P_CO2_ROUNDS], 7, "hors bornes ignorée");
    T.eq(e.params[P_HR_CAP], 165, "mauvais type ignoré");

    Application.Storage.setValue(STORAGE_KEY, [1, 2, 3] as Array<Application.Storage.ValueType>);
    var e2 = new ProtocolEngine();
    e2.loadParams();
    T.eq(e2.params[P_CO2_HOLD], 75, "tableau de mauvaise taille ignoré");
    Application.Storage.deleteValue(STORAGE_KEY);
    return true;
}

// ------------------------------------------------------------------ Modèle
(:test)
function testStruggleMetrics(logger as Test.Logger) as Boolean {
    T.near(CapniaModel.struggleRatio(100000, 60000), 40.0, 0.01, "ratio lutte 40 %");
    T.near(CapniaModel.struggleRatio(100000, 100000), 0.0, 0.01, "sans contraction : 0 %");
    T.near(CapniaModel.struggleRatio(0, 0), 0.0, 0.01, "durée nulle protégée");
    T.near(CapniaModel.contrPerMin(5, 30000), 10.0, 0.01, "5 contractions en 30 s = 10/min");
    T.near(CapniaModel.contrPerMin(3, 0), 0.0, 0.01, "lutte nulle protégée");
    return true;
}

(:test)
function testContractionIntervals(logger as Test.Logger) as Boolean {
    var m = new CapniaModel();
    m.beginHold(70);
    var times = [10000, 18000, 24000, 28000, 30000];
    for (var i = 0; i < times.size(); i++) { m.addContraction(times[i]); }
    m.recordBlock(40000, 10000, 0, false);
    T.eq(m.blkCount, 1, "un bloc");
    T.eq(m.blkContr[0], 5, "5 contractions");
    T.eq(m.blkFirstInt[0], 6000, "moyenne des 3 premiers intervalles (8+6+4)/3");
    T.eq(m.blkLastInt[0], 4000, "moyenne des 3 derniers intervalles (6+4+2)/3");

    m.beginHold(70);
    m.addContraction(12000);
    m.recordBlock(20000, 12000, 0, false);
    T.eq(m.blkFirstInt[1], 0, "une seule contraction : pas d'intervalle");
    return true;
}

(:test)
function testBradycardiaTracking(logger as Test.Logger) as Boolean {
    var m = new CapniaModel();
    m.beginHold(70);
    m.trackHoldHr(65);
    m.trackHoldHr(58);
    m.trackHoldHr(62);
    m.trackHoldHr(0);    // perte de signal ignorée
    T.eq(m.hrMin, 58, "FC min");
    T.eq(m.bradyDrop(), 12, "chute = FC_start - FC_min");
    m.hr = 61;
    T.eq(m.bradyDelta(), 9, "ΔFC temps réel = FC_start - FC_courante");

    m.beginHold(0);      // pas de FC au départ : la 1re mesure devient FC_start
    m.trackHoldHr(72);
    m.trackHoldHr(66);
    T.eq(m.hrStart, 72, "FC_start différée");
    T.eq(m.bradyDrop(), 6, "chute calculée depuis la 1re mesure");
    return true;
}

(:test)
function testRingBuffers(logger as Test.Logger) as Boolean {
    var m = new CapniaModel();
    for (var i = 1; i <= 65; i++) { m.pushHr(i); }
    T.eq(m.hrCount, HR_BUF, "buffer FC plein à 60");
    T.eq(m.hrAt(0), 6, "plus ancien échantillon conservé");
    T.eq(m.hrAt(HR_BUF - 1), 65, "plus récent échantillon");

    T.eq(m.cadAvg(), 0, "cadence vide = 0");
    for (var i = 0; i < 12; i++) { m.pushCad(i < 2 ? 0 : 170); }
    T.eq(m.cadAvg(), 170, "moyenne glissante sur les 10 dernières");
    return true;
}

(:test)
function testContractionOverflow(logger as Test.Logger) as Boolean {
    var m = new CapniaModel();
    m.beginHold(70);
    for (var i = 0; i < MAX_CONTR + 10; i++) { m.addContraction(i * 1000); }
    T.eq(m.contractions, MAX_CONTR + 10, "compteur non borné");
    m.recordBlock(100000, 1000, 0, false);   // ne doit pas déborder du tableau
    T.eq(m.blkCount, 1, "bloc enregistré");
    return true;
}

// ------------------------------------------------------------------ Podomètre
(:test)
function testStepCounterCadence170(logger as Test.Logger) as Boolean {
    var m = new CapniaModel();
    var sc = new StepCounter(m);
    sc.reset();
    T.feedSteps(sc, 170, 20);   // 56,7 pas attendus
    Test.assertMessage(m.stepTotal >= 54 && m.stepTotal <= 59,
        "170 ppm sur 20 s ≈ 57 pas (obtenu " + m.stepTotal.toString() + ")");
    return true;
}

(:test)
function testStepCounterRefractory(logger as Test.Logger) as Boolean {
    var m = new CapniaModel();
    var sc = new StepCounter(m);
    sc.reset();
    T.feedSteps(sc, 500, 10);   // physiquement impossible : bridé par la période réfractaire
    Test.assertMessage(m.stepTotal <= 10 * 25 / 7 + 1,
        "max 214 ppm (obtenu " + m.stepTotal.toString() + ")");
    return true;
}

(:test)
function testStepCounterIgnoresStillness(logger as Test.Logger) as Boolean {
    var m = new CapniaModel();
    var sc = new StepCounter(m);
    sc.reset();
    for (var s = 0; s < 250; s++) { sc.processSample(10, -20, 1000 + (s % 3) * 20); }  // bruit 40 mg
    T.eq(m.stepTotal, 0, "immobile : aucun pas");
    return true;
}

(:test)
function testStepCounterCadenceFallback(logger as Test.Logger) as Boolean {
    var m = new CapniaModel();
    var sc = new StepCounter(m);
    sc.reset();   // accelOk = false -> repli cadence actif
    for (var i = 0; i < 10; i++) { sc.onCadence(180, 1000); }
    T.eq(m.stepTotal, 30, "180 ppm pendant 10 s = 30 pas");
    sc.onCadence(170, 500);   // 1,42 pas : reliquat conservé
    sc.onCadence(170, 500);
    T.eq(m.stepTotal, 32, "reliquat fractionnaire cumulé");
    return true;
}

// ------------------------------------------------------------------ VFC / historique
(:test)
function testRrFilterAndRmssd(logger as Test.Logger) as Boolean {
    loadTexts();
    var m = new CapniaModel();
    m.rrMode = RR_PREP;
    for (var i = 0; i < 21; i++) { m.addRr(i % 2 == 0 ? 1000 : 1040); }
    T.eq(m.prepN, 20, "20 différences successives");
    T.eq(m.rmssdPrep(), 40, "RMSSD = 40 ms");

    m.addRr(250);                  // hors plage
    m.addRr(1600);                 // saut > 25 % : artefact
    T.eq(m.prepN, 20, "artefacts ignorés");
    m.addRr(1000);
    T.eq(m.prepN, 21, "reprise après artefact isolé");

    // 3 rejets d'affilée : resynchronisation sur le nouveau rythme
    m.addRr(700); m.addRr(700); m.addRr(700);
    T.eq(m.rrLast, 700, "resynchronisé");
    m.addRr(720);
    T.eq(m.prepN, 22, "différences reprises au nouveau rythme");

    m.rrMode = RR_OFF;
    m.addRr(740);
    T.eq(m.prepN, 22, "rien hors fenêtre");

    var few = new CapniaModel();
    few.rrMode = RR_PREP;
    for (var i = 0; i < 10; i++) { few.addRr(1000 + (i % 2) * 30); }
    T.eq(few.rmssdPrep(), 0, "trop peu de battements : pas de RMSSD");
    return true;
}

(:test)
function testHistoryRecordAndBaseline(logger as Test.Logger) as Boolean {
    var h = new FakeHistory();
    T.eq(h.record(PROTO_MAX, 180, 50), false, "1re séance : pas de PB");
    T.eq(h.record(PROTO_MAX, 170, 60), false, "moins bien : pas de PB");
    T.eq(h.record(PROTO_MAX, 195, 0), true, "nouveau record");
    T.eq(h.best[PROTO_MAX], 195, "record mémorisé");
    T.eq(h.count[PROTO_MAX], 3, "3 séances");
    T.eq(h.rmssdAvg(), 55, "RMSSD 0 ignoré dans la ligne de base");
    for (var i = 0; i < 10; i++) { h.record(PROTO_CO2, 30, 70); }
    T.eq(h.hrv.size(), HRV_HIST, "ligne de base limitée à 7 séances");
    T.eq(h.rmssdAvg(), 70, "ligne de base glissante");
    T.eq(h.saves, 13, "persisté à chaque séance");
    return true;
}

// ------------------------------------------------------------------ Évolutions 1.2
(:test)
function testHoldAndRestUpTo10Min(logger as Test.Logger) as Boolean {
    var e = new ProtocolEngine();
    e.setParam(P_CO2_HOLD, 450);
    T.eq(e.params[P_CO2_HOLD], 450, "apnée CO2 > 5 min acceptée");
    e.setParam(P_O2_HOLD, 9999);
    T.eq(e.params[P_O2_HOLD], 600, "borné à 10 min");
    e.setParam(P_CO2_REST, 0);
    T.eq(e.params[P_CO2_REST], 30, "borné au minimum");
    T.eq(e.paramText(P_CO2_HOLD), "7:30", "affichage");
    Application.Storage.deleteValue(STORAGE_KEY);
    return true;
}

//! Éditeur ± : liste de valeurs complète, Oui/Non restent des bascules.
(:test)
function testPickerValues(logger as Test.Logger) as Boolean {
    var e = new ProtocolEngine();
    e.loadTexts();
    T.eq(e.valueCount(P_CO2_REST), (600 - 30) / 15 + 1, "repos : 30 s à 10 min par 15 s");
    T.eq(e.isToggle(P_SOUND), true, "sons : bascule");
    T.eq(e.isToggle(P_STEP_SRC), true, "source pas : bascule");
    T.eq(e.isToggle(P_CU_SPORT), false, "sport : éditeur");
    T.eq(e.valueText(P_CU_HOLD, 0), "MAX", "apnée 0 = MAX");
    T.eq(e.valueText(P_CU_HOLD, 45), "0:45", "apnée chronométrée");
    return true;
}

(:test)
function testCustomSequence(logger as Test.Logger) as Boolean {
    var e = new ProtocolEngine();
    e.params[P_CU_SPORT] = CU_BIKE;
    e.params[P_CU_WARM] = 300;
    e.params[P_CU_REPS] = 3;
    e.params[P_CU_BREATH] = 60;
    e.params[P_CU_HOLD] = 30;
    e.params[P_CU_COOL] = 0;
    e.build(PROTO_CUSTOM);
    T.eq(e.segCount, 1 + 3 * 3, "échauffement + 3 x (respiration, apnée, accroche), sans retour au calme");
    T.eq(e.blockTotal, 3, "3 apnées");
    T.eq(e.segLabel[0], LBL_WARM, "échauffement");
    T.eq(e.segTarget[0], 300, "5 min");
    T.eq(e.segTarget[1], 60, "1re respiration complète");
    T.eq(e.segLabel[1], LBL_BREATHING, "libellé dynamique");
    T.eq(e.segTarget[4], 60 - RECOV_SEC, "respirations suivantes : accroche décomptée");
    T.eq(e.segKind[2], KIND_HOLD, "apnée");
    T.eq(e.segTarget[2], 30, "apnée 30 s");
    T.eq(e.segFlags[2] & F_HR_STOP, F_HR_STOP, "disjoncteur FC en dynamique");
    T.eq(e.segAux[2], e.params[P_HR_CAP], "seuil du disjoncteur");
    T.eq(e.physio(), false, "pas de SpO2 en vélo");

    e.params[P_CU_SPORT] = CU_STATIC;
    e.params[P_CU_HOLD] = 0;
    e.params[P_CU_WARM] = 0;
    e.params[P_CU_COOL] = 120;
    e.build(PROTO_CUSTOM);
    T.eq(e.segCount, 3 * 3 + 1, "sans échauffement, avec retour au calme");
    T.eq(e.segLabel[0], LBL_PREP, "statique : préparation");
    T.eq(e.segEnd[1], END_OPEN, "apnée 0 = MAX (fin par START)");
    T.eq(e.segFlags[1], F_STATIC, "statique : sparkline + ΔFC");
    T.eq(e.physio(), true, "SpO2 en statique");

    e.params[P_CU_REPS] = 12;
    e.params[P_CU_WARM] = 1800;
    e.build(PROTO_CUSTOM);
    T.eq(e.segCount, 38, "capacité maximale");
    Test.assertMessage(e.segCount <= MAX_SEG, "dans la limite MAX_SEG");
    return true;
}

//! Réglages d'une version antérieure (moins de paramètres) conservés.
(:test)
function testLoadLegacyParams(logger as Test.Logger) as Boolean {
    var stored = new Array<Application.Storage.ValueType>[19];
    var d = new ProtocolEngine();
    for (var i = 0; i < 19; i++) { stored[i] = d.params[i]; }
    stored[P_CO2_HOLD] = 120;
    Application.Storage.setValue(STORAGE_KEY, stored);
    var e = new ProtocolEngine();
    e.loadParams();
    T.eq(e.params[P_CO2_HOLD], 120, "ancien réglage conservé");
    T.eq(e.params[P_CU_REPS], 6, "nouveau paramètre au défaut");
    Application.Storage.deleteValue(STORAGE_KEY);
    return true;
}

(:test)
function testLoadLegacyHistory(logger as Test.Logger) as Boolean {
    Application.Storage.setValue(HIST_KEY, [1, 2, 3, 4, 5, 6, 7, 10, 20, 30, 40, 50, 60, 70]
        as Array<Application.Storage.ValueType>);
    var h = new History();
    h.load();
    T.eq(h.count[2], 3, "compteur repris (7 protocoles)");
    T.eq(h.best[2], 30, "record repris");
    T.eq(h.count[PROTO_CUSTOM], 0, "nouveau protocole vide");
    Application.Storage.deleteValue(HIST_KEY);
    Application.Storage.deleteValue(HRV_KEY);
    return true;
}
