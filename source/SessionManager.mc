import Toybox.Activity;
import Toybox.ActivityRecording;
import Toybox.FitContributor;
import Toybox.Lang;
import Toybox.Position;
import Toybox.WatchUi;

const FIELD_PHASE = 0;
const FIELD_CONTRACTIONS = 1;
const FIELD_BRADY = 2;
const FIELD_RATIO = 3;
const FIELD_STEPS = 4;
const FIELD_SPO2 = 5;
const FIELD_SPO2_MIN = 6;
const FIELD_RMSSD_PREP = 7;
const FIELD_RMSSD_HOLD = 8;
const FIELD_RESP = 9;
const FIELD_RESP_PREP = 10;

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
//!  - spo2               (RECORD, 1 Hz, uint8, %)   -- protocoles statiques, si mesuré
//!  - spo2_min           (SESSION, uint8, %)        -- min des fenêtres apnée + 30 s
//!  - rmssd_prep         (SESSION, uint16, ms)      -- VFC pendant la préparation
//!  - rmssd_hold         (LAP, uint16, ms)          -- VFC pendant l'apnée
//!  - resp_rate          (RECORD, 1 Hz, uint8)      -- fréquence respiratoire (API 3.3+)
//!  - resp_prep          (SESSION, uint8)           -- moyenne pendant la préparation
//! Les champs physio (SpO2, VFC, respiration) n'existent qu'en protocole statique.
//! Un lap FIT est clôturé à la fin de chaque bloc d'apnée.
class SessionManager {

    private var _session as ActivityRecording.Session?;
    private var _fPhase as FitContributor.Field?;
    private var _fContr as FitContributor.Field?;
    private var _fBrady as FitContributor.Field?;
    private var _fRatio as FitContributor.Field?;
    private var _fSteps as FitContributor.Field?;
    private var _fSpo2 as FitContributor.Field?;
    private var _fSpo2Min as FitContributor.Field?;
    private var _fRmssdPrep as FitContributor.Field?;
    private var _fRmssdHold as FitContributor.Field?;
    private var _fResp as FitContributor.Field?;
    private var _fRespPrep as FitContributor.Field?;
    private var _gps as Boolean = false;

    function initialize() {}

    function isRecording() as Boolean {
        return _session != null;
    }

    //! physio : champs SpO2 / VFC / respiration ; custSport : sport de la séance perso (CU_*).
    function start(proto as Number, physio as Boolean, custSport as Number) as Void {
        if (_session != null || !(Toybox has :ActivityRecording)) { return; }

        var sport = Activity.SPORT_TRAINING;
        var sub = Activity.SUB_SPORT_BREATHING;
        if (proto == PROTO_CUSTOM) {
            if (custSport == CU_BIKE) { sport = Activity.SPORT_CYCLING; sub = Activity.SUB_SPORT_INDOOR_CYCLING; }
            else if (custSport == CU_MACHINE) { sub = Activity.SUB_SPORT_CARDIO_TRAINING; }
            else if (custSport == CU_ROWER) { sport = Activity.SPORT_ROWING; sub = Activity.SUB_SPORT_INDOOR_ROWING; }
            else if (custSport == CU_RUN) { sport = Activity.SPORT_RUNNING; sub = Activity.SUB_SPORT_GENERIC; }
            else if (custSport == CU_WALK) { sport = Activity.SPORT_WALKING; sub = Activity.SUB_SPORT_GENERIC; }
        } else if (proto == PROTO_FRC) {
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

        var name = WatchUi.loadResource(Rez.Strings.SessionName) as String;
        var s = ActivityRecording.createSession({:name => name, :sport => sport, :subSport => sub});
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
        if (physio) {
            _fSpo2 = s.createField("spo2", FIELD_SPO2, FitContributor.DATA_TYPE_UINT8,
                {:mesgType => FitContributor.MESG_TYPE_RECORD, :units => "%"});
            _fSpo2Min = s.createField("spo2_min", FIELD_SPO2_MIN, FitContributor.DATA_TYPE_UINT8,
                {:mesgType => FitContributor.MESG_TYPE_SESSION, :units => "%"});
            _fRmssdPrep = s.createField("rmssd_prep", FIELD_RMSSD_PREP, FitContributor.DATA_TYPE_UINT16,
                {:mesgType => FitContributor.MESG_TYPE_SESSION, :units => "ms"});
            _fRmssdHold = s.createField("rmssd_hold", FIELD_RMSSD_HOLD, FitContributor.DATA_TYPE_UINT16,
                {:mesgType => FitContributor.MESG_TYPE_LAP, :units => "ms"});
            _fResp = s.createField("resp_rate", FIELD_RESP, FitContributor.DATA_TYPE_UINT8,
                {:mesgType => FitContributor.MESG_TYPE_RECORD, :units => "brpm"});
            _fRespPrep = s.createField("resp_prep", FIELD_RESP_PREP, FitContributor.DATA_TYPE_UINT8,
                {:mesgType => FitContributor.MESG_TYPE_SESSION, :units => "brpm"});
        }
        resetLapFields();
        (_fPhase as FitContributor.Field).setData(PHASE_VENT);
        s.start();
        _session = s;
    }

    function onPosition(info as Position.Info) as Void {}

    //! Valeur 1 Hz (> 0 uniquement : sans mesure, le champ garde sa valeur invalide / précédente).
    function setSpo2(v as Number) as Void {
        if (_fSpo2 != null && v > 0) { _fSpo2.setData(v); }
    }

    function setResp(v as Number) as Void {
        if (_fResp != null && v > 0) { _fResp.setData(v); }
    }

    //! Métriques de séance (0 = non mesuré, champ laissé invalide). À appeler avant finish().
    function setSessionMetrics(spo2Min as Number, rmssdPrep as Number, respPrep as Number) as Void {
        if (_fSpo2Min != null && spo2Min > 0) { _fSpo2Min.setData(spo2Min); }
        if (_fRmssdPrep != null && rmssdPrep > 0) { _fRmssdPrep.setData(rmssdPrep > 65535 ? 65535 : rmssdPrep); }
        if (_fRespPrep != null && respPrep > 0) { _fRespPrep.setData(respPrep); }
    }

    function setPhase(code as Number) as Void {
        if (_fPhase != null) { _fPhase.setData(code); }
    }

    //! Clôture le lap du bloc d'apnée avec ses métriques.
    function lap(contractions as Number, drop as Number, ratio as Float, steps as Number,
                 rmssd as Number) as Void {
        var s = _session;
        if (s == null) { return; }
        (_fContr as FitContributor.Field).setData(contractions > 255 ? 255 : contractions);
        (_fBrady as FitContributor.Field).setData(drop);
        (_fRatio as FitContributor.Field).setData(ratio);
        (_fSteps as FitContributor.Field).setData(steps > 65535 ? 65535 : steps);
        if (_fRmssdHold != null) { _fRmssdHold.setData(rmssd > 65535 ? 65535 : rmssd); }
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
        _fSpo2 = null; _fSpo2Min = null;
        _fRmssdPrep = null; _fRmssdHold = null; _fResp = null; _fRespPrep = null;
    }
}
