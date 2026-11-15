import Toybox.Activity;
import Toybox.ActivityMonitor;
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

//! Lecture 1 Hz des capteurs vers le modèle (FC, cadence, distance, vitesse, SpO2,
//! fréquence respiratoire) + flux R-R (VFC). Remplacée par une source scriptée dans les tests.
//!
//! Mesures « physio » (SpO2, R-R, respiration) : protocoles statiques uniquement. Ceux-ci
//! n'utilisent jamais le podomètre, donc le listener R-R ne concurrence pas celui de
//! StepCounter (un seul registerSensorDataListener actif à la fois).
class SensorSource {
    private var _physio as Boolean = false;
    private var _spo2On as Boolean = false;
    private var _rrOn as Boolean = false;
    private var _model as CapniaModel?;

    function initialize() {}

    function start(model as CapniaModel, physio as Boolean) as Void {
        _physio = physio;
        if (!physio) { return; }
        _model = model;
        // Oxymètre de pouls embarqué (sinon oxygenSaturation reste null)
        if (!_spo2On && (Sensor has :enableSensorType)) {
            _spo2On = Sensor.enableSensorType(Sensor.SENSOR_ONBOARD_PULSE_OXIMETRY);
        }
        // Intervalles battement à battement (ceinture cardio ou capteur optique)
        if (!_rrOn && (Sensor has :registerSensorDataListener)) {
            try {
                Sensor.registerSensorDataListener(method(:onData), {
                    :period => 1,
                    :heartBeatIntervals => {:enabled => true}
                });
                _rrOn = true;
            } catch (e) {
                _rrOn = false;
            }
        }
    }

    function stop() as Void {
        if (_spo2On) {
            Sensor.disableSensorType(Sensor.SENSOR_ONBOARD_PULSE_OXIMETRY);
            _spo2On = false;
        }
        if (_rrOn) {
            Sensor.unregisterSensorDataListener();
            _rrOn = false;
        }
        _physio = false;
        _model = null;
    }

    function onData(data as Sensor.SensorData) as Void {
        var m = _model;
        var h = data.heartRateData;
        if (m == null || h == null) { return; }
        var iv = h.heartBeatIntervals;
        for (var i = 0; i < iv.size(); i++) { m.addRr(iv[i]); }
    }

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

        var spo2 = 0;
        if (_spo2On) {
            if (info != null && info.currentOxygenSaturation != null) {
                spo2 = info.currentOxygenSaturation as Number;
            }
            if (spo2 == 0) {
                var si2 = Sensor.getInfo();
                if (si2.oxygenSaturation != null) { spo2 = si2.oxygenSaturation as Number; }
            }
            if (spo2 < 50 || spo2 > 100) { spo2 = 0; }   // valeur aberrante = pas de mesure
        }
        if (_physio && spo2 == 0) { spo2 = demoSpo2(machine); }   // no-op hors build démo
        model.spo2 = spo2;

        // Fréquence respiratoire (API 3.3 : absente sur fēnix 5 Plus -> reste à 0)
        var resp = 0;
        if (_physio) {
            var ai = ActivityMonitor.getInfo();
            if ((ai has :respirationRate) && ai.respirationRate != null) {
                resp = ai.respirationRate as Number;
            }
            if (resp < 2 || resp > 60) { resp = 0; }
        }
        model.respRate = resp;
    }
}
