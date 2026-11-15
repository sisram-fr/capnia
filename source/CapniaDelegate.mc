import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

//! Entrées physiques.
//!   START (KEY_ENTER)      : IDLE -> menu ; apnée -> fin d'apnée ; sinon -> pause
//!   BACK/LAP (ESC / LAP)   : apnée -> contraction ; ventilation -> phase suivante
//!                            (jamais de sortie involontaire pendant une séance)
//!   UP / DOWN              : pages du récapitulatif
//! Les taps écran sont ignorés pendant la séance (mains mouillées, yeux fermés).
class CapniaDelegate extends WatchUi.BehaviorDelegate {

    private var _machine as CapniaStateMachine;
    private var _engine as ProtocolEngine;
    private var _lastKeyAt as Number = -1000;

    function initialize(machine as CapniaStateMachine, engine as ProtocolEngine) {
        BehaviorDelegate.initialize();
        _machine = machine;
        _engine = engine;
    }

    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        var k = evt.getKey();
        var handled = false;
        if (k == WatchUi.KEY_ENTER) {
            handled = handleStart();
        } else if (k == WatchUi.KEY_ESC || k == WatchUi.KEY_LAP) {
            handled = handleBack();
        } else if (k == WatchUi.KEY_DOWN) {
            handled = handleScroll(1);
        } else if (k == WatchUi.KEY_UP) {
            handled = handleScroll(-1);
        }
        if (handled) { _lastKeyAt = System.getTimer(); }
        return handled;
    }

    // Repli « behavior » (selon le firmware, le behavior peut précéder onKey,
    // et START n'arrive alors QUE par ici) : anti-doublon si onKey vient déjà
    // de traiter la même pression. Les taps écran sont filtrés en amont par
    // onTap (consommés en séance), donc ce qui arrive ici est le bouton START.
    function onSelect() as Boolean {
        if (recentlyHandled()) { return true; }
        return handleStart();
    }

    function onBack() as Boolean {
        if (recentlyHandled()) { return true; }
        return handleBack();
    }

    function onMenu() as Boolean {
        if (_machine.state == STATE_IDLE) { pushProtocolMenu(); return true; }
        return _machine.isActive();
    }

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        return _machine.isActive();
    }

    function onSwipe(evt as WatchUi.SwipeEvent) as Boolean {
        return _machine.isActive();
    }

    private function recentlyHandled() as Boolean {
        return System.getTimer() - _lastKeyAt < 150;
    }

    private function handleStart() as Boolean {
        var st = _machine.state;
        if (st == STATE_IDLE) {
            pushProtocolMenu();
        } else if (st == STATE_SUMMARY) {
            _machine.backToIdle();
        } else if (_machine.onStartKey()) {
            var menu = new WatchUi.Menu2({:title => tx(T_PAUSE)});
            menu.addItem(new WatchUi.MenuItem(tx(T_RESUME), null, :resume, null));
            menu.addItem(new WatchUi.MenuItem(tx(T_FINISH), tx(T_SAVE_FIT), :save, null));
            menu.addItem(new WatchUi.MenuItem(tx(T_DISCARD), tx(T_DELETE_SUB), :discard, null));
            WatchUi.pushView(menu, new PauseMenuDelegate(_machine), WatchUi.SLIDE_UP);
        }
        return true;
    }

    private function handleBack() as Boolean {
        if (_machine.isActive()) {
            _machine.onLap();
            return true;        // consommé : BACK ne quitte jamais une séance
        }
        return false;           // IDLE / SUMMARY : sortie de l'app
    }

    private function handleScroll(delta as Number) as Boolean {
        if (_machine.state == STATE_SUMMARY) {
            _machine.summaryScroll(delta);
            return true;
        }
        return _machine.isActive();
    }

    private function pushProtocolMenu() as Void {
        var menu = new WatchUi.Menu2({:title => "Capnia"});
        for (var p = PROTO_CO2; p <= PROTO_FRC; p++) {
            menu.addItem(new WatchUi.MenuItem(_engine.PROTO_NAME[p] as String,
                                              _engine.PROTO_DESC[p] as String, p, null));
        }
        menu.addItem(new WatchUi.MenuItem(tx(T_RUNNING), tx(T_RUNNING_SUB), :running, null));
        menu.addItem(new WatchUi.MenuItem(tx(T_HISTORY), tx(T_HISTORY_SUB), :history, null));
        WatchUi.pushView(menu, new ProtocolMenuDelegate(_machine, _engine, 1), WatchUi.SLIDE_UP);
    }
}

//! Choix du protocole (et sous-menu Running).
class ProtocolMenuDelegate extends WatchUi.Menu2InputDelegate {

    private var _machine as CapniaStateMachine;
    private var _engine as ProtocolEngine;
    private var _depth as Number;

    function initialize(machine as CapniaStateMachine, engine as ProtocolEngine, depth as Number) {
        Menu2InputDelegate.initialize();
        _machine = machine;
        _engine = engine;
        _depth = depth;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :running) {
            var menu = new WatchUi.Menu2({:title => tx(T_RUNNING)});
            for (var p = PROTO_RUN1; p <= PROTO_RUN3; p++) {
                menu.addItem(new WatchUi.MenuItem(_engine.PROTO_NAME[p] as String,
                                                  _engine.PROTO_DESC[p] as String, p, null));
            }
            WatchUi.pushView(menu, new ProtocolMenuDelegate(_machine, _engine, _depth + 1), WatchUi.SLIDE_LEFT);
        } else if (id == :history) {
            pushHistoryMenu();
        } else if (id instanceof Number) {
            pushConfigMenu(id, _depth + 1);
        }
    }

    private function pushConfigMenu(proto as Number, depth as Number) as Void {
        var menu = new WatchUi.Menu2({:title => _engine.PROTO_NAME[proto] as String});
        menu.addItem(new WatchUi.MenuItem(tx(T_START_ITEM), _engine.PROTO_DESC[proto] as String, -1, null));
        var list = _engine.PROTO_PARAMS[proto] as Array<Number>;
        for (var i = 0; i < list.size(); i++) {
            var p = list[i];
            menu.addItem(new WatchUi.MenuItem(_engine.P_NAME[p] as String, _engine.paramText(p), p, null));
        }
        WatchUi.pushView(menu, new ConfigMenuDelegate(_machine, _engine, proto, depth), WatchUi.SLIDE_LEFT);
    }

    //! Lecture seule : séances et record d'apnée par protocole.
    private function pushHistoryMenu() as Void {
        var h = _machine.history;
        var menu = new WatchUi.Menu2({:title => tx(T_HISTORY)});
        var n = 0;
        for (var p = 0; p < PROTO_COUNT; p++) {
            var c = h.count[p];
            if (c == 0) { continue; }
            var sub = h.best[p] > 0 ? "PB " + fmtTime(h.best[p]) + " | " + c.toString() + "x" : c.toString() + "x";
            menu.addItem(new WatchUi.MenuItem(_engine.PROTO_NAME[p] as String, sub, p, null));
            n += 1;
        }
        if (n == 0) { menu.addItem(new WatchUi.MenuItem(tx(T_NO_HISTORY), null, -1, null)); }
        WatchUi.pushView(menu, new HistoryMenuDelegate(), WatchUi.SLIDE_LEFT);
    }
}

//! Paramétrage : chaque sélection incrémente la valeur de façon cyclique.
class ConfigMenuDelegate extends WatchUi.Menu2InputDelegate {

    private var _machine as CapniaStateMachine;
    private var _engine as ProtocolEngine;
    private var _proto as Number;
    private var _depth as Number;

    function initialize(machine as CapniaStateMachine, engine as ProtocolEngine, proto as Number, depth as Number) {
        Menu2InputDelegate.initialize();
        _machine = machine;
        _engine = engine;
        _proto = proto;
        _depth = depth;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId() as Number;
        if (id < 0) {
            for (var i = 0; i < _depth; i++) { WatchUi.popView(WatchUi.SLIDE_IMMEDIATE); }
            _machine.startProtocol(_proto);
            return;
        }
        _engine.cycleParam(id);
        item.setSubLabel(_engine.paramText(id));
        WatchUi.requestUpdate();
    }
}

class PauseMenuDelegate extends WatchUi.Menu2InputDelegate {

    private var _machine as CapniaStateMachine;

    function initialize(machine as CapniaStateMachine) {
        Menu2InputDelegate.initialize();
        _machine = machine;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        if (id == :save) {
            _machine.finish(true);
        } else if (id == :discard) {
            _machine.finish(false);
        } else {
            _machine.resume();
        }
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        _machine.resume();
    }
}

//! Menu historique : consultation seule (BACK revient au menu des protocoles).
class HistoryMenuDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() { Menu2InputDelegate.initialize(); }
    function onSelect(item as WatchUi.MenuItem) as Void {}
}
