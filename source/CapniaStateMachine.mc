import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

const STATE_IDLE = 0;
const STATE_VENTILATION = 1;
const STATE_RETENTION_EASY = 2;
const STATE_RETENTION_STRUGGLE = 3;
const STATE_RECOVERY_BREATH = 4;
const STATE_SUMMARY = 5;

const TICK_MS = 250;

//! Automate à états finis de Capnia.
//!
//! Précision temporelle : aucun temps n'est obtenu par accumulation de ticks.
//! Chaque durée = horloge.now() (System.getTimer) - horodatage de référence (segStartTime,
//! holdStartTime). Le timer à 250 ms ne sert qu'à « réveiller » l'évaluation.
//! La pause décale les références d'autant, sans dérive.
class CapniaStateMachine {

    var state as Number = STATE_IDLE;
    var paused as Boolean = false;
    var segIndex as Number = 0;
    var stateStartTime as Number = 0;
    var segStartTime as Number = 0;
    var holdStartTime as Number = 0;
    var summaryPage as Number = 0;
    //! false dans les tests : aucun Timer système, onTick()/onCue() appelés à la main.
    var autoTimers as Boolean = true;
    //! Écran tactile : un tap pendant l'apnée enregistre une contraction (indice adapté).
    var touch as Boolean = false;

    private var _model as CapniaModel;
    private var _engine as ProtocolEngine;
    private var _haptics as HapticManager;
    private var _session as SessionManager;
    private var _steps as StepCounter;
    private var _clock as Clock;
    private var _sensors as SensorSource;
    var history as History;

    private var _timer as Timer.Timer;
    private var _cueTimer as Timer.Timer;
    private var _cuePeriod as Number = 0;
    private var _tickCb as Method() as Void;
    private var _cueCb as Method() as Void;

    private var _lastSample as Number = 0;
    private var _lastCue as Number = 99;
    private var _segStepAnchor as Number = 0;
    private var _segDistAnchor as Float = 0.0;
    private var _pauseAt as Number = 0;
    private var _pauseSteps as Number = 0;
    private var _pauseDist as Float = 0.0;
    private var _lastAlert as Number = 0;
    private var _sampleCount as Number = 0;
    private var _spo2TailEnd as Number = 0;   // fin de la fenêtre SpO2 post-apnée

    // signature du dernier rendu (évite de reformater les chaînes inutilement)
    private var _lastSec as Number = -1;
    private var _lastSteps as Number = -1;
    private var _lastDist as Number = -1;
    private var _lastHr as Number = -1;
    private var _lastSpo2 as Number = -1;
    private var _dirty as Boolean = true;

    function initialize(model as CapniaModel, engine as ProtocolEngine, haptics as HapticManager,
                        session as SessionManager, steps as StepCounter,
                        clock as Clock, sensors as SensorSource, hist as History) {
        _model = model;
        _engine = engine;
        _haptics = haptics;
        _session = session;
        _steps = steps;
        _clock = clock;
        _sensors = sensors;
        history = hist;
        _timer = new Timer.Timer();
        _cueTimer = new Timer.Timer();
        _tickCb = method(:onTick);
        _cueCb = method(:onCue);
    }

    // =================================================================== Cycle de vie
    function startProtocol(proto as Number) as Void {
        _engine.build(proto);
        if (_engine.segCount == 0) { return; }
        _haptics.soundOn = _engine.params[P_SOUND] == 1;
        _model.resetSession();
        var physio = _engine.physio();
        _session.start(proto, physio, _engine.params[P_CU_SPORT]);
        _sensors.start(_model, physio);
        _model.rmssdBase = history.rmssdAvg();
        _spo2TailEnd = 0;
        if (_engine.usesSteps()) { _steps.start(_engine.params[P_STEP_SRC] == 0); }
        paused = false;
        var now = _clock.now();
        _lastSample = now;
        sampleSensors(0);
        enterSegment(0, now);
        if (autoTimers) { _timer.start(_tickCb, TICK_MS, true); }
    }

    //! Fin de séance -> STATE_SUMMARY (save = écriture du FIT).
    function finish(save as Boolean) as Void {
        _timer.stop();
        stopCue();
        _steps.stop();
        _sensors.stop();
        _model.rrMode = RR_OFF;
        _session.setSessionMetrics(_model.sessionSpo2Min(), _model.rmssdPrep(), _model.respPrep());
        _session.finish(save);
        if (save && _model.blkCount > 0) {
            var best = 0;
            for (var b = 0; b < _model.blkCount; b++) {
                if (_model.blkTotalMs[b] > best) { best = _model.blkTotalMs[b]; }
            }
            _model.newRecord = history.record(_engine.proto, best / 1000, _model.rmssdPrep());
        }
        paused = false;
        if (save) {
            state = STATE_SUMMARY;
            summaryPage = 0;
            _model.buildSummary(0);
        } else {
            state = STATE_IDLE;
        }
        WatchUi.requestUpdate();
    }

    function shutdown() as Void {
        if (state != STATE_IDLE && state != STATE_SUMMARY) { finish(true); }
    }

    function backToIdle() as Void {
        state = STATE_IDLE;
        WatchUi.requestUpdate();
    }

    function isActive() as Boolean {
        return state != STATE_IDLE && state != STATE_SUMMARY;
    }

    function isHold() as Boolean {
        return state == STATE_RETENTION_EASY || state == STATE_RETENTION_STRUGGLE;
    }

    // =================================================================== Boucle
    function onTick() as Void {
        if (paused || !isActive()) { return; }
        var now = _clock.now();
        var dt = now - _lastSample;
        if (dt >= 1000) {
            // cadence 1 Hz calée sur la référence, rattrapage si gros retard
            _lastSample = dt < 2000 ? _lastSample + 1000 : now;
            sampleSensors(dt);
        }
        evaluate(now);
        if (isActive()) { refresh(now); }
    }

    //! Échantillonnage 1 Hz : FC, cadence, distance, vitesse, SpO2.
    private function sampleSensors(dtMs as Number) as Void {
        _sensors.sample(_model, self);
        var hr = _model.hr;
        var cad = _model.cadence;
        if (hr > 0) { _model.pushHr(hr); }
        _model.pushCad(cad);
        if (dtMs > 0) { _steps.onCadence(cad, dtMs); }
        if (isHold()) { _model.trackHoldHr(hr); }

        var spo2 = _model.spo2;
        if (spo2 > 0) {
            _session.setSpo2(spo2);
            var hold = isHold();
            if (hold || _clock.now() < _spo2TailEnd) { _model.trackSpo2(spo2, hold); }
        }
        var resp = _model.respRate;
        if (resp > 0) {
            _session.setResp(resp);
            _model.trackResp(resp);
        }

        _sampleCount += 1;
        if (_cuePeriod > 0 && _sampleCount % 5 == 0) { updateCuePeriod(); }
    }

    //! Conditions de fin de segment, sécurité, tuteurs.
    private function evaluate(now as Number) as Void {
        var i = segIndex;
        var flags = _engine.segFlags[i];
        var endType = _engine.segEnd[i];
        var target = _engine.segTarget[i];
        var aux = _engine.segAux[i];
        var elapsedMs = now - segStartTime;

        _model.segSteps = _model.stepTotal - _segStepAnchor;
        _model.segDist = (_model.distance - _segDistAnchor).toNumber();

        // --- Disjoncteur cardiaque (Module C) : fin immédiate de l'apnée
        if ((flags & (F_FRC | F_HR_STOP)) != 0 && isHold() && aux > 0 && _model.hr > aux) {
            _model.lastAborted = true;
            _haptics.safety();
            nextSegment(now, true);
            return;
        }

        // --- Tuteurs running (alerte, pas d'arrêt)
        if (now - _lastAlert > 10000) {
            if ((flags & F_HR_ALERT) != 0 && aux > 0 && _model.hr > aux) {
                _haptics.alert();
                _lastAlert = now;
            } else if ((flags & F_CAD_FLOOR) != 0 && _model.cadCount >= CAD_BUF) {
                var avg = _model.cadAvg();
                if (avg > 0 && avg < _engine.params[P_CAD_MIN]) {
                    _haptics.alert();
                    _lastAlert = now;
                }
            }
        }

        if (endType == END_TIME) {
            var remMs = target * 1000 - elapsedMs;
            if (remMs <= 0) {
                nextSegment(now, false);
                return;
            }
            // Pas en RECOVERY : le signal y est la vibration continue à T+15.
            if (state != STATE_RECOVERY_BREATH) {
                var remSec = (remMs + 999) / 1000;
                if (remSec != _lastCue) {
                    _lastCue = remSec;
                    if (preHold(i)) {
                        // avant une apnée : T-30, T-20, T-10 (signaux distincts), puis T-5 ... T-1
                        // (une alerte n'est jouée que si le segment dure plus longtemps qu'elle)
                        if ((remSec == 30 || remSec == 20 || remSec == 10) && target > remSec) {
                            _haptics.warn(remSec);
                        } else if (remSec <= 5) {
                            _haptics.countdown();
                        }
                    } else if (remSec <= 3) {
                        _haptics.countdown();
                    }
                }
            }
        } else if (endType == END_STEPS) {
            if (_model.segSteps >= target) { nextSegment(now, false); }
        } else if (endType == END_DIST) {
            var rem = target - _model.segDist;
            var limit = 0;
            if ((flags & F_PRE_APNEA) != 0) {
                // longueur de foulée mesurée sur le segment (cm), 110 cm par défaut
                var strideCm = _model.segSteps > 20 ? (_model.segDist * 100) / _model.segSteps : 110;
                limit = (aux * strideCm) / 100;
            }
            if (rem <= limit) { nextSegment(now, false); }
        }
        // END_OPEN : fin par START uniquement
    }

    //! Segment de ventilation chronométré suivi d'une apnée.
    private function preHold(i as Number) as Boolean {
        return state == STATE_VENTILATION && i + 1 < _engine.segCount && _engine.segKind[i + 1] == KIND_HOLD;
    }

    // =================================================================== Transitions
    private function nextSegment(now as Number, aborted as Boolean) as Void {
        if (isHold()) { finishHold(now, aborted); }
        var next = segIndex + 1;
        if (next >= _engine.segCount) {
            // fin de la dernière accroche = T+15 s : vibration continue
            if (state == STATE_RECOVERY_BREATH) { _haptics.safety(); } else { _haptics.phaseEnd(); }
            finish(true);
            return;
        }
        enterSegment(next, now);
    }

    private function enterSegment(i as Number, now as Number) as Void {
        var prev = state;
        segIndex = i;
        segStartTime = now;
        _lastCue = 99;
        _segStepAnchor = _model.stepTotal;
        _segDistAnchor = _model.distance;
        _model.segSteps = 0;
        _model.segDist = 0;
        stopCue();

        var kind = _engine.segKind[i];
        var flags = _engine.segFlags[i];
        if (kind == KIND_HOLD) {
            holdStartTime = now;
            _model.lastAborted = false;
            _model.beginHold(_model.hr);   // FC_start capturée au début exact
            setState(STATE_RETENTION_EASY, now);
            if ((flags & F_FRC) != 0) { _haptics.expire(); } else { _haptics.phaseEnd(); }
        } else if (kind == KIND_RECOV) {
            setState(STATE_RECOVERY_BREATH, now);
            if (!_model.lastAborted) { _haptics.resume(); }
        } else {
            setState(STATE_VENTILATION, now);
            if (prev == STATE_RECOVERY_BREATH) {
                _haptics.safety();          // T+15 s : respirations de sécurité
            } else if (i > 0) {
                _haptics.phaseEnd();
            } else {
                _haptics.validate();        // départ de séance
            }
            if ((flags & F_CUE44) != 0) { startCue(); }
        }
        _dirty = true;
    }

    private function setState(s as Number, now as Number) as Void {
        state = s;
        stateStartTime = now;
        var code = PHASE_VENT;
        if (s == STATE_RETENTION_EASY) { code = PHASE_EASY; }
        else if (s == STATE_RETENTION_STRUGGLE) { code = PHASE_STRUGGLE; }
        else if (s == STATE_RECOVERY_BREATH) { code = PHASE_RECOVERY; }
        _session.setPhase(code);
        updateRrMode();
    }

    //! Fenêtre VFC : préparation = ventilation avant la 1re apnée ; rien en pause.
    private function updateRrMode() as Void {
        var mode = RR_OFF;
        if (!paused) {
            if (isHold()) { mode = RR_HOLD; }
            else if (state == STATE_VENTILATION && _model.blkCount == 0) { mode = RR_PREP; }
        }
        _model.rrMode = mode;
    }

    //! Clôture du bloc : métriques Module B + lap FIT.
    private function finishHold(now as Number, aborted as Boolean) as Void {
        var total = now - holdStartTime;
        var easy = _model.easyMs < 0 ? total : _model.easyMs;
        var steps = (_engine.segFlags[segIndex] & F_FRC) != 0 ? _model.segSteps : 0;
        _model.recordBlock(total, easy, steps, aborted);
        _spo2TailEnd = now + SPO2_TAIL_MS;
        _session.lap(_model.contractions, _model.bradyDrop(),
                     CapniaModel.struggleRatio(total, easy), steps,
                     CapniaModel.rmssd(_model.holdSq, _model.holdN));
    }

    // =================================================================== Entrées
    //! BACK/LAP. Retourne true si l'évènement est consommé.
    function onLap() as Boolean {
        if (!isActive() || paused) { return false; }
        var now = _clock.now();
        if (isHold()) {
            contraction(now);
        } else if (state == STATE_VENTILATION && segIndex + 1 < _engine.segCount) {
            // passer la phase (ex : démarrer l'apnée). Jamais sur le dernier segment :
            // un LAP réflexe en course ne doit pas terminer la séance (=> START / Terminer).
            nextSegment(now, false);
        }
        // RECOVERY : non sautable (sécurité)
        _dirty = true;
        if (isActive()) { refresh(now); }
        return true;
    }

    //! Tap écran : contraction pendant l'apnée, ignoré ailleurs (ne saute jamais de phase).
    function onTap() as Void {
        if (!isActive() || paused || !isHold()) { return; }
        var now = _clock.now();
        contraction(now);
        _dirty = true;
        refresh(now);
    }

    private function contraction(now as Number) as Void {
        if (state == STATE_RETENTION_EASY) {
            // 1ère contraction : bascule en lutte, T_facile figé
            _model.easyMs = now - holdStartTime;
            _model.addContraction(_model.easyMs);
            setState(STATE_RETENTION_STRUGGLE, now);
            _haptics.validate();
        } else {
            _model.addContraction(now - holdStartTime);
            _haptics.tick();
        }
    }

    //! START. Retourne true si l'UI doit ouvrir le menu pause.
    function onStartKey() as Boolean {
        if (!isActive()) { return false; }
        if (isHold()) {
            nextSegment(_clock.now(), false);   // fin d'apnée volontaire
            if (isActive()) { refresh(_clock.now()); }
            return false;
        }
        pause();
        return true;
    }

    function pause() as Void {
        if (paused || !isActive()) { return; }
        paused = true;
        _pauseAt = _clock.now();
        _pauseSteps = _model.stepTotal;
        _pauseDist = _model.distance;
        updateRrMode();
        stopCue();
        _session.pause();
        WatchUi.requestUpdate();
    }

    function resume() as Void {
        if (!paused) { return; }
        var now = _clock.now();
        var d = now - _pauseAt;
        segStartTime += d;
        stateStartTime += d;
        holdStartTime += d;
        if (_spo2TailEnd > 0) { _spo2TailEnd += d; }
        _lastSample = now;
        // les pas / mètres parcourus pendant la pause ne comptent pas
        _segStepAnchor += _model.stepTotal - _pauseSteps;
        _segDistAnchor += _model.distance - _pauseDist;
        paused = false;
        updateRrMode();
        _session.resume();
        if ((_engine.segFlags[segIndex] & F_CUE44) != 0 && state == STATE_VENTILATION) { startCue(); }
        _dirty = true;
        refresh(now);
    }

    function summaryScroll(delta as Number) as Void {
        var pages = _model.pageCount();
        summaryPage = (summaryPage + delta + pages) % pages;
        _model.buildSummary(summaryPage);
        WatchUi.requestUpdate();
    }

    // =================================================================== Métronome 4:4
    private function cuePeriodFor(cad as Number) as Number {
        if (cad < 120) { cad = 170; }
        return 4 * 60000 / cad;
    }

    private function startCue() as Void {
        _model.breathIn = true;
        _cuePeriod = cuePeriodFor(_model.cadAvg());
        if (autoTimers) { _cueTimer.start(_cueCb, _cuePeriod, true); }
        _haptics.tick();
    }

    private function updateCuePeriod() as Void {
        var p = cuePeriodFor(_model.cadAvg());
        var d = p - _cuePeriod;
        if (d > 60 || d < -60) {
            _cueTimer.stop();
            _cuePeriod = p;
            if (autoTimers) { _cueTimer.start(_cueCb, _cuePeriod, true); }
        }
    }

    private function stopCue() as Void {
        if (_cuePeriod > 0) {
            _cueTimer.stop();
            _cuePeriod = 0;
        }
    }

    function onCue() as Void {
        _model.breathIn = !_model.breathIn;
        _haptics.tick();
        _dirty = true;
    }

    // =================================================================== Affichage
    //! Reformate les chaînes du modèle seulement si une valeur affichée a changé.
    function refresh(now as Number) as Void {
        var i = segIndex;
        var endType = _engine.segEnd[i];
        var sec;
        if (endType == END_TIME) {
            var remMs = _engine.segTarget[i] * 1000 - (now - segStartTime);
            sec = (remMs + 999) / 1000;     // compte à rebours
        } else {
            sec = (now - segStartTime) / 1000;
        }
        if (!_dirty && sec == _lastSec && _model.segSteps == _lastSteps
                && _model.segDist == _lastDist && _model.hr == _lastHr && _model.spo2 == _lastSpo2) {
            return;
        }
        _dirty = false;
        _lastSec = sec;
        _lastSteps = _model.segSteps;
        _lastDist = _model.segDist;
        _lastHr = _model.hr;
        _lastSpo2 = _model.spo2;
        updateTexts(sec);
        WatchUi.requestUpdate();
    }

    private function updateTexts(sec as Number) as Void {
        var m = _model;
        var e = _engine;
        var i = segIndex;
        var flags = e.segFlags[i];
        var endType = e.segEnd[i];
        var target = e.segTarget[i];
        var aux = e.segAux[i];

        m.strTimer = fmtTime(sec);

        // Ligne de libellé : segment + n° de bloc, ou métronome
        var blk = e.segBlock[i];
        m.strBlock = (e.blockTotal > 1 && blk <= e.blockTotal)
            ? blk.toString() + "/" + e.blockTotal.toString()
            : "";
        if ((flags & F_CUE44) != 0 && state == STATE_VENTILATION) {
            m.strLabelName = m.breathIn ? tx(T_INHALE) : tx(T_EXHALE);
            m.strLabel = m.strLabelName;
        } else {
            m.strLabelName = e.LABELS[e.segLabel[i]] as String;
            m.strLabel = m.strBlock.length() > 0 ? m.strLabelName + " " + m.strBlock : m.strLabelName;
        }

        // Ligne secondaire
        if (state == STATE_RETENTION_STRUGGLE) {
            m.strSub = "C: " + m.contractions.format("%02d");
        } else if (endType == END_STEPS) {
            m.strSub = m.segSteps.toString() + " / " + target.toString() + " " + tx(T_UNIT_STEPS);
        } else if (endType == END_DIST) {
            m.strSub = m.segDist.toString() + " / " + target.toString() + " m";
        } else if (state == STATE_RECOVERY_BREATH) {
            m.strSub = m.lastAborted ? tx(T_HR_STOP_BREATHE) : tx(T_BREATHE);
        } else if (state == STATE_RETENTION_EASY) {
            m.strSub = touch ? tx(T_TAP_HINT) : tx(T_LAP_HINT);
        } else if (state == STATE_VENTILATION && i + 1 < e.segCount && e.segKind[i + 1] == KIND_HOLD) {
            var nt = e.segTarget[i + 1];
            m.strSub = e.segEnd[i + 1] == END_TIME ? "> " + fmtTime(nt) : "> MAX";
        } else {
            m.strSub = "";
        }

        // Pied gauche : FC
        m.strLeft = m.hr > 0 ? m.hr.toString() : "--";     // icône cœur dessinée par la vue
        m.strSpo2 = !e.physio() ? "" : (m.spo2 > 0 ? m.spo2.toString() + "%" : "--%");
        m.leftAlert = aux > 0 && m.hr > 0
            && (((flags & (F_FRC | F_HR_STOP)) != 0 && m.hr > aux - 5) || ((flags & F_HR_ALERT) != 0 && m.hr > aux));

        // Pied droit : ΔFC (statique) / cadence (S1) / allure (S2) / pas (FRC)
        m.rightIsDelta = false;
        if (isHold()) {
            // toute apnée (statique ou FRC) : ΔFC = FC_start - FC_current
            m.rightIsDelta = true;
            m.strRight = m.bradyDelta().toString();
        } else if ((flags & F_STATIC) != 0) {
            m.rightIsDelta = true;
            if (m.blkCount > 0) {
                m.strRight = m.blkDrop[m.blkCount - 1].toString();
            } else {
                m.strRight = "--";
            }
        } else if ((flags & F_CAD_FLOOR) != 0) {
            var c = m.cadAvg();
            m.strRight = (c > 0 ? c.toString() : "--") + " " + tx(T_UNIT_SPM);
        } else if ((flags & F_PACE) != 0 && !isHold()) {
            m.strRight = m.speed > 0.5 ? fmtTime((1000.0 / m.speed).toNumber()) + "/km" : "--/km";
        } else if (e.usesSteps()) {
            m.strRight = m.segSteps.toString() + " " + tx(T_UNIT_STEPS);
        } else {
            m.strRight = "";
        }
    }
}
