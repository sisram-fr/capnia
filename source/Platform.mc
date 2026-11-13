import Toybox.Activity;
import Toybox.Lang;
import Toybox.Sensor;
import Toybox.System;

//! Horloge monotone (ms). Injectée dans l'automate pour que les tests
//! puissent faire avancer le temps de façon déterministe (test/Fakes.mc).
class Clock {
    function initialize() {}

    function now() as Number {
        return System.getTimer();
    }
}

//! Lecture 1 Hz des capteurs vers le modèle (FC, cadence, distance, vitesse).
//! Remplacée par une source scriptée dans les tests.
class SensorSource {
    function initialize() {}

    function sample(model as CapniaModel, machine as CapniaStateMachine) as Void {
        var hr = 0;
        var cad = 0;
        var info = Activity.getActivityInfo();
        if (info != null) {
            if (info.currentHeartRate != null) { hr = info.currentHeartRate as Number; }
            if (info.currentCadence != null) { cad = info.currentCadence as Number; }
            if (info.elapsedDistance != null) { model.distance = info.elapsedDistance as Float; }
            if (info.currentSpeed != null) { model.speed = info.currentSpeed as Float; }
        }
        if (hr == 0) {
            var si = Sensor.getInfo();
            if (si.heartRate != null) { hr = si.heartRate as Number; }
        }
        if (hr == 0) { hr = demoHr(model, machine); }   // no-op hors build démo
        model.hr = hr;
        model.cadence = cad;
    }
}
