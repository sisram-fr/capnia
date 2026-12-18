import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

// Build démo uniquement : enchaîne automatiquement les écrans pour les captures
// du Connect IQ Store, avec une FC synthétique (bradycardie réaliste).
// Scènes (secondes) :  3 menu | 9 CO2 ventilation | 15 apnée calme | 22 lutte
//                      34 récupération | 40 résumé | 46 récap bloc | 52 FRC | 64 fin

(:demo)
var gDemo as DemoDriver? = null;

(:demo)
function demoBoot(machine as CapniaStateMachine, model as CapniaModel, engine as ProtocolEngine) as Void {
    gDemo = new DemoDriver(machine, model, engine);
}

(:demo)
function demoHr(model as CapniaModel, machine as CapniaStateMachine) as Number {
    var t = System.getTimer() / 1000;
    var noise = (t * 7) % 3 - 1;
    if (machine.isHold()) {
        var el = (System.getTimer() - machine.holdStartTime) / 1000;
        var drop = el * 22 / 80;
        if (drop > 22) { drop = 22; }
        return 76 - drop + noise;
    }
    return 72 + ((t % 10) < 5 ? 2 : -1) + noise;
}

(:demo)
function demoSpo2(machine as CapniaStateMachine) as Number {
    if (machine.isHold()) {
        var el = (System.getTimer() - machine.holdStartTime) / 1000;
        var d = el / 12;
        return d > 9 ? 88 : 97 - d;
    }
    return 97;
}

(:demo)
class DemoDriver {
    private var _m as CapniaStateMachine;
    private var _model as CapniaModel;
    private var _engine as ProtocolEngine;
    private var _timer as Timer.Timer;
    private var _t as Number = 0;

    function initialize(machine as CapniaStateMachine, model as CapniaModel, engine as ProtocolEngine) {
        _m = machine;
        _model = model;
        _engine = engine;
        _timer = new Timer.Timer();
        _timer.start(method(:tick), 1000, true);
    }

    private function prefill() as Void {
        for (var i = 0; i < 60; i++) {
            _model.pushHr(72 + ((i % 10) < 5 ? 2 : -1) + (i * 7) % 3 - 1);
        }
    }

    //! Avance artificiellement l'apnée en cours de `ms` (temps affiché réaliste).
    private function age(ms as Number) as Void {
        _m.holdStartTime -= ms;
        _m.segStartTime -= ms;
    }

    function tick() as Void {
        _t += 1;
        var t = _t;
        if (t == 3) {
            var menu = new WatchUi.Menu2({:title => "Capnia"});
            for (var p = PROTO_CO2; p <= PROTO_FRC; p++) {
                menu.addItem(new WatchUi.MenuItem(_engine.PROTO_NAME[p], _engine.PROTO_DESC[p], p, null));
            }
            menu.addItem(new WatchUi.MenuItem(tx(T_RUNNING), tx(T_RUNNING_SUB), :running, null));
            menu.addItem(new WatchUi.MenuItem(_engine.PROTO_NAME[PROTO_CUSTOM], _engine.PROTO_DESC[PROTO_CUSTOM],
                                              PROTO_CUSTOM, null));
            WatchUi.pushView(menu, new WatchUi.Menu2InputDelegate(), WatchUi.SLIDE_IMMEDIATE);
        } else if (t == 9) {
            WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
            _m.startProtocol(PROTO_CO2);
            prefill();
            _m.segStartTime -= 38000;
        } else if (t == 15) {
            _m.onLap();                 // passe la ventilation -> apnée calme
            age(31000);
        } else if (t == 22 || t == 24 || t == 25 || t == 27 || t == 28) {
            if (t == 22) { age(14000); }
            _m.onLap();                 // contractions
        } else if (t == 34) {
            _m.onStartKey();            // fin d'apnée -> récupération
        } else if (t == 40) {
            _m.finish(true);
        } else if (t == 46) {
            _m.summaryScroll(1);
            if (_model.hasPhysio()) { _m.summaryScroll(1); }   // page bloc 1 (après PHYSIO)
        } else if (t == 52) {
            _m.backToIdle();
            _m.startProtocol(PROTO_FRC);
            prefill();
            _m.onLap();                 // passe la marche -> apnée FRC
        } else if (t > 52 && t < 64) {
            _model.stepTotal += 2;
        } else if (t == 64) {
            _m.finish(false);
            _timer.stop();
        }
    }
}
