import Toybox.Lang;
import Toybox.Test;

// Doublures de test : temps, capteurs, haptique et FIT entièrement contrôlés.
// Annotées (:test) : jamais compilées dans le build de production.

(:test)
class FakeClock extends Clock {
    var t as Number = 100000;
    function initialize() { Clock.initialize(); }
    function now() as Number { return t; }
}

(:test)
class FakeSensors extends SensorSource {
    var hr as Number = 0;
    var cad as Number = 0;
    var dist as Float = 0.0;
    var speed as Float = 0.0;
    var spo2 as Number = 0;
    var spo2Enabled as Boolean = false;
    function initialize() { SensorSource.initialize(); }
    var resp as Number = 0;
    function start(model as CapniaModel, on as Boolean) as Void { spo2Enabled = on; }
    function stop() as Void { spo2Enabled = false; }
    function sample(model as CapniaModel, machine as CapniaStateMachine) as Void {
        model.spo2 = spo2Enabled ? spo2 : 0;
        model.respRate = spo2Enabled ? resp : 0;
        model.hr = hr;
        model.cadence = cad;
        model.distance = dist;
        model.speed = speed;
    }
}

//! Enregistre chaque signal haptique émis, dans l'ordre.
(:test)
class FakeHaptics extends HapticManager {
    var events as Array<String> = [] as Array<String>;
    function initialize() { HapticManager.initialize(); }
    function countdown() as Void { events.add("countdown"); }
    function warn(sec as Number) as Void { events.add("warn" + sec.toString()); }
    function phaseEnd() as Void { events.add("phaseEnd"); }
    function validate() as Void { events.add("validate"); }
    function tick() as Void { events.add("tick"); }
    function expire() as Void { events.add("expire"); }
    function resume() as Void { events.add("resume"); }
    function safety() as Void { events.add("safety"); }
    function alert() as Void { events.add("alert"); }

    function count(name as String) as Number {
        var n = 0;
        for (var i = 0; i < events.size(); i++) { if (events[i].equals(name)) { n += 1; } }
        return n;
    }

    function clear() as Void { events = [] as Array<String>; }
}

//! Enregistre phases et laps au lieu d'écrire un vrai fichier FIT.
(:test)
class FakeSession extends SessionManager {
    var started as Boolean = false;
    var proto as Number = -1;
    var phases as Array<Number> = [] as Array<Number>;
    var lapContr as Array<Number> = [] as Array<Number>;
    var lapDrop as Array<Number> = [] as Array<Number>;
    var lapRatio as Array<Float> = [] as Array<Float>;
    var lapSteps as Array<Number> = [] as Array<Number>;
    var pauses as Number = 0;
    var resumes as Number = 0;
    var finished as Boolean = false;
    var saved as Boolean = false;
    var spo2Samples as Number = 0;
    var spo2Min as Number = 0;
    var rmssdPrep as Number = 0;
    var respPrep as Number = 0;
    var respSamples as Number = 0;
    var lapRmssd as Array<Number> = [] as Array<Number>;

    function initialize() { SessionManager.initialize(); }
    function isRecording() as Boolean { return started && !finished; }
    var physio as Boolean = false;
    function start(p as Number, ph as Boolean, sp as Number) as Void { started = true; proto = p; physio = ph; }
    function setPhase(code as Number) as Void { phases.add(code); }
    function lap(contractions as Number, drop as Number, ratio as Float, steps as Number,
                 rmssd as Number) as Void {
        lapRmssd.add(rmssd);
        lapContr.add(contractions);
        lapDrop.add(drop);
        lapRatio.add(ratio);
        lapSteps.add(steps);
    }
    function setSpo2(v as Number) as Void { spo2Samples += 1; }
    function setResp(v as Number) as Void { respSamples += 1; }
    function setSessionMetrics(s as Number, r as Number, b as Number) as Void {
        spo2Min = s; rmssdPrep = r; respPrep = b;
    }
    function pause() as Void { pauses += 1; }
    function resume() as Void { resumes += 1; }
    function finish(save as Boolean) as Void { finished = true; saved = save; }
}

//! Pas d'accéléromètre réel : les tests injectent les pas dans le modèle.
(:test)
class FakeSteps extends StepCounter {
    function initialize(model as CapniaModel) { StepCounter.initialize(model); }
    function start(preferAccel as Boolean) as Void { reset(); accelOk = true; }
    function stop() as Void { accelOk = false; }
}

//! Historique en mémoire seulement (pas de Storage entre les tests).
(:test)
class FakeHistory extends History {
    var saves as Number = 0;
    function initialize() { History.initialize(); }
    function persist() as Void { saves += 1; }
}

//! Banc d'essai complet : automate réel + doublures. Le temps n'avance que via advance().
(:test)
class Rig {
    var model as CapniaModel;
    var engine as ProtocolEngine;
    var haptics as FakeHaptics;
    var session as FakeSession;
    var steps as FakeSteps;
    var clock as FakeClock;
    var sensors as FakeSensors;
    var history as FakeHistory;
    var machine as CapniaStateMachine;

    function initialize() {
        loadTexts();
        model = new CapniaModel();
        engine = new ProtocolEngine();
        engine.loadTexts();             // paramètres = valeurs par défaut (pas de Storage)
        haptics = new FakeHaptics();
        session = new FakeSession();
        steps = new FakeSteps(model);
        clock = new FakeClock();
        sensors = new FakeSensors();
        history = new FakeHistory();
        machine = new CapniaStateMachine(model, engine, haptics, session, steps, clock, sensors, history);
        machine.autoTimers = false;
    }

    //! Avance le temps par pas de 250 ms (comme le Timer réel) en appelant onTick().
    function advance(ms as Number) as Void {
        var done = 0;
        while (done < ms) {
            clock.t += TICK_MS;
            done += TICK_MS;
            machine.onTick();
        }
    }

    function addSteps(n as Number) as Void {
        model.stepTotal += n;
    }

    //! n intervalles R-R alternant a / b ms (RMSSD attendu = |a - b|).
    function feedRr(a as Number, b as Number, n as Number) as Void {
        for (var i = 0; i < n; i++) { model.addRr(i % 2 == 0 ? a : b); }
    }
}

//! Helpers d'assertion (classe statique : une fonction (:test) libre serait prise pour un test).
(:test)
class T {
    static function eq(actual as Object, expected as Object, msg as String) as Void {
        Test.assertEqualMessage(actual, expected,
            msg + " (attendu " + expected.toString() + ", obtenu " + actual.toString() + ")");
    }

    static function near(actual as Float, expected as Float, tol as Float, msg as String) as Void {
        var d = actual - expected;
        if (d < 0) { d = -d; }
        Test.assertMessage(d <= tol, msg + " (attendu " + expected.toString() + ", obtenu " + actual.toString() + ")");
    }

    //! Signal synthétique : 1 g au repos + impulsion de 600 mg sur 2 échantillons à chaque pas.
    static function feedSteps(sc as StepCounter, spm as Number, seconds as Number) as Void {
        var total = 25 * seconds;
        var next = 0;
        var k = 0;
        for (var s = 0; s < total; s++) {
            var z = 1000;
            if (s >= next && s < next + 2) { z = 1600; }
            if (s == next + 2) { k += 1; next = (k * 25 * 60) / spm; }
            sc.processSample(0, 0, z);
        }
    }
}
