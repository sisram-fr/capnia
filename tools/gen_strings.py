#!/usr/bin/env python3
"""Source unique des textes Capnia (EN / FR / IT).

Génère :
  resources/strings/strings.xml        (anglais = langue par défaut)
  resources-fre/strings/strings.xml
  resources-ita/strings/strings.xml
  source/Texts.mc                      (constantes d'index + chargement au démarrage)

Usage : python tools/gen_strings.py
"""
from pathlib import Path
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parent.parent

# (id, en, fr, it) -- l'ordre de chaque groupe définit les index utilisés dans le code.
APP = [
    ("AppName", "Capnia", "Capnia", "Capnia"),
    # Nom de l'activité dans Garmin Connect (SDK : 15 caractères conseillés, certaines montres tronquent)
    ("SessionName", "Capnia - Apnea Training", "Capnia - Entraînement Apnée", "Capnia - Allenamento Apnea"),
    # Developer Fields FIT (Garmin Connect)
    ("fitPhaseTitle", "Capnia phase", "Phase Capnia", "Fase Capnia"),
    ("fitPhaseLabel", "Phase", "Phase", "Fase"),
    ("fitPhaseUnit", "0V 1E 2S 3R", "0V 1C 2L 3R", "0V 1C 2L 3R"),
    ("fitContrLabel", "Contractions", "Contractions", "Contrazioni"),
    ("fitContrUnit", "c", "c", "c"),
    ("fitBradyLabel", "Bradycardia", "Bradycardie", "Bradicardia"),
    ("fitBradyUnit", "bpm", "bpm", "bpm"),
    ("fitRatioLabel", "Struggle ratio", "Ratio lutte", "Rapporto lotta"),
    ("fitRatioUnit", "%", "%", "%"),
    ("fitStepsLabel", "Apnea steps", "Pas en apnée", "Passi in apnea"),
    ("fitStepsUnit", "steps", "pas", "passi"),
    ("fitSpo2Title", "SpO2 (wrist)", "SpO2 (poignet)", "SpO2 (polso)"),
    ("fitSpo2Label", "SpO2", "SpO2", "SpO2"),
    ("fitSpo2Unit", "%", "%", "%"),
    ("fitSpo2MinLabel", "Min SpO2", "SpO2 min", "SpO2 min"),
    ("fitMsUnit", "ms", "ms", "ms"),
    ("fitRmssdPrepLabel", "Prep HRV (RMSSD)", "VFC prépa (RMSSD)", "HRV prep (RMSSD)"),
    ("fitRmssdHoldLabel", "Hold HRV (RMSSD)", "VFC apnée (RMSSD)", "HRV apnea (RMSSD)"),
    ("fitRespTitle", "Respiration rate", "Fréquence respiratoire", "Frequenza respiratoria"),
    ("fitRespLabel", "Resp. rate", "Fréq. resp.", "Freq. resp."),
    ("fitRespUnit", "brpm", "resp/min", "resp/min"),
    ("fitRespPrepLabel", "Prep resp. rate", "Fréq. resp. prépa", "Freq. resp. prep"),
]

# Textes divers -> constantes T_*
MISC = [
    ("PhVent", "VENTILATION", "VENTILATION", "VENTILAZIONE"),
    ("PhEasy", "EASY HOLD", "APNÉE CALME", "APNEA CALMA"),
    ("PhStruggle", "STRUGGLE", "LUTTE", "LOTTA"),
    ("PhRecov", "RECOVERY", "RÉCUPÉRATION", "RECUPERO"),
    ("PhSummary", "SUMMARY", "RÉSUMÉ", "RIEPILOGO"),
    ("Pause", "PAUSE", "PAUSE", "PAUSA"),
    ("Protocols", "Protocols", "Protocoles", "Protocolli"),
    ("DryOnly", "Dry training only", "Entraînement à sec", "Solo a secco"),
    ("NeverAlone", "Never alone in water", "Jamais seul dans l'eau", "Mai da solo in acqua"),
    ("Running", "Running", "Course à pied", "Corsa"),
    ("RunningSub", "& lung capacity", "& capacité pulmonaire", "& capacità polmonare"),
    ("StartItem", "> Start", "> Démarrer", "> Avvia"),
    ("Resume", "Resume", "Reprendre", "Riprendi"),
    ("Finish", "Finish", "Terminer", "Termina"),
    ("SaveFit", "Save FIT", "Sauver FIT", "Salva FIT"),
    ("Discard", "Discard", "Abandonner", "Annulla"),
    ("DeleteSub", "Delete", "Supprimer", "Elimina"),
    ("Inhale", "INHALE 4", "INSPIRE 4", "INSPIRA 4"),
    ("Exhale", "EXHALE 4", "EXPIRE 4", "ESPIRA 4"),
    ("UnitSteps", "steps", "pas", "passi"),
    ("UnitSpm", "spm", "ppm", "ppm"),
    ("Yes", "Yes", "Oui", "Sì"),
    ("No", "No", "Non", "No"),
    ("Accel", "Accelerometer", "Accéléromètre", "Accelerometro"),
    ("Cadence", "Cadence", "Cadence", "Cadenza"),
    ("HrStopBreathe", "HR STOP! BREATHE", "STOP FC ! RESPIRE", "STOP FC! RESPIRA"),
    ("Breathe", "BREATHE", "RESPIRE", "RESPIRA"),
    ("LapHint", "LAP = contraction", "LAP = contraction", "LAP = contrazione"),
    ("Hr", "HR", "FC", "FC"),
    ("NoBlock", "No hold", "Aucun bloc", "Nessuna apnea"),
    ("StartMenu", "START: menu", "START : menu", "START: menu"),
    ("Blocks", "Holds", "Blocs", "Apnee"),
    ("Max", "Max", "Max", "Max"),
    ("Contractions", "Contractions", "Contractions", "Contrazioni"),
    ("BradyMax", "Brady max", "Brady max", "Bradi max"),
    ("StruggleAvg", "Struggle avg", "Lutte moy.", "Lotta media"),
    ("Struggle", "Struggle", "Lutte", "Lotta"),
    ("ApneaSteps", "Apnea steps", "Pas apnée", "Passi apnea"),
    ("Block", "HOLD", "BLOC", "APNEA"),
    ("HrStop", "HR STOP", "STOP FC", "STOP FC"),
    ("Total", "Total", "Total", "Totale"),
    ("Easy", "Easy", "Calme", "Calma"),
    ("Steps", "Steps", "Pas", "Passi"),
    ("Brady", "Brady", "Brady", "Bradi"),
    ("Spo2Min", "SpO2 min", "SpO2 min", "SpO2 min"),
    ("Physio", "PHYSIO", "PHYSIO", "FISIO"),
    ("HrvPrep", "HRV prep", "VFC prépa", "HRV prep"),
    ("HrvBase", "7-session avg", "moy. 7 séances", "media 7 sess."),
    ("HrvHold", "HRV hold", "VFC apnée", "HRV apnea"),
    ("RespPrep", "Resp. prep", "Resp. prépa", "Resp. prep"),
    ("History", "History", "Historique", "Storico"),
    ("HistorySub", "Records & sessions", "Records & séances", "Record & sessioni"),
    ("NoHistory", "No session yet", "Aucune séance", "Nessuna sessione"),
    ("TapHint", "TAP = contraction", "TAP = contraction", "TAP = contrazione"),
    ("Off", "Off", "Non", "No"),
    # Sports de la séance personnalisée (ordre = CU_* de ProtocolEngine)
    ("SpStatic", "Static", "Statique", "Statica"),
    ("SpBike", "Bike", "Vélo", "Bici"),
    ("SpMachine", "Cardio machine", "Machine cardio", "Macchina cardio"),
    ("SpRower", "Rower", "Rameur", "Vogatore"),
    ("SpRun", "Run", "Course", "Corsa"),
    ("SpWalk", "Walk", "Marche", "Camminata"),
]

# Libellés de segments -> index LBL_* de ProtocolEngine (ordre impératif)
LABELS = [
    ("LblPrep", "PREPARATION", "PRÉPARATION", "PREPARAZIONE"),
    ("LblRest", "REST", "REPOS", "RIPOSO"),
    ("LblCo2", "CO2 TABLE", "TABLE CO2", "TABELLA CO2"),
    ("LblO2", "O2 TABLE", "TABLE O2", "TABELLA O2"),
    ("LblMax", "MAX HOLD", "MAX HOLD", "APNEA MAX"),
    ("LblHook", "HOOK BREATHS", "ACCROCHE", "RESP. RECUPERO"),
    ("LblWalk", "WALK", "MARCHE", "CAMMINATA"),
    ("LblFrc", "FRC APNEA", "APNÉE FRC", "APNEA FRC"),
    ("LblEf", "BASE RUN Z2", "FOOTING EF", "CORSA AEROBICA"),
    ("LblWarm", "WARM-UP", "ÉCHAUFFEMENT", "RISCALDAMENTO"),
    ("LblEffort", "200m 4:4", "200m 4:4", "200m 4:4"),
    ("LblNasal", "NASAL JOG", "TROT NASAL", "CORSA NASALE"),
    ("LblCool", "COOL-DOWN", "RETOUR CALME", "DEFATICAMENTO"),
    ("LblEasyRun", "EASY JOG", "FOOTING SOUPLE", "CORSA LENTA"),
    ("LblWalkDeep", "SLOW WALK", "MARCHE LENTE", "CAMMINATA LENTA"),
    ("LblBreathing", "BREATHING", "RESPIRATION", "RESPIRAZIONE"),
    ("LblHold", "APNEA", "APNÉE", "APNEA"),
]

# Noms de paramètres -> index P_* (ordre impératif)
PARAMS = [
    ("PHold", "Hold", "Apnée", "Apnea"),
    ("PRest0", "Initial rest", "Repos initial", "Recupero iniziale"),
    ("PRestDec", "Rest -", "Repos -", "Recupero -"),
    ("PRounds", "Rounds", "Séries", "Serie"),
    ("PRest", "Rest", "Repos", "Recupero"),
    ("PHold0", "Initial hold", "Apnée initiale", "Apnea iniziale"),
    ("PHoldInc", "Hold +", "Apnée +", "Apnea +"),
    ("PRounds2", "Rounds", "Séries", "Serie"),
    ("PPrep", "Preparation", "Préparation", "Preparazione"),
    ("PWalk", "Walk steps", "Pas marche", "Passi cammino"),
    ("PHoldSteps", "Hold steps", "Pas apnée", "Passi apnea"),
    ("PReps", "Reps", "Répétitions", "Ripetizioni"),
    ("PHrCap", "HR cut-off", "Disjoncteur FC", "Soglia stop FC"),
    ("PRun2Reps", "200m reps", "Séries 200m", "Serie 200m"),
    ("PRun3Reps", "Reps", "Répétitions", "Ripetizioni"),
    ("PEfHr", "Z2 max HR", "FC max EF", "FC max aerobica"),
    ("PCadMin", "Min cadence", "Cadence min", "Cadenza min"),
    ("PStepSrc", "Step source", "Source pas", "Fonte passi"),
    ("PSound", "Sounds", "Sons", "Suoni"),
    ("PCuSport", "Sport", "Sport", "Sport"),
    ("PCuWarm", "Warm-up", "Échauffement", "Riscaldamento"),
    ("PCuReps", "Reps", "Répétitions", "Ripetizioni"),
    ("PCuBreath", "Breathing", "Respiration", "Respirazione"),
    ("PCuHold", "Hold", "Apnée", "Apnea"),
    ("PCuCool", "Cool-down", "Retour au calme", "Defaticamento"),
]

# Protocoles -> index PROTO_* (ordre impératif)
PROTO_NAMES = [
    ("NCo2", "CO2 Table", "Table CO2", "Tabella CO2"),
    ("NO2", "O2 Table", "Table O2", "Tabella O2"),
    ("NMax", "Max Hold", "Max Hold", "Apnea Max"),
    ("NFrc", "FRC Dynamic", "Dynamique FRC", "Dinamica FRC"),
    ("NRun1", "S1 Cadence Z2", "S1 Cadence EF", "S1 Cadenza Z2"),
    ("NRun2", "S2 Hypovent.", "S2 Hypoventil.", "S2 Ipoventil."),
    ("NRun3", "S3 FRC run", "S3 FRC footing", "S3 FRC corsa"),
    ("NCustom", "Custom", "Personnalisé", "Personalizzato"),
]
PROTO_DESCS = [
    ("DCo2", "Decreasing rest", "Repos dégressif", "Recupero decresc."),
    ("DO2", "Increasing hold", "Apnée progressive", "Apnea progressiva"),
    ("DMax", "PB + contractions", "PB + contractions", "PB + contrazioni"),
    ("DFrc", "Walking apneas", "Walking apneas", "Apnee camminando"),
    ("DRun1", "40 min, 168-172 spm", "40 min, 168-172", "40 min, 168-172"),
    ("DRun2", "6-8 x 200m 4:4", "6-8 x 200m 4:4", "6-8 x 200m 4:4"),
    ("DRun3", "10 x 25 steps", "10 x 25 pas", "10 x 25 passi"),
    ("DCustom", "Bike, machine...", "Vélo, machine...", "Bici, macchine..."),
]

GROUPS = [APP, MISC, LABELS, PARAMS, PROTO_NAMES, PROTO_DESCS]
LANGS = [("resources", 1), ("resources-fre", 2), ("resources-ita", 3)]


def write_xml(folder: str, col: int) -> None:
    lines = ["<strings>"]
    for group in GROUPS:
        for row in group:
            lines.append(f'    <string id="{row[0]}">{escape(row[col])}</string>')
    lines.append("</strings>\n")
    out = ROOT / folder / "strings" / "strings.xml"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text("\n".join(lines), encoding="utf-8")


def const_name(rid: str) -> str:
    out = ""
    for i, ch in enumerate(rid):
        if ch.isupper() and i > 0 and not rid[i - 1].isupper():
            out += "_"
        out += ch.upper()
    return "T_" + out


def ids(group) -> str:
    return ", ".join(f"Rez.Strings.{r[0]}" for r in group)


def write_mc() -> None:
    consts = "\n".join(f"const {const_name(r[0])} = {i};" for i, r in enumerate(MISC))
    mc = f"""// GÉNÉRÉ par tools/gen_strings.py -- ne pas éditer à la main.
import Toybox.Lang;
import Toybox.WatchUi;

{consts}

//! Textes divers localisés, chargés une fois au démarrage.
var gTxt as Array<String> = [] as Array<String>;

function tx(i as Number) as String {{
    return gTxt[i];
}}

function loadTexts() as Void {{
    gTxt = loadStringIds([{ids(MISC)}]);
}}

function loadLabelTexts() as Array<String> {{
    return loadStringIds([{ids(LABELS)}]);
}}

function loadParamTexts() as Array<String> {{
    return loadStringIds([{ids(PARAMS)}]);
}}

function loadProtoNameTexts() as Array<String> {{
    return loadStringIds([{ids(PROTO_NAMES)}]);
}}

function loadProtoDescTexts() as Array<String> {{
    return loadStringIds([{ids(PROTO_DESCS)}]);
}}

function loadStringIds(list as Array<ResourceId>) as Array<String> {{
    var out = new Array<String>[list.size()];
    for (var i = 0; i < list.size(); i++) {{
        out[i] = WatchUi.loadResource(list[i]) as String;
    }}
    return out;
}}
"""
    (ROOT / "source" / "Texts.mc").write_text(mc, encoding="utf-8")


if __name__ == "__main__":
    for folder, col in LANGS:
        write_xml(folder, col)
    write_mc()
    print("strings + Texts.mc generated")
