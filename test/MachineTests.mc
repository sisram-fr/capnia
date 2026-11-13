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

    // Haptique : 3 bips x 4 segments chronométrés (hors accroche), T-0 aux 2 apnées,
    // reprise aux 2 accroches, vibration continue à T+15 s (x2), départ.
    var h = r.haptics;
    T.eq(h.count("countdown"), 12, "T-3/T-2/T-1 sur chaque phase chronométrée");
    T.eq(h.count("phaseEnd"), 2, "vibration longue au début de chaque apnée");
    T.eq(h.count("resume"), 2, "vibration longue en fin d'apnée");
    T.eq(h.count("safety"), 2, "vibration continue à T+15 s d'accroche");
    T.eq(h.count("validate"), 1, "signal de départ");
    return true;
}

//! Les 3 impulsions tombent exactement à T-3, T-2, T-1.
(:test)
function testE2eCountdownTiming(logger as Test.Logger) as Boolean {
    var r = new Rig();
    r.machine.startProtocol(PROTO_CO2);   // prépa 120 s
    r.advance(116750);
    T.eq(r.haptics.count("countdown"), 0, "rien avant T-3");
    r.advance(250);                       // 117 s = T-3
    T.eq(r.haptics.count("countdown"), 1, "T-3");
    r.advance(1000);
    T.eq(r.haptics.count("countdown"), 2, "T-2");
    r.advance(1000);
    T.eq(r.haptics.count("countdown"), 3, "T-1");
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
