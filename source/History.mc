import Toybox.Application;
import Toybox.Lang;

const PROTO_COUNT = 8;
const HRV_HIST = 7;          // RMSSD de préparation des 7 dernières séances (ligne de base)
const HIST_KEY = "hist";     // [count x PROTO_COUNT, bestSec x PROTO_COUNT]
const HRV_KEY = "hrv";       // RMSSD (ms), du plus ancien au plus récent

//! Historique persistant : nombre de séances et record d'apnée par protocole,
//! ligne de base VFC (RMSSD de préparation). Stockage compact (2 tableaux de Number).
class History {

    var count as Array<Number>;
    var best as Array<Number>;       // meilleure apnée (s) par protocole
    var hrv as Array<Number>;

    function initialize() {
        count = new Array<Number>[PROTO_COUNT];
        best = new Array<Number>[PROTO_COUNT];
        for (var i = 0; i < PROTO_COUNT; i++) { count[i] = 0; best[i] = 0; }
        hrv = [] as Array<Number>;
    }

    function load() as Void {
        var h = Application.Storage.getValue(HIST_KEY);
        // n protocoles stockés (n < PROTO_COUNT : version antérieure, nouveaux protocoles à 0)
        var n = (h instanceof Array && h.size() % 2 == 0) ? h.size() / 2 : 0;
        if (n > PROTO_COUNT) { n = 0; }
        if (n > 0) {
            for (var i = 0; i < n; i++) {
                var c = (h as Array)[i];
                var b = (h as Array)[n + i];
                if (c instanceof Number && c >= 0) { count[i] = c; }
                if (b instanceof Number && b >= 0) { best[i] = b; }
            }
        }
        var v = Application.Storage.getValue(HRV_KEY);
        if (v instanceof Array) {
            for (var i = 0; i < v.size() && hrv.size() < HRV_HIST; i++) {
                var x = v[i];
                if (x instanceof Number && x > 0) { hrv.add(x); }
            }
        }
    }

    function persist() as Void {
        var h = new Array<Number>[2 * PROTO_COUNT];
        for (var i = 0; i < PROTO_COUNT; i++) { h[i] = count[i]; h[PROTO_COUNT + i] = best[i]; }
        Application.Storage.setValue(HIST_KEY, h as Array<Application.Storage.ValueType>);
        Application.Storage.setValue(HRV_KEY, hrv as Array<Application.Storage.ValueType>);
    }

    //! Moyenne des RMSSD de préparation enregistrés (0 = aucune référence).
    function rmssdAvg() as Number {
        var n = hrv.size();
        if (n == 0) { return 0; }
        var s = 0;
        for (var i = 0; i < n; i++) { s += hrv[i]; }
        return s / n;
    }

    //! Enregistre une séance sauvegardée. Retourne true si nouveau record
    //! (jamais à la toute première séance du protocole : pas de référence).
    function record(proto as Number, bestSec as Number, rmssd as Number) as Boolean {
        if (proto < 0 || proto >= PROTO_COUNT) { return false; }
        var pb = count[proto] > 0 && bestSec > best[proto];
        if (bestSec > best[proto]) { best[proto] = bestSec; }
        count[proto] += 1;
        if (rmssd > 0) {
            if (hrv.size() >= HRV_HIST) { hrv = hrv.slice(1, null); }
            hrv.add(rmssd);
        }
        persist();
        return pb;
    }
}
