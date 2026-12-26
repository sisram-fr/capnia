# Capnia — Connect IQ Device App

[![CI](https://github.com/sisram-fr/capnia/actions/workflows/ci.yml/badge.svg)](https://github.com/sisram-fr/capnia/actions/workflows/ci.yml)

Tolérance hypercapnique, tables CO2/O2, analyse des contractions, apnées dynamiques FRC
et séances running. Monkey C, `minApiLevel` 3.3.0, testé avec le SDK 9.3.0.

> Entraînement **à sec uniquement**. Jamais d'apnée seul dans l'eau.

## Build

```sh
SDK="$APPDATA/Garmin/ConnectIQ/Sdks/connectiq-sdk-win-9.3.0-2026-10-20-95888f262"
"$SDK/bin/monkeyc.bat" -f monkey.jungle -d fenix7 -o bin/capnia-fenix7.prg -y .keys/developer_key.der -l 3
"$SDK/bin/connectiq.bat" &                       # simulateur
"$SDK/bin/monkeydo.bat" bin/capnia-fenix7.prg fenix7
# Package store : monkeyc -e -r -O 2 -f monkey.jungle -o bin/capnia.iq -y .keys/developer_key.der
```

`.keys/developer_key.der` a été généré localement (RSA 4096, PKCS#8 DER). **Gardez-le** :
il signe toutes les futures mises à jour sur le Connect IQ Store.

Cibles (89 identifiants, liste complète dans `manifest.xml`) :
- **fēnix** 5 Plus / 5S Plus / 5X Plus · 6 Pro / 6S Pro / 6X Pro · 7 / 7S / 7X (+ Pro, Pro sans Wi-Fi) ·
  8 43 / 47 mm, 8 Pro, 8 Solar 47 / 51 mm · 9 43 / 47 mm, 9 Pro 43 / 47 / 51 mm, 9 Pro Solar 47 / 51 mm · fēnix E
- **epix** (Gen 2), epix Pro 42 / 47 / 51 mm · **Enduro** 3 / 4 · **MARQ** Gen 1 (toute la gamme), Gen 2, Gen 3
- **Descent** G1, G2, Mk2, Mk2S, Mk3 43 / 51 mm · **D2** Mach 1, Mach 2, Mach 2 Pro, Air X10
- **Forerunner** 165 / 165 Music, 170 / 170 Music, 245 Music, 255 / 255 Music / 255S / 255S Music, 265 / 265S,
  570 42 / 47 mm, 70, 745, 945 / 945 LTE, 955, 965, 970
- **Venu** (1re gén.), 2 / 2 Plus / 2S, 3 / 3S, 4 41 / 45 mm · **vívoactive** 4 / 4S, 5, 6
- **Instinct** 3 AMOLED 45 / 50 mm, Crossover AMOLED

`minApiLevel` 3.3.0 (Forerunner 945, Venu, vívoactive 4 : CIQ 3.3.1 ; fēnix 5 Plus : 3.3.3).
Icônes de lancement : `icons/<taille>` (30 à 70 px), taille de chaque montre lue dans le SDK.
RAM mesurée en simulateur : 46 Ko (Mk3), 55 Ko sur 92 Ko dispo (G1), 57 Ko (Mk2).

Descent G1 : écran monochrome + sous-écran circulaire → rendu dédié (bandeau blanc/texte noir,
n° de bloc dans le sous-écran, libellés tronqués au layout), sélectionné à la compilation
par les annotations `:mono` / `:color` (voir `monkey.jungle`).

## Langues (EN / FR / IT)

Tous les textes viennent de `tools/gen_strings.py` (table unique EN/FR/IT) qui génère
`resources*/strings/strings.xml` et `source/Texts.mc`. Pour modifier un texte :
éditer la table puis `python tools/gen_strings.py`. Anglais = langue par défaut.

## Store

| Fichier | Usage |
|---|---|
| `store/capnia-1.0.0.iq` | paquet à téléverser (`monkeyc -e -r -O 2 -f monkey.jungle -o store/capnia-1.0.0.iq -y .keys/developer_key.der`) |
| `store/icon_500.png` | icône store |
| `store/hero_1440x720_{en,fr,it}.png` | bannière (hero) par langue |
| `store/screenshots/{en,fr,it}_*.png` | 8 captures par langue (fēnix 8, 454 px) |
| `store/listing_{en,fr,it}.md` | nom, accroche, description, nouveautés, mots-clés, justification des permissions |

Régénérer les visuels : `python tools/gen_assets.py` (icônes de lancement `icons/<taille>/`
dérivées de `logo.jpg`, icône store, hero, détourage des captures de `store/raw/`).

Les captures viennent du vrai rendu de l'app : build « démo » (`demo/DemoDriver.mc`,
`monkeyc -f "monkey.jungle;demo.jungle" ...`) qui enchaîne les écrans avec une FC synthétique.
Ce code est exclu du build de prod par annotation (`:demo` / `:nodemo`).
Captures automatiques (simulateur ouvert, Windows) : compiler le build démo pour `fenix847mm`
vers `bin/demo-f8.prg`, puis `python tools/store_shots.py [en fr it]` (pilote la langue et
« Save Screen Capture » du simulateur) et `python tools/gen_assets.py`. Ne rien lancer d'autre
dans le simulateur pendant les ~70 s par langue.

## Tests

```sh
pwsh tools/run_tests.ps1            # build --unit-test + exécution dans le simulateur ; exit 0 = vert
pwsh tools/run_tests.ps1 -Device descentg1
```

45 tests (`test/`, compilés uniquement via `test.jungle`, annotés `(:test)`, absents du build de prod) :

- **Unitaires** (`UnitTests.mc`) : `fmtTime`, séquences de tous les protocoles (CO2 dégressif + plancher,
  O2 progressif, Max, FRC, S1/S2/S3, Perso, capacité max 40 segments), édition/chargement des paramètres
  (valeurs invalides rejetées, réglages et historique des versions antérieures repris), ratio de lutte, contractions/min, intervalles inter-spasmes,
  bradycardie, ring buffers, podomètre (170 ppm, période réfractaire, immobilité, repli cadence).
- **Bout en bout** (`MachineTests.mc`) : séances complètes jouées sur une horloge simulée via le
  banc `Rig` (`Fakes.mc` : `FakeClock`, `FakeSensors`, `FakeHaptics`, `FakeSession`, `FakeSteps`).
  Vérifie transitions d'état au ms près, séquence haptique (préavis T-30/T-20/T-10 et T-5..T-1 avant l'apnée,
  T-3..T-1 en fin d'apnée, T-0, T+15 s), contraction au tap écran, disjoncteur FC de la séance Perso, phases et laps
  FIT, analyse des contractions, accroche non sautable, LAP sans effet sur le dernier segment,
  disjoncteur FC (165 = pas d'arrêt, 166 = arrêt), pause/reprise sans dérive ni pas comptés,
  abandon, pré-apnée S2 à la foulée mesurée, alertes S1 limitées à 1 / 10 s, sauvegarde à l'arrêt.

Testabilité : l'automate reçoit une `Clock` et une `SensorSource` (`source/Platform.mc`) et
`autoTimers = false` coupe les `Timer` système ; en prod ce sont `System.getTimer()` et
`Activity`/`Sensor`, sans changement de comportement.

## Commandes

| Bouton | IDLE | Ventilation | Apnée (easy / struggle) | Récupération | Récap |
|---|---|---|---|---|---|
| START | menu protocoles | pause (Reprendre / Terminer / Abandonner) | **fin d'apnée** (respirer) | pause | retour IDLE |
| BACK/LAP | quitter | passer la phase (sauf dernier segment) | **contraction** (1ʳᵉ ⇒ STRUGGLE) | ignoré (sécurité) | quitter |
| UP/DOWN | — | — | — | — | pages : synthèse / bloc n |

Sur les Fenix/Forerunner le bouton LAP **est** le bouton BACK (`KEY_ESC`) : il est intercepté
pendant toute la séance pour qu'aucun appui yeux fermés ne quitte l'app. Les taps écran sont
ignorés en séance.

## Architecture

```
source/
├── CapniaApp.mc            entrée ; instancie une fois tous les singletons
├── CapniaModel.mc          données de séance, ring buffers, résultats par bloc, cache texte
├── CapniaView.mc           rendu 20/55/25 %, sparkline FC 60 s, glyphe Δ dessiné
├── CapniaDelegate.mc       entrées + menus (protocole, paramètres, pause, historique)
├── CapniaStateMachine.mc   6 états, transitions, sécurité, métronome 4:4
├── ProtocolEngine.mc       protocoles -> séquence de segments (tableaux parallèles)
├── History.mc            records par protocole + ligne de base VFC (Storage)
├── SessionManager.mc       ActivityRecording + 11 Developer Fields (dont SpO2, VFC, resp.)
├── HapticManager.mc        patterns de vibration / tons pré-alloués
└── StepCounter.mc          (ajout) podomètre accéléromètre 25 Hz + repli cadence
```

**Segments.** Chaque protocole est compilé en ≤ 40 segments `{kind, endType, target, label,
flags, aux}` stockés dans des `Array<Number>` pré-alloués. `kind` mappe sur l'état
(VENT → `STATE_VENTILATION`, HOLD → `STATE_RETENTION_EASY/STRUGGLE`, RECOV →
`STATE_RECOVERY_BREATH`), `endType` = temps / pas / distance / manuel.

**Temps.** Aucune accumulation de ticks : toute durée vaut `System.getTimer() - référence`.
Le timer à 250 ms ne fait que réveiller l'évaluation ; la pause décale les références.

**Mémoire.** Conteneurs alloués au démarrage ; état en primitives. `onUpdate()` n'alloue
rien : il lit des chaînes que l'automate reformate **uniquement quand la valeur affichée
change** (≤ 1 Hz). Limite connue : `Activity.getActivityInfo()` (1 Hz) et les tableaux du
callback accéléromètre sont alloués par le firmware, pas par l'app.

## Choix d'interprétation du PRD

- **Tables** : `rest[i]` précède `hold[i]`. Les 15 s d'accroche (`STATE_RECOVERY_BREATH`)
  sont **incluses** dans le repos suivant : CO2 2:00→0:30 = prépa 2:00, puis
  15 s accroche + 1:30 ventilation, etc. Repos minimum 20 s.
- **Haptique** : T-3/T-2/T-1 courtes, T-0 longue ; début d'apnée FRC = double courte
  (« expire ») ; fin d'apnée = longue ; **T+15 s de récupération = vibration continue 3 s**.
- **Contractions** : le 1ᵉʳ LAP compte comme contraction n°1 et fige `T_facile`.
  Fréquence = contractions / `T_lutte` × 60. Raccourcissement des intervalles = moyenne
  des 3 premiers vs 3 derniers intervalles (page bloc du récap).
- **Disjoncteur FC** (FRC, S2, S3) : FC > seuil en apnée ⇒ fin du bloc (lap marqué
  « STOP FC »), vibration continue, passage en récupération — la série continue ensuite.
- **S2** : le segment 200 m se termine quand `distance restante ≤ 15 × longueur de foulée
  mesurée` ; l'apnée expiratoire dure ensuite 15 pas. Métronome 4:4 = vibration brève toutes
  les 4 foulées (période recalculée sur la cadence moyenne). Nécessite le GPS.
- **S3** : « 45 s de marche lente » = 15 s d'accroche + 30 s de respirations profondes.
- **Max Hold** couvre le mode « Contractions » (apnée libre, fin par START).
- Laps FIT : un lap clôturé à la fin de chaque apnée avec les champs 1–4 ; champ 0 au RECORD.
- Sport FIT : statique = Training/Breathing, FRC = Walking, Running = Running.

## À valider sur montre réelle

1. **Podomètre accéléromètre** : seuils (`MIN_THR` 120 mg, réfractaire 280 ms) à calibrer
   sur vos walking apneas ; repli possible via le paramètre « Source pas : Cadence ».
2. Ordre `onKey` / `onBack` du `BehaviorDelegate` selon le firmware (anti-doublon 150 ms
   en place, à confirmer qu'un appui LAP = une seule contraction).
3. Lisibilité AMOLED du bandeau coloré en plein soleil / en mode faible luminosité.
4. Affichage des Developer Fields dans Garmin Connect (nécessite une install via le Store
   ou sideload + synchro).
5. **SpO2 poignet** (tables CO2 / O2 / Max uniquement) : vérifier que `enableSensorType`
   (`SENSOR_ONBOARD_PULSE_OXIMETRY`) fournit bien une valeur pendant la séance, la cadence
   réelle de mise à jour, et que la fenêtre « apnée + 30 s » capte le creux retardé.
   Le simulateur renvoie des valeurs aléatoires : non représentatif.
6. **VFC (RMSSD)** : qualité des intervalles R-R du capteur optique au repos (une ceinture
   cardio est bien plus fiable) ; taux de rejet du filtre (plage 300-2000 ms, saut <= 25 %).
7. **Fréquence respiratoire** (`ActivityMonitor.Info.respirationRate`, API 3.3 : absente sur
   fēnix 5 Plus, la ligne disparaît simplement) : vérifier qu'elle se met à jour pendant la séance.
8. **RAM** : G1 mesuré à 69 Ko sur 92 en apnée (build démo, v1.1.0 ; 55 Ko en 1.0). À re-vérifier
   au pic (récap + menu Historique) sur montre réelle.


## License

Apache License 2.0 — see [LICENSE](LICENSE). Copyright 2026 sqidram.
The name Capnia and its logo are not covered by this license (see NOTICE.md).
See also [NOTICE.md](NOTICE.md), [THIRD-PARTY-LICENSES.md](THIRD-PARTY-LICENSES.md) and the [changelog](CHANGELOG.md).

Garmin, Connect IQ, Descent, fēnix, epix, Forerunner and the other watch names are trademarks of Garmin Ltd. or its subsidiaries. This project is independent and is not affiliated with or endorsed by Garmin.
