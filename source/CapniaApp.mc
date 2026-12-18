import Toybox.Application;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

//! Point d'entrée. Tous les objets longue durée (modèle, moteur, haptique,
//! session FIT, compteur de pas, automate) sont instanciés UNE fois ici :
//! aucune allocation métier n'a lieu ensuite pendant la séance.
class CapniaApp extends Application.AppBase {

    var model as CapniaModel;
    var engine as ProtocolEngine;
    var haptics as HapticManager;
    var session as SessionManager;
    var steps as StepCounter;
    var machine as CapniaStateMachine;
    var history as History;

    function initialize() {
        AppBase.initialize();
        model = new CapniaModel();
        engine = new ProtocolEngine();
        haptics = new HapticManager();
        session = new SessionManager();
        steps = new StepCounter(model);
        history = new History();
        machine = new CapniaStateMachine(model, engine, haptics, session, steps, new Clock(), new SensorSource(),
                                         history);
    }

    function onStart(state as Dictionary?) as Void {
        loadTexts();            // langue de la montre : EN / FR / IT
        engine.loadTexts();
        engine.loadParams();
        history.load();
        haptics.soundOn = engine.params[P_SOUND] == 1;
        machine.touch = System.getDeviceSettings().isTouchScreen;
    }

    //! Fermeture inattendue (batterie, sortie forcée) : on sauvegarde ce qui a été enregistré.
    function onStop(state as Dictionary?) as Void {
        machine.shutdown();
    }

    function getInitialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] {
        demoBoot(machine, model, engine);   // no-op hors build démo
        return [new CapniaView(model, machine, engine), new CapniaDelegate(machine, engine)];
    }
}

