import Toybox.Activity;
import Toybox.ActivityRecording;
import Toybox.FitContributor;
import Toybox.Lang;
import Toybox.Position;

const FIELD_PHASE = 0;
const FIELD_CONTRACTIONS = 1;
const FIELD_BRADY = 2;
const FIELD_RATIO = 3;
const FIELD_STEPS = 4;

// Codes de phase écrits dans le champ FIT 0
const PHASE_VENT = 0;
const PHASE_EASY = 1;
const PHASE_STRUGGLE = 2;
const PHASE_RECOVERY = 3;

//! Enregistrement FIT + Developer Fields Capnia.
//!  - capnia_phase       (RECORD, 1 Hz, uint8)
//!  - contraction_count  (LAP, uint8)
//!  - bradycardia_drop   (LAP, sint16, bpm)
//!  - struggle_ratio     (LAP, float, %)
//!  - dynamic_steps      (LAP, uint16, steps)
//! Un lap FIT est clôturé à la fin de chaque bloc d'apnée.
class SessionManager {

    private var _session as ActivityRecording.Session?;
    private var _fPhase as FitContributor.Field?;
    private var _fContr as FitContributor.Field?;
    private var _fBrady as FitContributor.Field?;
    private var _fRatio as FitContributor.Field?;
    private var _fSteps as FitContributor.Field?;
    private var _gps as Boolean = false;

    function initialize() {}

    function isRecording() as Boolean {
        return _session != null;
    }

    function start(proto as Number) as Void {
        if (_session != null || !(Toybox has :ActivityRecording)) { return; }

        var sport = Activity.SPORT_TRAINING;
        var sub = Activity.SUB_SPORT_BREATHING;
        if (proto == PROTO_FRC) {
            sport = Activity.SPORT_WALKING;
            sub = Activity.SUB_SPORT_GENERIC;
        } else if (proto == PROTO_RUN1 || proto == PROTO_RUN2 || proto == PROTO_RUN3) {
            sport = Activity.SPORT_RUNNING;
            sub = Activity.SUB_SPORT_GENERIC;
        }

        // GPS nécessaire pour la distance (séance 2 : 200 m) et l'allure.
        _gps = (sport == Activity.SPORT_RUNNING);
        if (_gps) {
            Position.enableLocationEvents(Position.LOCATION_CONTINUOUS, method(:onPosition));
        }

        var s = ActivityRecording.createSession({:name => "Capnia", :sport => sport, :subSport => sub});
        _fPhase = s.createField("capnia_phase", FIELD_PHASE, FitContributor.DATA_TYPE_UINT8,
            {:mesgType => FitContributor.MESG_TYPE_RECORD});
        _fContr = s.createField("contraction_count", FIELD_CONTRACTIONS, FitContributor.DATA_TYPE_UINT8,
            {:mesgType => FitContributor.MESG_TYPE_LAP});
        _fBrady = s.createField("bradycardia_drop", FIELD_BRADY, FitContributor.DATA_TYPE_SINT16,
            {:mesgType => FitContributor.MESG_TYPE_LAP, :units => "bpm"});
        _fRatio = s.createField("struggle_ratio", FIELD_RATIO, FitContributor.DATA_TYPE_FLOAT,
            {:mesgType => FitContributor.MESG_TYPE_LAP, :units => "%"});
        _fSteps = s.createField("dynamic_steps", FIELD_STEPS, FitContributor.DATA_TYPE_UINT16,
            {:mesgType => FitContributor.MESG_TYPE_LAP, :units => "steps"});
        resetLapFields();
        (_fPhase as FitContributor.Field).setData(PHASE_VENT);
        s.start();
        _session = s;
    }

    function onPosition(info as Position.Info) as Void {}

    function setPhase(code as Number) as Void {
        if (_fPhase != null) { _fPhase.setData(code); }
    }

    //! Clôture le lap du bloc d'apnée avec ses métriques.
    function lap(contractions as Number, drop as Number, ratio as Float, steps as Number) as Void {
        var s = _session;
        if (s == null) { return; }
        (_fContr as FitContributor.Field).setData(contractions > 255 ? 255 : contractions);
        (_fBrady as FitContributor.Field).setData(drop);
        (_fRatio as FitContributor.Field).setData(ratio);
        (_fSteps as FitContributor.Field).setData(steps > 65535 ? 65535 : steps);
        s.addLap();
        resetLapFields();
    }

    private function resetLapFields() as Void {
        if (_fContr != null) { _fContr.setData(0); }
        if (_fBrady != null) { _fBrady.setData(0); }
        if (_fRatio != null) { _fRatio.setData(0.0); }
        if (_fSteps != null) { _fSteps.setData(0); }
    }

    function pause() as Void {
        var s = _session;
        if (s != null && s.isRecording()) { s.stop(); }
    }

    function resume() as Void {
        var s = _session;
        if (s != null && !s.isRecording()) { s.start(); }
    }

    function finish(save as Boolean) as Void {
        var s = _session;
        if (s != null) {
            if (s.isRecording()) { s.stop(); }
            if (save) { s.save(); } else { s.discard(); }
        }
        if (_gps) {
            Position.enableLocationEvents(Position.LOCATION_DISABLE, method(:onPosition));
            _gps = false;
        }
        _session = null;
        _fPhase = null; _fContr = null; _fBrady = null; _fRatio = null; _fSteps = null;
    }
}
