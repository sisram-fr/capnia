#!/usr/bin/env python3
"""Captures du Connect IQ Store (store/raw/<lang>_*.png, 454 x 454) depuis le simulateur.

Lance le build démo (demo/DemoDriver.mc) dans le simulateur pour chaque langue et
déclenche « File > Save Screen Capture » aux instants des scènes, en pilotant le menu
natif du simulateur (WM_COMMAND). Windows uniquement.

Prérequis : simulateur ouvert, build démo compilé :
  monkeyc -f "monkey.jungle;demo.jungle" -d fenix847mm -o bin/demo-f8.prg -y .keys/developer_key.der
Usage : python tools/store_shots.py   puis   python tools/gen_assets.py
"""
import ctypes
import ctypes.wintypes as W
import os
import subprocess
import sys
import time
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / "store" / "raw"
PRG = ROOT / "bin" / "demo-f8.prg"
DEVICE = "fenix847mm"

u = ctypes.windll.user32
WM_COMMAND, WM_SETTEXT = 0x111, 0x000C
CMD_CAPTURE, CMD_KILL_APP = 5003, 6005
LANGS = {"en": 6064, "fr": 6066, "it": 6071}     # Settings > Language

# (secondes depuis le lancement de l'app, nom) -- calé sur les scènes de DemoDriver
SCENES = [
    (5, "7_menu"),
    (12, "1_ventilation"),
    (19, "2_easy_hold"),
    (31, "3_struggle"),
    (37, "4_recovery"),
    (49, "5_hold_summary"),
    (60, "6_frc_walking_apnea"),
]


def _enum(callback) -> None:
    proto = ctypes.WINFUNCTYPE(W.BOOL, W.HWND, W.LPARAM)
    u.EnumWindows(proto(lambda h, _l: callback(h) or True), 0)


def _text(h) -> str:
    b = ctypes.create_unicode_buffer(512)
    u.GetWindowTextW(h, b, 512)
    return b.value


def _cls(h) -> str:
    b = ctypes.create_unicode_buffer(256)
    u.GetClassNameW(h, b, 256)
    return b.value


def simulator() -> int:
    found = []
    _enum(lambda h: found.append(h) if u.IsWindowVisible(h) and _text(h).startswith("CIQ Simulator") else None)
    if not found:
        sys.exit("simulateur introuvable : lancez-le d'abord")
    return found[0]


def command(cid: int) -> None:
    u.PostMessageW(simulator(), WM_COMMAND, cid, 0)


def _dialog() -> int | None:
    pid = W.DWORD()
    u.GetWindowThreadProcessId(simulator(), ctypes.byref(pid))
    found = []

    def check(h):
        p = W.DWORD()
        u.GetWindowThreadProcessId(h, ctypes.byref(p))
        if p.value == pid.value and u.IsWindowVisible(h) and _cls(h) == "#32770":
            found.append(h)
    _enum(check)
    return found[0] if found else None


def capture(path: Path) -> None:
    """File > Save Screen Capture, chemin saisi dans la boîte d'enregistrement."""
    path.unlink(missing_ok=True)
    command(CMD_CAPTURE)
    for _ in range(50):
        d = _dialog()
        if d:
            break
        time.sleep(0.1)
    else:
        sys.exit("boîte d'enregistrement absente")
    time.sleep(0.3)
    edits = []
    proto = ctypes.WINFUNCTYPE(W.BOOL, W.HWND, W.LPARAM)
    u.EnumChildWindows(d, proto(lambda h, _l: (edits.append(h) if _cls(h) == "Edit" else None) or True), 0)
    u.SendMessageW(edits[0], WM_SETTEXT, 0, ctypes.c_wchar_p(str(path)))
    time.sleep(0.2)
    u.SendMessageW(d, WM_COMMAND, 1, 0)          # IDOK
    for _ in range(50):
        if path.exists() and path.stat().st_size > 0:
            time.sleep(0.2)
            return
        time.sleep(0.1)
    sys.exit("capture non enregistrée : " + str(path))


def is_home(path: Path) -> bool:
    """Écran d'accueil : bandeau bleu COL_VENT en haut."""
    r, g, b = Image.open(path).convert("RGB").getpixel((227, 20))
    return r < 40 and 60 < g < 110 and b > 220


def run_lang(lang: str, monkeydo: str) -> None:
    command(CMD_KILL_APP)
    time.sleep(1.5)
    command(LANGS[lang])
    time.sleep(0.5)
    proc = subprocess.Popen([monkeydo, str(PRG), DEVICE], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    home = RAW / f"{lang}_8_home.png"
    deadline = time.time() + 40
    # sans app chargée (titre « CIQ Simulator » seul), la capture n'est pas possible
    while " - " not in _text(simulator()):
        if time.time() > deadline:
            sys.exit("l'app n'a pas démarré")
        time.sleep(0.2)
    while True:                                   # t = 0 : premier écran d'accueil
        capture(home)
        if is_home(home):
            t0 = time.time() - 0.5
            break
        if time.time() > deadline:
            sys.exit("l'app n'a pas démarré")
    for at, name in SCENES:
        wait = t0 + at - time.time()
        if wait > 0:
            time.sleep(wait)
        capture(RAW / f"{lang}_{name}.png")
        print(f"  {lang}_{name}.png", flush=True)
    proc.kill()


def main() -> None:
    sdk = Path(os.environ["APPDATA"], "Garmin", "ConnectIQ", "current-sdk.cfg").read_text().strip()
    monkeydo = str(Path(sdk, "bin", "monkeydo.bat"))
    RAW.mkdir(parents=True, exist_ok=True)
    langs = sys.argv[1:] or list(LANGS)
    for lang in langs:
        print(lang, flush=True)
        run_lang(lang, monkeydo)
    command(LANGS["en"])


if __name__ == "__main__":
    main()
