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
    function initialize() { SensorSource.initialize(); }
    function sample(model as CapniaModel, machine as CapniaStateMachine) as Void {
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

    function initialize() { SessionManager.initialize(); }
    function isRecording() as Boolean { return started && !finished; }
    function start(p as Number) as Void { started = true; proto = p; }
    function setPhase(code as Number) as Void { phases.add(code); }
    function lap(contractions as Number, drop as Number, ratio as Float, steps as Number) as Void {
        lapContr.add(contractions);
        lapDrop.add(drop);
        lapRatio.add(ratio);
        lapSteps.add(steps);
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
        machine = new CapniaStateMachine(model, engine, haptics, session, steps, clock, sensors);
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
