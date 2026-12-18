import Toybox.Lang;
import Toybox.Test;

// =========================================================================
// Tests de bout en bout de l'automate : séances complètes déroulées sur une
// horloge simulée, avec vérification des états, de la séquence haptique,
// des phases et laps FIT et des métriques.
// =========================================================================

//! Table CO2 réduite (2 séries, repos 1:00 -15 s, apnée 0:30) jouée du début au récap.
(:test)
function testE2eCo2TableFullSession(logger as Test.Logger) as Boolean {
    var r = new Rig();
    r.engine.params[P_CO2_ROUNDS] = 3;
    r.engine.params[P_CO2_HOLD] = 30;
    r.engine.params[P_CO2_REST] = 60;
    r.engine.params[P_CO2_ROUNDS] = 2;
    r.sensors.hr = 72;
    var m = r.machine;

    m.startProtocol(PROTO_CO2);
    T.eq(m.state, STATE_VENTILATION, "départ en ventilation");
    T.eq(r.session.started, true, "session FIT démarrée");
    T.eq(r.session.proto, PROTO_CO2, "protocole transmis à la session");

    r.advance(59750);
    T.eq(m.state, STATE_VENTILATION, "toujours en préparation à 59,75 s");
    r.advance(250);
    T.eq(m.state, STATE_RETENTION_EASY, "apnée à 60 s pile");
    T.eq(r.model.hrStart, 72, "FC_start capturée");

    r.advance(30000);
    T.eq(m.state, STATE_RECOVERY_BREATH, "accroche après 30 s d'apnée");
    T.eq(r.session.lapContr.size(), 1, "un lap FIT par apnée");

    r.advance(15000);
    T.eq(m.state, STATE_VENTILATION, "repos 2 après 15 s d'accroche");
    r.advance(30000);                     // 45 s - 15 s d'accroche
    T.eq(m.state, STATE_RETENTION_EASY, "apnée 2 après 30 s de repos");
    r.advance(30000);
    T.eq(m.state, STATE_RECOVERY_BREATH, "accroche finale");
    r.advance(15000);
    T.eq(m.state, STATE_SUMMARY, "récapitulatif en fin de table");

    T.eq(r.session.finished && r.session.saved, true, "FIT sauvegardé");
    T.eq(r.model.blkCount, 2, "2 blocs enregistrés");
    T.eq(r.model.blkTotalMs[0], 30000, "durée exacte du bloc 1");
    T.eq(r.model.summaryPage, "1/3", "récap : synthèse + 2 pages bloc");

    // Phases FIT : V, E, R, V, E, R
    var phases = [PHASE_VENT, PHASE_EASY, PHASE_RECOVERY, PHASE_VENT, PHASE_EASY, PHASE_RECOVERY];
    T.eq(r.session.phases.size(), phases.size(), "nombre de changements de phase");
    for (var i = 0; i < phases.size(); i++) {
        T.eq(r.session.phases[i], phases[i], "phase FIT " + i.toString());
    }

    // Haptique : 5 bips avant chaque apnée (x2), 3 bips en fin d'apnée (x2), préavis
    // T-30/T-20/T-10 (prépa 60 s) et T-20/T-10 (repos 30 s), T-0 aux 2 apnées,
    // reprise aux 2 accroches, vibration continue à T+15 s (x2), départ.
    var h = r.haptics;
    T.eq(h.count("countdown"), 16, "T-5..T-1 avant apnée, T-3..T-1 en fin d'apnée");
    T.eq(h.count("warn30"), 1, "préavis T-30 seulement si le repos dure plus de 30 s");
    T.eq(h.count("warn20"), 2, "préavis T-20");
    T.eq(h.count("warn10"), 2, "préavis T-10");
    T.eq(h.count("phaseEnd"), 2, "vibration longue au début de chaque apnée");
    T.eq(h.count("resume"), 2, "vibration longue en fin d'apnée");
    T.eq(h.count("safety"), 2, "vibration continue à T+15 s d'accroche");
    T.eq(h.count("validate"), 1, "signal de départ");
    return true;
}

//! Avant l'apnée : préavis à T-30 / T-20 / T-10 puis bips de T-5 à T-1, à la seconde près.
(:test)
function testE2eCountdownTiming(logger as Test.Logger) as Boolean {
    var r = new Rig();
    r.machine.startProtocol(PROTO_CO2);   // prépa 120 s
    r.advance(89750);
    T.eq(r.haptics.count("warn30"), 0, "rien avant T-30");
    r.advance(250);                       // 90 s = T-30
    T.eq(r.haptics.count("warn30"), 1, "T-30");
    r.advance(10000);
    T.eq(r.haptics.count("warn20"), 1, "T-20");
    r.advance(10000);
    T.eq(r.haptics.count("warn10"), 1, "T-10");
    r.advance(4750);
    T.eq(r.haptics.count("countdown"), 0, "rien avant T-5");
    r.advance(250);                       // 115 s = T-5
    T.eq(r.haptics.count("countdown"), 1, "T-5");
    r.advance(3000);
    T.eq(r.haptics.count("countdown"), 4, "T-2");
    r.advance(1000);
    T.eq(r.haptics.count("countdown"), 5, "T-1");
    T.eq(r.haptics.count("warn30") + r.haptics.count("warn20") + r.haptics.count("warn10"), 3,
         "un seul préavis par palier");
    r.advance(750);
    T.eq(r.machine.state, STATE_VENTILATION, "pas encore T-0");
    r.advance(250);
    T.eq(r.machine.state, STATE_RETENTION_EASY, "T-0");
    return true;
}

//! Module B : LAP pendant l'apnée -> lutte, contractions, métriques et lap FIT.
(:test)
function testE2eContractionAnalysis(logger as Test.Logger) as Boolean {
    var r = new Rig();
    var m = r.machine;
    r.sensors.hr = 70;
    m.startProtocol(PROTO_MAX);
    m.onLap();                            // LAP en ventilation : lance l'apnée
    T.eq(m.state, STATE_RETENTION_EASY, "LAP passe la préparation");
    T.eq(r.model.hrStart, 70, "FC_start");
    r.haptics.clear();                    // ignore le signal de départ de séance

    r.sensors.hr = 62;
    r.advance(40000);
    m.onLap();                            // 1re contraction à 40 s
    T.eq(m.state, STATE_RETENTION_STRUGGLE, "bascule en lutte");
    T.eq(r.model.easyMs, 40000, "T_facile figé");
    T.eq(r.haptics.count("validate"), 1, "vibration de validation");

    r.sensors.hr = 60;
    r.advance(10000);
    m.onLap();
    r.advance(5000);
    m.onLap();
    T.eq(r.model.contractions, 3, "contractions comptées");
    T.eq(r.haptics.count("tick"), 2, "confirmation brève des contractions suivantes");
    r.advance(5000);

    var again = m.onStartKey();           // START = fin d'apnée
    T.eq(again, false, "START en apnée n'ouvre pas la pause");
    T.eq(m.state, STATE_RECOVERY_BREATH, "accroche");
    T.eq(r.model.blkTotalMs[0], 60000, "T_total");
    T.eq(r.model.blkEasyMs[0], 40000, "T_facile");
    T.eq(r.model.blkDrop[0], 10, "bradycardie 70 -> 60");
    T.eq(r.session.lapContr[0], 3, "lap FIT : contractions");
    T.eq(r.session.lapDrop[0], 10, "lap FIT : chute FC");
    T.near(r.session.lapRatio[0], 33.33, 0.05, "lap FIT : ratio de lutte");
    T.eq(r.session.lapSteps[0], 0, "lap FIT : pas d'apnée dynamique");
    return true;
}

//! LAP ne saute jamais l'accroche de sécurité.
(:test)
function testE2eRecoveryCannotBeSkipped(logger as Test.Logger) as Boolean {
    var r = new Rig();
    var m = r.machine;
    m.startProtocol(PROTO_MAX);
    m.onLap();
    r.advance(5000);
    m.onStartKey();
    T.eq(m.state, STATE_RECOVERY_BREATH, "accroche");
    m.onLap();
    m.onLap();
    T.eq(m.state, STATE_RECOVERY_BREATH, "LAP ignoré en accroche");
    r.advance(14750);
    T.eq(m.state, STATE_RECOVERY_BREATH, "accroche >= 15 s");
    r.advance(250);
    T.eq(m.state, STATE_SUMMARY, "fin après 15 s");
    return true;
}

//! Un LAP réflexe sur le dernier segment (footing S1) ne termine pas la séance.
(:test)
function testE2eLapNeverEndsLastSegment(logger as Test.Logger) as Boolean {
    var r = new Rig();
    var m = r.machine;
    m.startProtocol(PROTO_RUN1);
    r.advance(60000);
    m.onLap();
    m.onLap();
    T.eq(m.state, STATE_VENTILATION, "toujours en footing");
    T.eq(m.isActive(), true, "séance active");
    return true;
}

//! Module C : apnée FRC terminée au nombre de pas, steps reportés dans le lap.
(:test)
function testE2eFrcWalkingApnea(logger as Test.Logger) as Boolean {
    var r = new Rig();
    var m = r.machine;
    r.sensors.hr = 95;
    m.startProtocol(PROTO_FRC);
    T.eq(m.state, STATE_VENTILATION, "marche");
    r.addSteps(39);
    r.advance(250);
    T.eq(m.state, STATE_VENTILATION, "39/40 pas : marche");
    r.addSteps(1);
    r.advance(250);
    T.eq(m.state, STATE_RETENTION_EASY, "40 pas : apnée FRC");
    T.eq(r.haptics.count("expire"), 1, "double vibration d'expiration");

    r.addSteps(24);
    r.advance(250);
    T.eq(m.state, STATE_RETENTION_EASY, "24/25 pas : apnée");
    r.addSteps(1);
    r.advance(250);
    T.eq(m.state, STATE_RECOVERY_BREATH, "25 pas : reprise");
    T.eq(r.haptics.count("resume"), 1, "vibration longue de reprise");
    T.eq(r.session.lapSteps[0], 25, "lap FIT : pas en apnée");
    T.eq(r.model.blkAborted[0], 0, "bloc non interrompu");
    return true;
}

//! Disjoncteur : FC > seuil en apnée FRC -> fin immédiate + vibration continue.
(:test)
function testE2eHeartRateCircuitBreaker(logger as Test.Logger) as Boolean {
    var r = new Rig();
    var m = r.machine;
    r.sensors.hr = 120;
    m.startProtocol(PROTO_FRC);
    r.addSteps(40);
    r.advance(250);
    T.eq(m.state, STATE_RETENTION_EASY, "apnée FRC");

    r.sensors.hr = 165;                   // au seuil : pas de déclenchement
    r.addSteps(5);
    r.advance(1000);
    T.eq(m.state, STATE_RETENTION_EASY, "165 bpm = seuil non dépassé");

    r.sensors.hr = 166;
    r.advance(1000);
    T.eq(m.state, STATE_RECOVERY_BREATH, "166 bpm : apnée stoppée");
    T.eq(r.model.blkAborted[0], 1, "bloc marqué STOP FC");
    T.eq(r.model.lastAborted, true, "accroche signalée comme interrompue");
    T.eq(r.haptics.count("safety"), 1, "vibration continue");
    T.eq(r.haptics.count("resume"), 0, "pas de double signal");
    T.eq(r.session.lapSteps[0], 5, "pas réalisés avant l'arrêt");
    return true;
}

//! Pause / reprise : le temps de pause ne compte pas, aucune dérive.
(:test)
function testE2ePauseResumeNoDrift(logger as Test.Logger) as Boolean {
    var r = new Rig();
    var m = r.machine;
    m.startProtocol(PROTO_CO2);           // prépa 120 s
    r.advance(10000);
    var wantsMenu = m.onStartKey();
    T.eq(wantsMenu, true, "START en ventilation ouvre la pause");
    T.eq(m.paused, true, "en pause");
    T.eq(r.session.pauses, 1, "chrono FIT arrêté");
    r.advance(30000);                     // 30 s de pause
    m.resume();
    T.eq(r.session.resumes, 1, "chrono FIT relancé");
    r.advance(109750);
    T.eq(m.state, STATE_VENTILATION, "119,75 s actives : prépa");
    r.advance(250);
    T.eq(m.state, STATE_RETENTION_EASY, "120 s actives exactement : apnée");
    return true;
}

//! Les pas faits pendant la pause ne comptent pas dans le segment.
(:test)
function testE2ePauseExcludesSteps(logger as Test.Logger) as Boolean {
    var r = new Rig();
    var m = r.machine;
    m.startProtocol(PROTO_FRC);
    r.addSteps(10);
    r.advance(250);
    m.pause();
    r.addSteps(100);
    m.resume();
    r.advance(250);
    T.eq(r.model.segSteps, 10, "pas de pause exclus");
    T.eq(m.state, STATE_VENTILATION, "toujours en marche (10/40)");
    return true;
}

//! Abandon depuis la pause : FIT supprimé, retour IDLE.
(:test)
function testE2eDiscard(logger as Test.Logger) as Boolean {
    var r = new Rig();
    r.machine.startProtocol(PROTO_O2);
    r.advance(5000);
    r.machine.pause();
    r.machine.finish(false);
    T.eq(r.machine.state, STATE_IDLE, "retour à l'accueil");
    T.eq(r.session.saved, false, "FIT non sauvegardé");
    return true;
}

//! S2 : bascule en apnée expiratoire ~15 foulées avant la fin du 200 m (foulée mesurée).
(:test)
function testE2eRun2PreApneaByStride(logger as Test.Logger) as Boolean {
    var r = new Rig();
    var m = r.machine;
    m.startProtocol(PROTO_RUN2);
    m.onLap();                            // saute l'échauffement
    T.eq(m.state, STATE_VENTILATION, "effort 200 m");
    T.eq(r.haptics.count("tick"), 1, "métronome 4:4 démarré");
    m.onCue();
    T.eq(r.model.breathIn, false, "métronome : bascule inspiration/expiration");

    // foulée de 1,00 m : bascule quand il reste <= 15 m
    r.sensors.dist = 184.0;
    r.addSteps(184);
    r.advance(1000);
    T.eq(m.state, STATE_VENTILATION, "16 m restants : effort");
    r.sensors.dist = 185.0;
    r.addSteps(1);
    r.advance(1000);
    T.eq(m.state, STATE_RETENTION_EASY, "15 m restants : apnée expiratoire");
    T.eq(r.machine.segIndex, 2, "segment apnée de 15 pas");
    return true;
}

//! S1 : alertes FC haute et cadence basse, limitées à une toutes les 10 s.
(:test)
function testE2eRun1Coaching(logger as Test.Logger) as Boolean {
    var r = new Rig();
    var m = r.machine;
    r.sensors.hr = 130;
    r.sensors.cad = 170;
    m.startProtocol(PROTO_RUN1);
    r.advance(20000);
    T.eq(r.haptics.count("alert"), 0, "dans la zone : aucune alerte");

    r.sensors.cad = 160;                  // sous 165 ppm
    r.advance(10000);                     // moyenne glissante 10 s entièrement à 160
    Test.assertMessage(r.haptics.count("alert") >= 1, "alerte cadence basse");
    var n = r.haptics.count("alert");
    r.advance(5000);
    T.eq(r.haptics.count("alert"), n, "pas plus d'une alerte par 10 s");

    r.sensors.cad = 170;
    r.sensors.hr = 145;                   // > 140
    r.advance(11000);
    Test.assertMessage(r.haptics.count("alert") > n, "alerte FC > 140");
    return true;
}

//! Arrêt inattendu de l'app en pleine séance : le FIT est sauvegardé.
(:test)
function testE2eShutdownSavesSession(logger as Test.Logger) as Boolean {
    var r = new Rig();
    r.machine.startProtocol(PROTO_CO2);
    r.advance(3000);
    r.machine.shutdown();
    T.eq(r.session.finished && r.session.saved, true, "séance sauvegardée");
    T.eq(r.machine.state, STATE_SUMMARY, "état récap");
    return true;
}

//! SpO2 : minimum sur la fenêtre apnée + 30 s (retard du capteur poignet), jamais au-delà,
//! minimum de séance transmis au champ FIT SESSION, affichage dans le récap.
(:test)
function testE2eSpo2HoldWindow(logger as Test.Logger) as Boolean {
    var r = new Rig();
    r.engine.params[P_CO2_HOLD] = 30;
    r.engine.params[P_CO2_REST] = 60;
    r.engine.params[P_CO2_ROUNDS] = 2;
    r.sensors.hr = 70;
    r.sensors.spo2 = 97;
    var m = r.machine;
    var md = r.model;

    r.sensors.spo2 = 0;
    m.startProtocol(PROTO_CO2);
    T.eq(r.sensors.spo2Enabled, true, "oxymètre activé en table CO2");
    r.advance(1000);
    T.eq(md.strSpo2, "--%", "pied : capteur actif, pas encore de mesure");
    r.sensors.spo2 = 97;
    r.advance(59000);                     // apnée 1 : 60 s -> 90 s
    T.eq(m.state, STATE_RETENTION_EASY, "apnée 1");
    T.eq(md.strSpo2, "97%", "pied : SpO2 à côté de la FC");
    r.sensors.spo2 = 93;
    r.advance(1000);
    T.eq(md.strSpo2, "93%", "pied : mise à jour quand seule la SpO2 change");
    r.advance(29000);
    T.eq(m.state, STATE_RECOVERY_BREATH, "accroche 1");
    T.eq(md.blkSpo2[0], 93, "min pendant l'apnée");
    r.sensors.spo2 = 88;                  // pendant l'accroche (dans la fenêtre)
    r.advance(15000);                     // 105 s : repos 2
    r.sensors.spo2 = 86;                  // repos, toujours < 30 s après l'apnée
    r.advance(10000);                     // 115 s
    T.eq(md.blkSpo2[0], 86, "le creux retardé est rattaché au bloc 1");
    r.advance(5000);                      // 120 s = fin d'apnée + 30 s
    r.sensors.spo2 = 80;
    r.advance(10000);                     // 130 s : hors fenêtre
    T.eq(md.blkSpo2[0], 86, "rien après apnée + 30 s");

    r.sensors.spo2 = 95;
    r.advance(5000);                      // 135 s : apnée 2 (repos 45 s dont 15 s d'accroche)
    T.eq(m.state, STATE_RETENTION_EASY, "apnée 2");
    r.sensors.spo2 = 94;
    r.advance(30000);
    r.sensors.spo2 = 91;
    r.advance(15000);
    T.eq(m.state, STATE_SUMMARY, "récap");
    T.eq(md.blkSpo2[1], 91, "bloc 2 : creux pendant l'accroche finale");
    T.eq(md.sessionSpo2Min(), 86, "minimum de séance");
    T.eq(r.session.spo2Min, 86, "champ FIT SESSION écrit avant la sauvegarde");
    T.eq(r.session.spo2Samples > 0, true, "champ FIT RECORD alimenté");
    T.eq(r.sensors.spo2Enabled, false, "oxymètre coupé en fin de séance");

    T.eq(md.pageCount(), 4, "synthèse + physio + 2 blocs");
    m.summaryScroll(1);
    T.eq(md.summaryTitle, tx(T_PHYSIO), "page physio");
    T.eq(md.summaryLines[0], tx(T_SPO2_MIN) + "  86%", "SpO2 min de séance (page physio)");
    m.summaryScroll(1);
    T.eq(md.summaryTitle, tx(T_BLOCK) + " 1", "puis bloc 1");
    T.eq(md.summaryLines[4], tx(T_SPO2_MIN) + "  86%", "récap bloc 1");
    return true;
}

//! Pas d'oxymètre en dynamique (mouvement) : aucune valeur, récap inchangé.
(:test)
function testE2eSpo2OffWhenMoving(logger as Test.Logger) as Boolean {
    var r = new Rig();
    r.sensors.spo2 = 90;
    r.machine.startProtocol(PROTO_FRC);
    T.eq(r.sensors.spo2Enabled, false, "oxymètre non activé en FRC");
    r.advance(5000);
    T.eq(r.model.spo2, 0, "aucune mesure");
    T.eq(r.model.strSpo2, "", "rien à côté de la FC en dynamique");
    T.eq(r.session.spo2Samples, 0, "aucun échantillon FIT");
    r.machine.finish(true);
    T.eq(r.model.sessionSpo2Min(), 0, "pas de minimum");
    return true;
}

//! VFC : RMSSD de préparation (avant la 1re apnée seulement), RMSSD par apnée (lap FIT),
//! pause exclue ; fréquence respiratoire de préparation ; record et ligne de base.
(:test)
function testE2eHrvRespAndRecord(logger as Test.Logger) as Boolean {
    var r = new Rig();
    r.engine.params[P_CO2_HOLD] = 30;
    r.engine.params[P_CO2_REST] = 60;
    r.engine.params[P_CO2_ROUNDS] = 2;
    r.history.count[PROTO_CO2] = 3;
    r.history.best[PROTO_CO2] = 25;
    r.history.hrv = [50, 60] as Array<Number>;
    r.sensors.hr = 65;
    r.sensors.resp = 7;
    var m = r.machine;
    var md = r.model;

    m.startProtocol(PROTO_CO2);
    T.eq(md.rrMode, RR_PREP, "préparation = fenêtre VFC de repos");
    T.eq(md.rmssdBase, 55, "ligne de base chargée");
    r.feedRr(1000, 1050, 41);
    m.pause();
    T.eq(md.rrMode, RR_OFF, "pause : VFC suspendue");
    r.feedRr(800, 1000, 30);       // ignoré
    m.resume();
    T.eq(md.rrMode, RR_PREP, "reprise");
    r.advance(60000);
    T.eq(m.state, STATE_RETENTION_EASY, "apnée 1");
    T.eq(md.rrMode, RR_HOLD, "fenêtre apnée");
    r.feedRr(1200, 1280, 31);
    r.advance(30000);
    T.eq(md.rrMode, RR_OFF, "accroche : hors fenêtre");
    // 1re différence = transition 1000 -> 1200 ms (battements contigus) : sqrt((200² + 30 x 80²) / 31)
    T.eq(r.session.lapRmssd[0], 86, "RMSSD apnée 1 dans le lap FIT");
    r.sensors.resp = 20;           // après la préparation : n'entre pas dans la moyenne
    r.advance(45000);
    T.eq(md.rrMode, RR_HOLD, "apnée 2");
    T.eq(md.rmssdPrep(), 50, "la ventilation entre apnées ne pollue pas le RMSSD de repos");
    r.advance(30000);
    T.eq(r.session.lapRmssd[1], 0, "apnée 2 sans données : 0");
    r.advance(15000);
    T.eq(m.state, STATE_SUMMARY, "récap");

    T.eq(r.session.rmssdPrep, 50, "RMSSD prépa (FIT SESSION)");
    T.eq(r.session.respPrep, 7, "respiration prépa (FIT SESSION)");
    T.eq(r.session.respSamples > 0, true, "respiration 1 Hz (FIT RECORD)");
    T.eq(md.newRecord, true, "30 s > record 25 s");
    T.eq(r.history.best[PROTO_CO2], 30, "record mis à jour");
    T.eq(r.history.count[PROTO_CO2], 4, "séance comptée");
    T.eq(r.history.rmssdAvg(), 53, "ligne de base enrichie (50, 60, 50)");
    T.eq(md.summaryLines[1], tx(T_MAX) + "  0:30  PB!", "PB affiché");

    m.summaryScroll(1);
    T.eq(md.summaryTitle, tx(T_PHYSIO), "page physio");
    T.eq(md.summaryLines[0], tx(T_HRV_PREP) + "  50 ms", "VFC prépa");
    T.eq(md.summaryLines[1], tx(T_HRV_BASE) + "  55 ms", "ligne de base d'avant séance");
    T.eq(md.summaryLines[2], tx(T_HRV_HOLD) + "  86 ms", "VFC apnée");
    T.eq(md.summaryLines[3], tx(T_RESP_PREP) + "  7/min", "respiration prépa");
    T.eq(md.summaryLines[4], "", "pas de SpO2");
    return true;
}

//! Séance abandonnée : rien dans l'historique.
(:test)
function testE2eDiscardKeepsHistory(logger as Test.Logger) as Boolean {
    var r = new Rig();
    r.engine.params[P_CO2_HOLD] = 30;
    r.engine.params[P_CO2_REST] = 60;
    r.machine.startProtocol(PROTO_CO2);
    r.advance(95000);
    r.machine.finish(false);
    T.eq(r.history.count[PROTO_CO2], 0, "abandon non compté");
    T.eq(r.history.saves, 0, "rien persisté");
    return true;
}

//! Tap écran : contraction pendant l'apnée, sans effet en ventilation (ne saute pas de phase).
(:test)
function testE2eTapContraction(logger as Test.Logger) as Boolean {
    var r = new Rig();
    var m = r.machine;
    m.touch = true;
    r.sensors.hr = 70;
    m.startProtocol(PROTO_MAX);
    m.onTap();
    T.eq(m.state, STATE_VENTILATION, "tap ignoré en préparation");
    m.onLap();
    T.eq(m.state, STATE_RETENTION_EASY, "apnée");
    T.eq(r.model.strSub, tx(T_TAP_HINT), "indice tactile");
    r.advance(30000);
    m.onTap();
    T.eq(m.state, STATE_RETENTION_STRUGGLE, "1er tap : lutte");
    T.eq(r.model.easyMs, 30000, "T_facile figé");
    r.advance(5000);
    m.onTap();
    T.eq(r.model.contractions, 2, "2e contraction");
    T.eq(m.isHold(), true, "l'apnée continue");
    m.pause();
    m.onTap();
    T.eq(r.model.contractions, 2, "ignoré en pause");
    return true;
}

//! Séance perso vélo : disjoncteur FC pendant l'apnée, sport transmis à la session.
(:test)
function testE2eCustomBikeHrStop(logger as Test.Logger) as Boolean {
    var r = new Rig();
    var m = r.machine;
    r.engine.params[P_CU_SPORT] = CU_BIKE;
    r.engine.params[P_CU_WARM] = 0;
    r.engine.params[P_CU_REPS] = 2;
    r.engine.params[P_CU_BREATH] = 60;
    r.engine.params[P_CU_HOLD] = 30;
    r.sensors.hr = 130;
    m.startProtocol(PROTO_CUSTOM);
    T.eq(r.session.proto, PROTO_CUSTOM, "protocole perso");
    T.eq(r.session.physio, false, "pas de champs physio en vélo");
    r.advance(60000);
    T.eq(m.state, STATE_RETENTION_EASY, "apnée après 60 s de respiration");
    T.eq(r.haptics.count("warn30") + r.haptics.count("warn20") + r.haptics.count("warn10"), 3,
         "préavis avant l'apnée");
    r.sensors.hr = 166;
    r.advance(1000);
    T.eq(m.state, STATE_RECOVERY_BREATH, "disjoncteur FC");
    T.eq(r.model.blkAborted[0], 1, "bloc marqué interrompu");
    return true;
}
