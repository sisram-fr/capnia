import Toybox.Lang;
import Toybox.Graphics;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

const SELECT_DEFER_MS = 150;   // délai d'arbitrage tap écran / bouton START
const TAP_WINDOW_MS = 400;

//! Entrées physiques.
//!   START (KEY_ENTER)      : IDLE -> menu ; apnée -> fin d'apnée ; sinon -> pause
//!   BACK/LAP (ESC / LAP)   : apnée -> contraction ; ventilation -> phase suivante
//!                            (jamais de sortie involontaire pendant une séance)
//!   UP / DOWN              : pages du récapitulatif
//!   Tap écran              : apnée -> contraction ; ignoré ailleurs en séance
//!
//! Selon le firmware, un tap écran peut aussi produire le behavior « select » (= START),
//! avant ou après onTap. En séance, onSelect est donc différé de 150 ms : s'il coïncide
//! avec un tap (dans un sens ou dans l'autre), c'est un tap et la séance n'est pas touchée.
class CapniaDelegate extends WatchUi.BehaviorDelegate {

    private var _machine as CapniaStateMachine;
    private var _engine as ProtocolEngine;
    private var _lastKeyAt as Number = -1000;
    private var _lastTapAt as Number = -1000;
    private var _selectPending as Boolean = false;
    private var _selTimer as Timer.Timer;

    function initialize(machine as CapniaStateMachine, engine as ProtocolEngine) {
        BehaviorDelegate.initialize();
        _machine = machine;
        _engine = engine;
        _selTimer = new Timer.Timer();
    }

    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        var k = evt.getKey();
        var handled = false;
        if (k == WatchUi.KEY_ENTER) {
            cancelPendingSelect();      // vrai bouton : le select différé éventuel est le même appui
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
    // de traiter la même pression. En séance, un tap écran peut aussi arriver
    // ici : décision différée (voir l'en-tête de classe).
    function onSelect() as Boolean {
        if (recentlyHandled()) { return true; }
        if (!_machine.isActive()) { return handleStart(); }
        if (System.getTimer() - _lastTapAt < TAP_WINDOW_MS) { return true; }   // tap déjà traité
        if (!_selectPending) {
            _selectPending = true;
            _selTimer.start(method(:onSelectTimeout), SELECT_DEFER_MS, false);
        }
        return true;
    }

    function onSelectTimeout() as Void {
        if (!_selectPending) { return; }
        _selectPending = false;
        if (System.getTimer() - _lastTapAt < TAP_WINDOW_MS) { return; }
        _lastKeyAt = System.getTimer();
        handleStart();
    }

    private function cancelPendingSelect() as Void {
        if (_selectPending) {
            _selectPending = false;
            _selTimer.stop();
        }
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
        if (!_machine.isActive()) { return false; }
        _lastTapAt = System.getTimer();
        cancelPendingSelect();
        _machine.onTap();
        return true;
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
        menu.addItem(new WatchUi.MenuItem(_engine.PROTO_NAME[PROTO_CUSTOM] as String,
                                          _engine.PROTO_DESC[PROTO_CUSTOM] as String, PROTO_CUSTOM, null));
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

//! Paramétrage : Oui/Non basculé directement, autres valeurs dans un éditeur ± (Picker).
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
        if (_engine.isToggle(id)) {
            _engine.cycleParam(id);
            item.setSubLabel(_engine.paramText(id));
            WatchUi.requestUpdate();
            return;
        }
        WatchUi.pushView(new WatchUi.Picker({
                :title => new WatchUi.Text({:text => _engine.P_NAME[id] as String,
                    :locX => WatchUi.LAYOUT_HALIGN_CENTER, :locY => WatchUi.LAYOUT_VALIGN_BOTTOM,
                    :color => Graphics.COLOR_WHITE}),
                :pattern => [new ParamFactory(_engine, id)],
                :defaults => [(_engine.params[id] - _engine.P_MIN[id]) / _engine.P_STP[id]]
            }), new ParamPickerDelegate(_engine, id, item), WatchUi.SLIDE_LEFT);
    }
}

//! Valeurs d'un paramètre : min, min + pas, ..., max (UP / DOWN ou glisser, dans les deux sens).
class ParamFactory extends WatchUi.PickerFactory {

    private var _engine as ProtocolEngine;
    private var _p as Number;

    function initialize(engine as ProtocolEngine, p as Number) {
        PickerFactory.initialize();
        _engine = engine;
        _p = p;
    }

    function getSize() as Number { return _engine.valueCount(_p); }

    function getValue(index as Number) as Object? {
        return _engine.P_MIN[_p] + index * _engine.P_STP[_p];
    }

    function getDrawable(index as Number, selected as Boolean) as WatchUi.Drawable? {
        return new WatchUi.Text({
            :text => _engine.valueText(_p, getValue(index) as Number),
            :color => selected ? Graphics.COLOR_WHITE : Graphics.COLOR_LT_GRAY,
            :font => Graphics.FONT_MEDIUM,
            :locX => WatchUi.LAYOUT_HALIGN_CENTER,
            :locY => WatchUi.LAYOUT_VALIGN_CENTER
        });
    }
}

class ParamPickerDelegate extends WatchUi.PickerDelegate {

    private var _engine as ProtocolEngine;
    private var _p as Number;
    private var _item as WatchUi.MenuItem;

    function initialize(engine as ProtocolEngine, p as Number, item as WatchUi.MenuItem) {
        PickerDelegate.initialize();
        _engine = engine;
        _p = p;
        _item = item;
    }

    function onAccept(values as Array) as Boolean {
        _engine.setParam(_p, values[0] as Number);
        _item.setSubLabel(_engine.paramText(_p));
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        return true;
    }

    function onCancel() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        return true;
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
