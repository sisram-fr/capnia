import Toybox.Lang;

// Points d'accroche du build « démo » (captures store, cf. demo.jungle / demo/).
// En production (:nodemo) ce sont des no-op ; le build démo exclut cette annotation
// et fournit ses propres implémentations (:demo).

(:nodemo)
function demoBoot(machine as CapniaStateMachine, model as CapniaModel, engine as ProtocolEngine) as Void {}

(:nodemo)
function demoSpo2(machine as CapniaStateMachine) as Number {
    return 0;
}

(:nodemo)
function demoHr(model as CapniaModel, machine as CapniaStateMachine) as Number {
    return 0;
}
