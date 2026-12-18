// GÉNÉRÉ par tools/gen_strings.py -- ne pas éditer à la main.
import Toybox.Lang;
import Toybox.WatchUi;

const T_PH_VENT = 0;
const T_PH_EASY = 1;
const T_PH_STRUGGLE = 2;
const T_PH_RECOV = 3;
const T_PH_SUMMARY = 4;
const T_PAUSE = 5;
const T_PROTOCOLS = 6;
const T_DRY_ONLY = 7;
const T_NEVER_ALONE = 8;
const T_RUNNING = 9;
const T_RUNNING_SUB = 10;
const T_START_ITEM = 11;
const T_RESUME = 12;
const T_FINISH = 13;
const T_SAVE_FIT = 14;
const T_DISCARD = 15;
const T_DELETE_SUB = 16;
const T_INHALE = 17;
const T_EXHALE = 18;
const T_UNIT_STEPS = 19;
const T_UNIT_SPM = 20;
const T_YES = 21;
const T_NO = 22;
const T_ACCEL = 23;
const T_CADENCE = 24;
const T_HR_STOP_BREATHE = 25;
const T_BREATHE = 26;
const T_LAP_HINT = 27;
const T_HR = 28;
const T_NO_BLOCK = 29;
const T_START_MENU = 30;
const T_BLOCKS = 31;
const T_MAX = 32;
const T_CONTRACTIONS = 33;
const T_BRADY_MAX = 34;
const T_STRUGGLE_AVG = 35;
const T_STRUGGLE = 36;
const T_APNEA_STEPS = 37;
const T_BLOCK = 38;
const T_HR_STOP = 39;
const T_TOTAL = 40;
const T_EASY = 41;
const T_STEPS = 42;
const T_BRADY = 43;
const T_SPO2_MIN = 44;
const T_PHYSIO = 45;
const T_HRV_PREP = 46;
const T_HRV_BASE = 47;
const T_HRV_HOLD = 48;
const T_RESP_PREP = 49;
const T_HISTORY = 50;
const T_HISTORY_SUB = 51;
const T_NO_HISTORY = 52;
const T_TAP_HINT = 53;
const T_OFF = 54;
const T_SP_STATIC = 55;
const T_SP_BIKE = 56;
const T_SP_MACHINE = 57;
const T_SP_ROWER = 58;
const T_SP_RUN = 59;
const T_SP_WALK = 60;

//! Textes divers localisés, chargés une fois au démarrage.
var gTxt as Array<String> = [] as Array<String>;

function tx(i as Number) as String {
    return gTxt[i];
}

function loadTexts() as Void {
    gTxt = loadStringIds([Rez.Strings.PhVent, Rez.Strings.PhEasy, Rez.Strings.PhStruggle, Rez.Strings.PhRecov, Rez.Strings.PhSummary, Rez.Strings.Pause, Rez.Strings.Protocols, Rez.Strings.DryOnly, Rez.Strings.NeverAlone, Rez.Strings.Running, Rez.Strings.RunningSub, Rez.Strings.StartItem, Rez.Strings.Resume, Rez.Strings.Finish, Rez.Strings.SaveFit, Rez.Strings.Discard, Rez.Strings.DeleteSub, Rez.Strings.Inhale, Rez.Strings.Exhale, Rez.Strings.UnitSteps, Rez.Strings.UnitSpm, Rez.Strings.Yes, Rez.Strings.No, Rez.Strings.Accel, Rez.Strings.Cadence, Rez.Strings.HrStopBreathe, Rez.Strings.Breathe, Rez.Strings.LapHint, Rez.Strings.Hr, Rez.Strings.NoBlock, Rez.Strings.StartMenu, Rez.Strings.Blocks, Rez.Strings.Max, Rez.Strings.Contractions, Rez.Strings.BradyMax, Rez.Strings.StruggleAvg, Rez.Strings.Struggle, Rez.Strings.ApneaSteps, Rez.Strings.Block, Rez.Strings.HrStop, Rez.Strings.Total, Rez.Strings.Easy, Rez.Strings.Steps, Rez.Strings.Brady, Rez.Strings.Spo2Min, Rez.Strings.Physio, Rez.Strings.HrvPrep, Rez.Strings.HrvBase, Rez.Strings.HrvHold, Rez.Strings.RespPrep, Rez.Strings.History, Rez.Strings.HistorySub, Rez.Strings.NoHistory, Rez.Strings.TapHint, Rez.Strings.Off, Rez.Strings.SpStatic, Rez.Strings.SpBike, Rez.Strings.SpMachine, Rez.Strings.SpRower, Rez.Strings.SpRun, Rez.Strings.SpWalk]);
}

function loadLabelTexts() as Array<String> {
    return loadStringIds([Rez.Strings.LblPrep, Rez.Strings.LblRest, Rez.Strings.LblCo2, Rez.Strings.LblO2, Rez.Strings.LblMax, Rez.Strings.LblHook, Rez.Strings.LblWalk, Rez.Strings.LblFrc, Rez.Strings.LblEf, Rez.Strings.LblWarm, Rez.Strings.LblEffort, Rez.Strings.LblNasal, Rez.Strings.LblCool, Rez.Strings.LblEasyRun, Rez.Strings.LblWalkDeep, Rez.Strings.LblBreathing, Rez.Strings.LblHold]);
}

function loadParamTexts() as Array<String> {
    return loadStringIds([Rez.Strings.PHold, Rez.Strings.PRest0, Rez.Strings.PRestDec, Rez.Strings.PRounds, Rez.Strings.PRest, Rez.Strings.PHold0, Rez.Strings.PHoldInc, Rez.Strings.PRounds2, Rez.Strings.PPrep, Rez.Strings.PWalk, Rez.Strings.PHoldSteps, Rez.Strings.PReps, Rez.Strings.PHrCap, Rez.Strings.PRun2Reps, Rez.Strings.PRun3Reps, Rez.Strings.PEfHr, Rez.Strings.PCadMin, Rez.Strings.PStepSrc, Rez.Strings.PSound, Rez.Strings.PCuSport, Rez.Strings.PCuWarm, Rez.Strings.PCuReps, Rez.Strings.PCuBreath, Rez.Strings.PCuHold, Rez.Strings.PCuCool]);
}

function loadProtoNameTexts() as Array<String> {
    return loadStringIds([Rez.Strings.NCo2, Rez.Strings.NO2, Rez.Strings.NMax, Rez.Strings.NFrc, Rez.Strings.NRun1, Rez.Strings.NRun2, Rez.Strings.NRun3, Rez.Strings.NCustom]);
}

function loadProtoDescTexts() as Array<String> {
    return loadStringIds([Rez.Strings.DCo2, Rez.Strings.DO2, Rez.Strings.DMax, Rez.Strings.DFrc, Rez.Strings.DRun1, Rez.Strings.DRun2, Rez.Strings.DRun3, Rez.Strings.DCustom]);
}

function loadStringIds(list as Array<ResourceId>) as Array<String> {
    var out = new Array<String>[list.size()];
    for (var i = 0; i < list.size(); i++) {
        out[i] = WatchUi.loadResource(list[i]) as String;
    }
    return out;
}
